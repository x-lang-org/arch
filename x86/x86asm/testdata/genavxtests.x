// Copyright 2026 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// genavxtests generates test cases by running the assembler test
// files in reverse: given a binary encoding, expect the Plan 9/Go
// assembly input that produces the encoding. For GNU and Intel
// syntaxes, it uses objdump to retrieve the disassembly output.

module main

import bufio
import bytes
import encoding.hex
import fmt
import os
import os.exec
import path.filepath
import regexp
import runtime
import strconv
import strings

let mutable tmp_dir: string

function main() {
    let files = ([string]) { runtime::goroot() + "/src/cmd/asm/internal/asm/testdata/amd64enc.s", runtime::goroot() + "/src/cmd/asm/internal/asm/testdata/amd64enc_extra.s" }
    let hex_re = regexp::must_compile("^\\s*(.*?)\\s*//\\s*([0-9a-fA-F]+)\\s*$")
    struct TestCase {
        hex: string,
        plan9: string,
    }
    let mutable test_cases: [TestCase] = nil
    let mutable seen = ({string: boolean})::new()
    for file in files {
        let (f, mutable err) = os::open(file)
        if err != nil {
            fmt::println("Error opening file:", err)
            return
        }
        let scanner = bufio::new_scanner(f)
        while scanner.scan() {
            let line = scanner.text()
            let m = hex_re.find_string_submatch(line)
            if m.length() == 3 {
                let plan9 = strings::trim_space(m[1])
                if (plan9 == "") or strings::has_prefix(plan9, "//") {
                    continue
                }
                let h = strings::to_lower(m[2])
                let vex = strings::has_prefix(h, "c5") or strings::has_prefix(h, "c4") or strings::has_prefix(h, "62")
                if not vex and not strings::has_prefix(plan9, "SHA") {
                    continue
                }
                if not seen[h] {
                    seen[h] = true
                    test_cases = test_cases.appending(TestCase { hex: h, plan9: plan9 })
                }
            }
        }
        f.close()
    }
    let buf: bytes::Buffer = bytes::Buffer {}
    let mutable err_1: Error = nil
    (tmp_dir, err_1) = os::mkdir_temp("", "avxtest")
    if err_1 != nil {
        fmt::println("Error creating temp dir:", err_1)
        return
    }
    defer os::remove_all(tmp_dir)
    for tc in test_cases {
        process_hex(tc.hex, tc.plan9, &buf)
    }
    fmt::println(buf.string())
}

function process_hex(h: string, mutable plan9_asm: string, buf: &bytes::Buffer) {
    let (b, mutable err) = hex::decode_string(h)
    if err != nil {
        fmt::printf("Error decoding hex %s: %v\n", h, err)
        return
    }
    let s: bytes::Buffer = bytes::Buffer {}
    s.write_string(".text\n")
    s.write_string(".byte ")
    for (i, v) in b {
        if i > 0 {
            s.write_string(",")
        }
        fmt::fprintf(&s, "0x%02x", v)
    }
    s.write_string("\n")
    let asm_file = filepath::join(tmp_dir, "testtmp.s")
    let obj_file = filepath::join(tmp_dir, "testtmp.o")
    err = os::write_file(asm_file, s.bytes(), 0644)
    if err != nil {
        fmt::println("Error writing testtmp.s:", err)
        return
    }
    let cmd = exec::command("cc", "-arch", "x86_64", "-c", asm_file, "-o", obj_file)
    err = cmd.run()
    if err != nil {
        fmt::printf("Error compiling hex %s: %v\n", h, err)
        return
    }
    let (gnu_out, _) = exec::command("objdump", "-d", obj_file).combined_output()
    let (intel_out, _) = exec::command("objdump", "--x86-asm-syntax=intel", "-d", obj_file).combined_output()
    let mutable gnu_asm = parse_objdump((gnu_out as string))
    let mutable intel_asm = parse_objdump((intel_out as string))
    gnu_asm = strings::replace_all(gnu_asm, "\t", " ")
    intel_asm = strings::replace_all(intel_asm, "\t", " ")
    gnu_asm = strings::replace_all(gnu_asm, ", ", ",")
    intel_asm = strings::replace_all(intel_asm, " + ", "+")
    intel_asm = strings::replace_all(intel_asm, " - ", "-")
    let re_plan9_num = regexp::must_compile("([\\s\\$])(-?[0-9]+)([\\(,])")
    plan9_asm = re_plan9_num.replace_all_string_func(plan9_asm, function(m: string) -> string {
        let matches = re_plan9_num.find_string_submatch(m)
        let prefix = matches[1]
        let num_str = matches[2]
        let suffix = matches[3]
        let (mutable n, _) = strconv::parse_int(num_str, 10, 64)
        if (prefix == "$") and (n < 0) and (n >= -128) {
            n = n & 0xff
        }
        if (prefix != "$") and (n == 0) {
            return fmt::sprintf("%s0%s", prefix, suffix)
        }
        if n < 0 {
            return fmt::sprintf("%s-0x%x%s", prefix, -n, suffix)
        }
        return fmt::sprintf("%s0x%x%s", prefix, n, suffix)
    })
    let re_plan9_mem = regexp::must_compile(" \\(([A-Z0-9]+)\\)")
    plan9_asm = re_plan9_mem.replace_all_string(plan9_asm, " 0(${1})")
    plan9_asm = strings::replace_all(plan9_asm, ",", ", ")
    plan9_asm = strings::replace_all(plan9_asm, ",  ", ", ")
    let pad_size = 16 - b.length()
    let mutable padding = ""
    if pad_size > 0 {
        padding = strings::repeat("5f", pad_size)
    }
    let hex_str = fmt::sprintf("%s|%s", h, padding)
    buf.write_string(fmt::sprintf("%s\t64\tplan9\t%s\n", hex_str, plan9_asm))
    buf.write_string(fmt::sprintf("%s\t64\tgnu\t%s\n", hex_str, gnu_asm))
    buf.write_string(fmt::sprintf("%s\t64\tintel\t%s\n", hex_str, intel_asm))
}

// parseObjdump extracts the assembly string from objdump output.
// It expects lines like: "  0:  62 f1 fd 48 2d c2     vaddpd %zmm2,%zmm21,%zmm2"
function parse_objdump(output: string) -> string {
    let lines = strings::split(output, "\n")
    for line in lines {
        if strings::contains(line, ":") and (strings::contains(line, "\t") or strings::contains(line, "  ")) {
            let parts = strings::split_n(strings::trim_space(line), ":", 2)
            if parts.length() < 2 {
                continue
            }
            let body = strings::trim_space(parts[1])
            let mutable asm: string = ""
            let sub_parts = strings::split_n(body, "\t", 2)
            if sub_parts.length() == 2 {
                asm = strings::trim_space(sub_parts[1])
            } else {
                let idx = strings::index(body, "  ")
                if idx > 0 {
                    asm = strings::trim_space(body[idx..])
                } else {
                    continue
                }
            }
            asm = strings::replace_all(asm, "\t", " ")
            {
                let idx_1 = strings::index(asm, " ##")
                if idx_1 >= 0 {
                    asm = strings::trim_space(asm[..<idx_1])
                }
            }
            {
                let idx_2 = strings::index(asm, " #")
                if idx_2 >= 0 {
                    asm = strings::trim_space(asm[..<idx_2])
                }
            }
            {
                let idx_3 = strings::index(asm, " <")
                if idx_3 >= 0 {
                    asm = strings::trim_space(asm[..<idx_3])
                }
            }
            return asm
        }
    }
    return ""
}
