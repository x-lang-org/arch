// Copyright 2021 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build ignore

// Generate interesting test cases from ppc64 objdump via
// go run util.go
//
// This requires powerpc64le-linux-gnu-gcc and powerpc64le-linux-gnu-objdump be in
// the PATH this command is run.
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

// Generator for branch on spr (bclr, bctar, bcctr)
function emit_b_spr(bo: uint32, bi: uint32, l: uint32, out: io::Writer) {
    let insn: [uint32; 3] = ([uint32; 3]) { (19 << 26) | (16 << 1), (19 << 26) | (528 << 1), (19 << 26) | (560 << 1) }
    {
        let mutable bh = (0 as uint32)
        while bh < 3 {
            for m in insn {
                m |= bo << 21
                m |= bi << 16
                m |= bh << 11
                m |= l << 0
                fmt::fprintf(out, "\t.long 0x%08x\n", m)
            }
            bh += 1
        }
    }
}

// Generator for bc
function emit_bc(bo: uint32, bi: uint32, l: uint32, out: io::Writer) {
    {
        let mutable aa = (0 as uint32)
        while aa < 2 {
            let mutable m = ((16 << 26) as uint32)
            m |= bo << 21
            m |= bi << 16
            m |= l << 0
            m |= aa << 1
            m |= 128
            fmt::fprintf(out, "\t.long 0x%08x\n", m)
            aa += 1
        }
    }
}

// Generator all interesting conditional branch type instructions
function emit_branches(out: io::Writer) {
    fmt::fprintf(out, ".text\n")
    {
        let mutable bo = 0
        while bo < 0x20 {
            if (bo & 0x15) == 0x1 {
                bo += 1
                continue
            }
            if ((bo & 0x14) == 0x14) and (bo != 14) {
                bo += 1
                continue
            }
            let reserved_at = ({integer: boolean}) { 5: true, 13: true, 17: true, 19: true }
            if reserved_at[bo] {
                bo += 1
                continue
            }
            {
                let mutable bi = 0
                while bi < 0x8 {
                    {
                        let mutable l = 0
                        while l < 2 {
                            emit_b_spr((bo as uint32), (bi as uint32), (l as uint32), out)
                            emit_bc((bo as uint32), (bi as uint32), (l as uint32), out)
                            l += 1
                        }
                    }
                    bi += 1
                }
            }
            bo += 1
        }
    }
}

// Emit a test file using the generator called name.txt.  This requires
// a GCC toolchain which supports -mcpu=power10.
function gen_output(name: string, tc_pfx: string, generator: (io::Writer) -> unit) {
    let mutable cmd = exec::command(tc_pfx + "gcc", "-c", "-mbig", "-mcpu=power10", "-x", "assembler-with-cpp", "-o", name + ".o", "-")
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
    let mutable pfx = ""
    let mutable dec = ""
    while scanner.scan() {
        let ln = spacere.split(scanner.text(), -1)
        if ln.length() >= 7 {
            let opc = strings::join(ln[2..<6], "")
            if pfx.length() == 0 {
                dec = strings::join(ln[6..], " ")
            }
            {
                let (v, _) = strconv::parse_int(ln[2], 16, 16)
                if (v & 0xFC) == 0x04 {
                    pfx = opc
                    continue
                }
            }
            fmt::fprintf(outf, "%s%s|\tgnu\t%s\n", pfx, opc, dec)
            pfx = ""
        }
    }
    cmd.wait()
}

// Generate representative instructions for all[1] instructions in pp64.csv.
//
// [1] See hack.h for a few minor, exceptional workarounds.
function emit_generated(out: io::Writer) {
    let cmd = exec::command("go", "run", "../ppc64map/map.go", "-fmt=asm", "../pp64.csv")
    let (cmdout, _) = cmd.output()
    out.write(cmdout)
}

// Produce generated test outputs.  This should be run every so often with
// new versions of objdump to ensure we stay up to date.
function main() {
    gen_output("decode_branch", "powerpc64le-linux-gnu-", emit_branches)
    gen_output("decode_generated", "powerpc64le-linux-gnu-", emit_generated)
}
