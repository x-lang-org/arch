// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build ignore

module main

import encoding.json
import fmt
import io.ioutil
import log
import os
import regexp
import strconv
import strings

let _ = os::stdout

let _ = fmt::sprintf

export struct Inst {
    export name: string `json:"Name"`,
    export id: string `json:"ID"`,
    export bits: string `json:"Bits"`,
    export arch: string `json:"Arch"`,
    export syntax: [string] `json:"Syntax"`,
    export code: string `json:"Code"`,
    export base: uint32 `json:"Base"`,
    export mask: uint32 `json:"Mask"`,
    export prog: [&Stmt] `json:"Prog"`,
}

function main() {
    let (data, err) = ioutil::read_file("spec.json")
    if err != nil {
        log::fatal(err)
    }
    let mutable insts: [Inst] = nil
    {
        let err_1 = json::unmarshal(data, &insts)
        if err_1 != nil {
            log::fatal(err_1)
        }
    }
    let mutable out: [Inst] = nil
    for inst in insts {
        inst.prog = parse(inst.name + " " + inst.id, inst.code)
        if (inst.id[0] == 'A') and not strings::has_prefix(inst.syntax[0], "MSR<c>") and not strings::contains(inst.syntax[0], "<coproc>") and not strings::contains(inst.syntax[0], "VLDM") and not strings::contains(inst.syntax[0], "VSTM") {
            out = out.appending(inst)
        }
    }
    insts = out
    for i in 0..<insts.length() {
        dosize(&insts[i])
    }
    let mutable cond: [Inst] = nil
    let mutable special: [Inst] = nil
    for inst_1 in insts {
        if (inst_1.base >> 28) == 0xF {
            special = special.appending(inst_1)
        } else {
            cond = cond.appending(inst_1)
        }
    }
    fmt::printf("special:\n")
    split(special, 0xF0000000, 1)
    fmt::printf("cond:\n")
    split(cond, 0xF0000000, 1)
}

function dosize(mutable inst: &Inst) {
    let mutable base: uint32 = 0
    let mutable mask: uint32 = 0
    let mutable off = 0
    for f in strings::split(inst.bits, "|") {
        {
            let i = strings::index(f, ":")
            if i >= 0 {
                let (n, _) = strconv::atoi(f[i + 1..])
                off += n
                continue
            }
        }
        for bit in strings::fields(f) {
            when bit is {
                "0" | "(0)" => {
                    mask |= 1 << ((31 - off) as uint)
                }
                "1" | "(1)" => {
                    base |= 1 << ((31 - off) as uint)
                }
            }
            off += 1
        }
    }
    if (off != 16) and (off != 32) {
        log::printf("incorrect bit count for %s %s: have %d", inst.name, inst.bits, off)
    }
    if off == 16 {
        mask >>= 16
        base >>= 16
    }
    mask |= base
    inst.mask = mask
    inst.base = base
}

function split(insts: [Inst], used: uint32, depth: integer) {
    label 'again:
    if insts.length() <= 1 {
        for inst in insts {
            fmt::printf("%*s%#08x %#08x %s %s %v\n", (depth * 2) + 2, "", inst.mask, inst.base, inst.syntax[0], inst.bits, see_re.find_all_string(inst.code, -1))
        }
        return
    }
    let mutable m = ~used
    for inst_1 in insts {
        m &= inst_1.mask
    }
    if m == 0 {
        fmt::printf("«%*s%#08x masked out (%d)\n", depth * 2, "", used, insts.length())
        for inst_2 in insts {
            fmt::printf("%*s%#08x %#08x %s %s %v\n", (depth * 2) + 2, "", inst_2.mask, inst_2.base, inst_2.syntax[0], inst_2.bits, see_re.find_all_string(inst_2.code, -1))
        }
        let mutable updated = false
        for i in 0..<insts.length() {
            if update_mask(&insts[i]) {
                updated = true
            }
        }
        fmt::printf("»\n")
        if updated {
            jump 'again
        }
        fmt::printf("%*s%#08x masked out (%d)\n", depth * 2, "", used, insts.length())
        for inst_3 in insts {
            fmt::printf("%*s%#08x %#08x %s %s %v\n", (depth * 2) + 2, "", inst_3.mask, inst_3.base, inst_3.syntax[0], inst_3.bits, see_re.find_all_string(inst_3.code, -1))
        }
        return
    }
    {
        let mutable i_1 = 31
        while i_1 >= 0 {
            if (m & (1 << (i_1 as uint))) != 0 {
                m = 1 << (i_1 as uint)
                break
            }
            i_1 -= 1
        }
    }
    let mutable bit: [[Inst]; 2] = ([[Inst]; 2])::zero()
    for inst_4 in insts {
        let b = (inst_4.base / m) & 1
        bit[b] = bit[b].appending(inst_4)
    }
    for (b_1, list) in bit {
        if list.length() > 0 {
            let mutable suffix = ""
            if bit[1 - b_1].length() == 0 {
                suffix = " (only)"
            }
            fmt::printf("%*sbit %#08x = %d%s\n", depth * 2, "", m, b_1, suffix)
            split(list, used | m, depth + 1)
        }
    }
}

let see_re = regexp::must_compile("SEE ([^;\\n]+)")

function update_mask(mutable inst: &Inst) -> boolean {
    defer function() {
        {
            let err = recover()
            if err != nil {
                fmt::println("PANIC:", err)
                return
            }
        }
    }()
    print(".")
    println(inst.name, inst.id, inst.bits)
    println(inst.code)
    let wiggle = ~inst.mask & ~(0xF0000000 as uint32)
    let n = countbits(wiggle)
    let mutable m1 = ~(0 as uint32)
    let mutable m2 = ~(0 as uint32)
    {
        let mutable i = (0 as uint32)
        while i < (1 << (n as uint)) {
            let w = inst.base | expand(i, wiggle)
            if not is_valid(inst, w) {
                i += 1
                continue
            }
            m1 &= w
            m2 &= ~w
            i += 1
        }
    }
    let mutable m = m1 | m2
    m &= ~(0xF0000000 as uint32)
    m |= 0xF0000000 & inst.mask
    if (m & ~(inst.mask as uint32)) != 0 {
        fmt::printf("%s %s: mask=%#x but decided %#x\n", inst.name, inst.id, inst.mask, m)
        inst.mask = m
        inst.base = m1
        return true
    }
    if (inst.mask & ~(m as uint32)) != 0 {
        fmt::printf("%s %s: mask=%#x but got %#x\n", inst.name, inst.id, inst.mask, m)
        panic("bad updateMask")
    }
    return false
}

function countbits(mutable x: uint32) -> integer {
    let mutable n = 0
    while x != 0 {
        n += ((x & 1) as integer)
        x >>= 1
    }
    return n
}

function expand(mutable x: uint32, mutable m: uint32) -> uint32 {
    let mutable out: uint32 = 0
    {
        let mutable i = (0 as uint)
        while i < 32 {
            out >>= 1
            if (m & 1) != 0 {
                out |= (x & 1) << 31
                x >>= 1
            }
            m >>= 1
            i += 1
        }
    }
    return out
}
