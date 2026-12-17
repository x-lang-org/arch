// Copyright 2024 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build ignore

// Generate interesting test cases from s390x objdump via
// go run util.go
//
// This requires "/usr/bin/gcc" and "objdump" be in the PATH this command is run.
//
// These tools can be acquired from the IBM advance toolchain for amd64 hosts too.

module main

import bufio
import fmt
import io
import os
import os.exec
import regexp
import strconv
import strings

// Emit a test file using the generator called name.txt.  This requires
// a GCC toolchain which supports -march=z16.
function gen_output(name: string, tc_pfx: string, generator: (io::Writer) -> unit) {
    let mutable cmd = exec::command(tc_pfx + "gcc", "-c", "-march=z16", "-x", "assembler-with-cpp", "-o", name + ".o", "-")
    let (input, _) = cmd.stdin_pipe()
    cmd.stderr = os::stderr
    concurrently { function() {
        defer input.close()
        generator(assert_as<io::Writer>(input))
    }() }
    if cmd.run() != nil {
        fmt::printf("Failed running gcc for: %s\n", name)
        return
    }
    defer os::remove(name + ".o")
    cmd = exec::command(tc_pfx + "objdump", "-d", name + ".o")
    let (output, _) = cmd.stdout_pipe()
    defer output.close()
    let scanner = bufio::new_scanner(output)
    let spacere = regexp::must_compile("[[:space:]]+")
    let (outf, _) = os::create(name + ".txt")
    defer outf.close()
    if cmd.start() != nil {
        fmt::printf("Failed running objdump for: %s\n", name)
        return
    }
    while scanner.scan() {
        let ln = spacere.split(scanner.text(), -1)
        let mutable cnt: int16 = 0
        if ln.length() >= 5 {
            let (v, _) = strconv::parse_int(ln[2], 16, 16)
            if ((v >> 6) & 0x3) == 0 {
                cnt = 2
            } else if (((v >> 6) & 0x3) == 1) or (((v >> 6) & 0x3) == 2) {
                cnt = 4
            } else {
                cnt = 6
            }
            let opc = strings::join(ln[2..<cnt + 2], "")
            let dec = strings::join(ln[cnt + 2..], " ")
            fmt::fprintf(outf, "%12s|\tgnu\t%-18s\n", opc, dec)
        }
    }
    cmd.wait()
}

// Generate representative instructions for all[1] instructions in s390x.csv.
//
// [1] See hack.h for a few minor, exceptional workarounds.
function emit_generated(out: io::Writer) {
    let cmd = exec::command("go", "run", "../s390xmap/map.go", "-fmt=asm", "../s390x.csv")
    let (cmdout, _) = cmd.output()
    out.write(cmdout)
}

// Produce generated test outputs.  This should be run every so often with
// new versions of objdump to ensure we stay up to date.
function main() {
    gen_output("decode_generated", "/usr/bin/", emit_generated)
}
