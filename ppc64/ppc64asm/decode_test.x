// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module ppc64asm

import encoding.binary
import encoding.hex
import io.ioutil
import path
import strings
import testing

export function test_decode(t: &testing::T) {
    let (files, err) = ioutil::read_dir("testdata")
    if err != nil {
        t.fatal(err)
    }
    for f in files {
        if not strings::has_prefix(f.name(), "decode") {
            continue
        }
        let filename = path::join("testdata", f.name())
        let (data, err_1) = ioutil::read_file(filename)
        if err_1 != nil {
            t.fatal(err_1)
        }
        decode_1(data, t, filename)
    }
}

// Provide a fake symbol to verify PCrel argument decoding.
function symlookup(pc: uint64) -> (string, uint64) {
    let foopc = (0x100000 as uint64)
    if (pc >= foopc) and (pc < (foopc + 0x10)) {
        return ("foo", foopc)
    }
    return ("", 0)
}

function decode_1(data: [byte], t: &testing::T, filename: string) {
    let mutable all = (data as string)
    let mutable pc = (0 as uint64)
    while strings::contains(all, "\t\t") {
        all = strings::replace(all, "\t\t", "\t", -1)
    }
    for line in strings::split(all, "\n") {
        line = strings::trim_space(line)
        if (line == "") or strings::has_prefix(line, "#") {
            continue
        }
        let f = strings::split_n(line, "\t", 3)
        let i = strings::index(f[0], "|")
        if i < 0 {
            t.errorf("%s: parsing %q: missing | separator", filename, f[0])
            continue
        }
        if (i % 2) != 0 {
            t.errorf("%s: parsing %q: misaligned | separator", filename, f[0])
        }
        let size = i / 2
        let (code, mutable err) = hex::decode_string(f[0][..<i] + f[0][i + 1..])
        if err != nil {
            t.errorf("%s: parsing %q: %v", filename, f[0], err)
            continue
        }
        let (syntax, asm) = (f[1], f[2])
        let (inst, _tmp) = decode(code, binary::big_endian)
        err = _tmp
        let mutable out: string = ""
        if err != nil {
            out = "error: " + err.error()
        } else {
            when syntax is {
                "gnu" => {
                    out = gnu_syntax(inst, pc)
                }
                "plan9" => {
                    let mutable pc_1 = pc
                    if inst.op == BL {
                        pc_1 = 0
                    }
                    out = go_syntax(inst, pc_1, symlookup)
                }
                _ => {
                    t.errorf("unknown syntax %q", syntax)
                    continue
                }
            }
        }
        pc += (size as uint64)
        if (out != asm) or (inst.len != size) {
            t.errorf("%s: Decode(%s) [%s] = %s want %s", filename, f[0], syntax, out, asm)
        }
    }
}
