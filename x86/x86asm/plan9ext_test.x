// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module x86asm

import bytes
import fmt
import io
import log
import os
import strconv
import testing

const PLAN9_PATH = "testdata/libmach8db"

function test_plan9_arch(t: &testing::T, arch: integer, generate: (([byte]) -> unit) -> unit) {
    if testing::short() {
        t.skip("skipping libmach test in short mode")
    }
    {
        let (_, err) = os::stat(PLAN9_PATH)
        if err != nil {
            t.skip(err)
        }
    }
    test_ext_dis(t, "plan9", arch, plan9, generate, allowed_mismatch_plan9)
}

function test_plan932(t: &testing::T, generate: (([byte]) -> unit) -> unit) {
    test_plan9_arch(t, 32, generate)
}

function test_plan964(t: &testing::T, generate: (([byte]) -> unit) -> unit) {
    test_plan9_arch(t, 64, generate)
}

function plan9(mutable ext: &ExtDis) -> Error {
    let mutable flag = "-8"
    if ext.arch == 64 {
        flag = "-6"
    }
    let (b, err) = ext.run(PLAN9_PATH, flag, ext.file.name())
    if err != nil {
        return err
    }
    let mutable nmatch = 0
    let mutable next = (START as uint32)
    let mutable addr: uint32 = 0
    let mutable encbuf: [byte; 32] = ([byte; 32])::zero()
    let mutable enc: [byte] = nil
    let mutable text: string = ""
    loop {
        let (line, err_1) = b.read_slice('\n')
        if err_1 != nil {
            if err_1 == io::eof {
                break
            }
            return fmt::errorf("reading libmach8db output: %v", err_1)
        }
        if debug {
            os::stdout.write(line)
        }
        nmatch += 1
        (addr, enc, text) = parse_line_plan9(line, encbuf[..<0])
        if addr > next {
            return fmt::errorf("address out of sync expected <= %#x at %q in:\n%s", next, line, line)
        }
        if addr < next {
            continue
        }
        {
            let m = pcrelw.find_string_submatch(text)
            if m != nil {
                let (targ, _) = strconv::parse_uint(m[2], 16, 64)
                text = fmt::sprintf("%s .%+#x", m[1], (((targ as uint32) - ((addr as uint16) as uint32) - (enc.length() as uint32)) as int16))
            }
        }
        {
            let m_1 = pcrel.find_string_submatch(text)
            if m_1 != nil {
                let (targ_1, _) = strconv::parse_uint(m_1[2], 16, 64)
                text = fmt::sprintf("%s .%+#x", m_1[1], (((targ_1 as uint32) - addr - (enc.length() as uint32)) as int32))
            }
        }
        ext.dec.send(ExtInst { addr: addr, enc: encbuf, nenc: enc.length(), text: text })
        encbuf = ([byte; 32])::zero()
        enc = nil
        next += 32
    }
    if next != (START + (ext.size as uint32)) {
        return fmt::errorf("not enough results found [%d %d]", next, START + ext.size)
    }
    {
        let err_2 = ext.wait()
        if err_2 != nil {
            return fmt::errorf("exec: %v", err_2)
        }
    }
    return nil
}

function parse_line_plan9(line: [byte], encstart: [byte]) -> (uint32, [byte], string) {
    let mutable addr: uint32 = 0
    _ = addr
    let mutable enc: [byte] = nil
    _ = enc
    let i = bytes::index_byte(line, ' ')
    if (i < 0) or (line[0] != '0') or (line[1] != 'x') {
        log::fatalf("cannot parse disassembly: %q", line)
    }
    let mutable j = bytes::index_byte(line[i + 1..], ' ')
    if j < 0 {
        log::fatalf("cannot parse disassembly: %q", line)
    }
    j += i + 1
    let (x, err) = strconv::parse_uint((trim_space(line[2..<i]) as string), 16, 32)
    if err != nil {
        log::fatalf("cannot parse disassembly: %q", line)
    }
    addr = (x as uint32)
    let (_tmp, ok) = parse_hex(line[i + 1..<j], encstart)
    enc = _tmp
    if not ok {
        log::fatalf("cannot parse disassembly: %q", line)
    }
    return (addr, enc, (fix_space(line[j + 1..]) as string))
}
