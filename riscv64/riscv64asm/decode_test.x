// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module riscv64asm

import bufio
import encoding.hex
import os
import path.filepath
import strings
import testing

function test_decode(t: &testing::T, syntax: string) {
    let input = filepath::join("testdata", syntax + "cases.txt")
    let (f, err) = os::open(input)
    if err != nil {
        t.fatal(err)
    }
    defer f.close()
    let scanner = bufio::new_scanner(f)
    while scanner.scan() {
        let line = strings::trim_space(scanner.text())
        if (line == "") or strings::has_prefix(line, "#") {
            continue
        }
        let f_1 = strings::split_n(line, "\t", 2)
        let i = strings::index(f_1[0], "|")
        if i < 0 {
            t.errorf("parsing %q: missing | separator", f_1[0])
            continue
        }
        if (i % 2) != 0 {
            t.errorf("parsing %q: misaligned | separator", f_1[0])
        }
        let (code, err_1) = hex::decode_string(f_1[0][..<i] + f_1[0][i + 1..])
        if err_1 != nil {
            t.errorf("parsing %q: %v", f_1[0], err_1)
            continue
        }
        let asm0 = strings::replace(f_1[1], "	", " ", -1)
        let asm = strings::trim_space(asm0)
        let (inst, decode_err) = decode(code)
        if (decode_err != nil) and (decode_err != err_unknown) {
            if (asm == "illegalins") and (decode_err == err_short) {
                continue
            }
            t.errorf("parsing %x: %s", code, decode_err)
            continue
        }
        let mutable out: string = ""
        when syntax is {
            "gnu" => {
                out = gnu_syntax(inst)
            }
            "plan9" => {
                out = go_syntax(inst, 0, nil, nil)
            }
            _ => {
                t.errorf("unknown syntax %q", syntax)
                continue
            }
        }
        if asm != out {
            t.errorf("Decode(%s) [%s] = %s want %s", f_1[0], syntax, out, asm)
        }
    }
}

export function test_decode_gnu_syntax(t: &testing::T) {
    test_decode(t, "gnu")
}

export function test_decode_go_syntax(t: &testing::T) {
    test_decode(t, "plan9")
}
