// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module arm64asm

import encoding.hex
import io.ioutil
import path.filepath
import strings
import testing

function test_decode(t: &testing::T, syntax: string) {
    let input = filepath::join("testdata", syntax + "cases.txt")
    let (data, err) = ioutil::read_file(input)
    if err != nil {
        t.fatal(err)
    }
    let mutable all = (data as string)
    while strings::contains(all, "\t\t") {
        all = strings::replace(all, "\t\t", "\t", -1)
    }
    for line in strings::split(all, "\n") {
        line = strings::trim_space(line)
        if (line == "") or strings::has_prefix(line, "#") {
            continue
        }
        let f = strings::split_n(line, "\t", 2)
        let i = strings::index(f[0], "|")
        if i < 0 {
            t.errorf("parsing %q: missing | separator", f[0])
            continue
        }
        if (i % 2) != 0 {
            t.errorf("parsing %q: misaligned | separator", f[0])
        }
        let (code, err_1) = hex::decode_string(f[0][..<i] + f[0][i + 1..])
        if err_1 != nil {
            t.errorf("parsing %q: %v", f[0], err_1)
            continue
        }
        let asm = f[1]
        let (inst, decode_err) = decode(code)
        if (decode_err != nil) and (decode_err != err_unknown) {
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
        let todo_1 = strings::fields("\n\t\t\tsys\n\t\t\tat\n\t\t\tic\n\t\t\thvc\n\t\t\tsmc\n\t\t")
        if (strings::replace(out, " ", "", -1) != strings::replace(asm, " ", "", -1)) and not has_prefix(asm, todo_1...) {
            if not strings::has_suffix(asm, " nv") and not strings::has_prefix(asm, "msr") {
                t.errorf("Decode(%s) [%s] = %s, want %s", strings::trim(f[0], "|"), syntax, out, asm)
            }
        }
    }
}

export function test_decode_gnu_syntax(t: &testing::T) {
    test_decode(t, "gnu")
}

export function test_decode_go_syntax(t: &testing::T) {
    test_decode(t, "plan9")
}
