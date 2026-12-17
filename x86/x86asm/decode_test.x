// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module x86asm

import encoding.hex
import io.ioutil
import strconv
import strings
import testing

export function test_decode(t: &testing::T) {
    let (data, mutable err) = ioutil::read_file("testdata/decode.txt")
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
        let f = strings::split_n(line, "\t", 4)
        let i = strings::index(f[0], "|")
        if i < 0 {
            t.errorf("parsing %q: missing | separator", f[0])
            continue
        }
        if (i % 2) != 0 {
            t.errorf("parsing %q: misaligned | separator", f[0])
        }
        let size = i / 2
        let (code, mutable err_1) = hex::decode_string(f[0][..<i] + f[0][i + 1..])
        if err_1 != nil {
            t.errorf("parsing %q: %v", f[0], err_1)
            continue
        }
        let (mode, _tmp) = strconv::atoi(f[1])
        err_1 = _tmp
        if err_1 != nil {
            t.errorf("invalid mode %q in: %s", f[1], line)
            continue
        }
        let (syntax, asm) = (f[2], f[3])
        let (inst, _tmp_1) = decode(code, mode)
        err_1 = _tmp_1
        let mutable out: string = ""
        if err_1 != nil {
            out = "error: " + err_1.error()
        } else {
            when syntax is {
                "gnu" => {
                    out = gnu_syntax(inst, 0, nil)
                }
                "intel" => {
                    out = intel_syntax(inst, 0, nil)
                }
                "plan9" => {
                    out = go_syntax(inst, 0, nil)
                }
                _ => {
                    t.errorf("unknown syntax %q", syntax)
                    continue
                }
            }
        }
        if (out != asm) or (inst.len != size) {
            t.errorf("Decode(%s) [%s] = %s, %d, want %s, %d", f[0], syntax, out, inst.len, asm, size)
        }
    }
}

export function test_decode_does_not_crash(t: &testing::T) {
    let cases = ([[byte]; 6]) { ([byte])::with_length(0), ([byte]) { 0xc5 }, ([byte]) { 0xc4 }, ([byte]) { 0xc5, 0xfc }, ([byte]) { 0xc4, 0xe2, 0x7d }, ([byte]) { 0x62, 0xf1, 0x7c, 0x48 } }
    for test in cases {
        let (_, err) = decode((test as [byte]), 64)
        if err == nil {
            t.errorf("expected error on invalid instruction %x", test)
        }
    }
}
