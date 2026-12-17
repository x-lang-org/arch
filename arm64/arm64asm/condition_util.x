// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module arm64asm

function extract_bit(value: uint32, bit: uint32) -> uint32 {
    return (value >> bit) & 1
}

function bfxpreferred_4(sf: uint32, opc1: uint32, imms: uint32, immr: uint32) -> boolean {
    if imms < immr {
        return false
    }
    if ((imms >> 5) == sf) and ((imms & 0x1f) == 0x1f) {
        return false
    }
    if immr == 0 {
        if (sf == 0) and ((imms == 7) or (imms == 15)) {
            return false
        }
        if (sf == 1) and (opc1 == 0) and ((imms == 7) or (imms == 15) or (imms == 31)) {
            return false
        }
    }
    return true
}

function move_wide_preferred_4(sf: uint32, n: uint32, imms: uint32, immr: uint32) -> boolean {
    if (sf == 1) and (n != 1) {
        return false
    }
    if (sf == 0) and not ((n == 0) and (((imms >> 5) & 1) == 0)) {
        return false
    }
    if imms < 16 {
        return ((-immr) % 16) <= (15 - imms)
    }
    let mutable width = (32 as uint32)
    if sf == 1 {
        width = (64 as uint32)
    }
    if imms >= (width - 15) {
        return (immr % 16) <= (imms - (width - 15))
    }
    return false
}

type Sys = uint8

const SYS_AT: Sys = 0
const SYS_DC: Sys = 1
const SYS_IC: Sys = 2
const SYS_TLBI: Sys = 3
const SYS_SYS: Sys = 4

function sys_op_4(op1: uint32, crn: uint32, crm: uint32, op2: uint32) -> Sys {
    let sys_inst = SysInstFields { op1: (op1 as uint8), cn: (crn as uint8), cm: (crm as uint8), op2: (op2 as uint8) }
    return sys_inst.get_type()
}

function is_zero(x: uint32) -> boolean {
    return x == 0
}

function is_ones_n16(x: uint32) -> boolean {
    return x == 0xffff
}

function bit_count(mutable x: uint32) -> uint8 {
    let mutable count: uint8 = 0
    {
        count = 0
        while x > 0 {
            if (x & 1) == 1 {
                count += 1
            }
            x >>= 1
        }
    }
    return count
}
