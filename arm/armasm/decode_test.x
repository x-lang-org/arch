// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module armasm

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
        let (inst, _tmp_1) = decode(code, (mode as Mode))
        err_1 = _tmp_1
        let mutable out: string = ""
        if err_1 != nil {
            out = "error: " + err_1.error()
        } else {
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
        }
        if (out != asm) or (inst.len != size) {
            t.errorf("Decode(%s) [%s] = %s, %d, want %s, %d", f[0], syntax, out, inst.len, asm, size)
        }
    }
}
