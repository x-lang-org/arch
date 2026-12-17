// Copyright 2024 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module s390xasm

import bytes
import fmt
import strings

export struct Inst {
    export op: Op `json:"Op"`,
    export enc: uint64 `json:"Enc"`,
    export len: integer `json:"Len"`,
    export args: Args `json:"Args"`,
}

export function (i: Inst).string(pc: uint64) -> string {
    let buf: bytes::Buffer = bytes::Buffer {}
    let mutable rxb_check: boolean = false
    let m = i.op.string()
    if strings::has_prefix(m, "v") or strings::contains(m, "wfc") or strings::contains(m, "wfk") {
        rxb_check = true
    }
    let mnemonic = handle_extnd_mnemonic(&i)
    buf.write_string(fmt::sprintf("%s", mnemonic))
    {
        let mutable j = 0
        while j < i.args.length() {
            if i.args[j] == nil {
                break
            }
            let mutable str = i.args[j].string(pc)
            if j == 0 {
                buf.write_string(" ")
            } else {
                when i.args[j] is {
                    VReg => {
                        {
                            let (_, ok) = try_as<Disp12>(i.args[j - 1])
                            if ok {
                                buf.write_string("(")
                            } else {
                                {
                                    let (_, ok_1) = try_as<Disp20>(i.args[j - 1])
                                    if ok_1 {
                                        buf.write_string("(")
                                    } else {
                                        buf.write_string(",")
                                    }
                                }
                            }
                        }
                    }
                    Reg => {
                        {
                            let (_, ok_2) = try_as<Disp12>(i.args[j - 1])
                            if ok_2 {
                                if str != "" {
                                    buf.write_string("(")
                                }
                            } else {
                                {
                                    let (_, ok_3) = try_as<Disp20>(i.args[j - 1])
                                    if ok_3 {
                                        if str != "" {
                                            buf.write_string("(")
                                        }
                                    } else {
                                        buf.write_string(",")
                                    }
                                }
                            }
                        }
                    }
                    Base => {
                        {
                            let (_, ok_4) = try_as<VReg>(i.args[j - 1])
                            if ok_4 {
                                buf.write_string(",")
                            } else {
                                {
                                    let (_, ok_5) = try_as<Reg>(i.args[j - 1])
                                    if ok_5 {
                                        buf.write_string(",")
                                    } else {
                                        {
                                            let (_, ok_6) = try_as<Disp12>(i.args[j - 1])
                                            if ok_6 {
                                                if str != "" {
                                                    buf.write_string("(")
                                                }
                                            } else {
                                                {
                                                    let (_, ok_7) = try_as<Disp20>(i.args[j - 1])
                                                    if ok_7 {
                                                        if str != "" {
                                                            buf.write_string("(")
                                                        }
                                                    } else {
                                                        {
                                                            let (_, ok_8) = try_as<Len>(i.args[j - 1])
                                                            if ok_8 {
                                                                buf.write_string(",")
                                                            } else {
                                                                {
                                                                    let (_, ok_9) = try_as<Index>(i.args[j - 1])
                                                                    if ok_9 {
                                                                        if ((i.args[j - 1].string(pc)) != "") and (str != "") {
                                                                            str = "," + str
                                                                        } else if str == "" {
                                                                            str = ")"
                                                                        }
                                                                    }
                                                                }
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    Index | Len => {
                        if (str != "") or ((i.args[j + 1].string(pc)) != "") {
                            buf.write_string("(")
                        } else {
                            j = j + 1
                        }
                    }
                    _ => {
                        buf.write_string(",")
                    }
                }
            }
            buf.write_string(str)
            if rxb_check and (i.args[j + 2] == nil) {
                break
            }
            j += 1
        }
    }
    return buf.string()
}

// An Op is an instruction operation.
export type Op = uint16

export function (o: Op).string() -> string {
    if ((o as integer) >= opstr.length()) or (opstr[o] == "") {
        return fmt::sprintf("Op(%d)", (o as integer))
    }
    return opstr[o]
}

// An Arg is a single instruction argument.
// One of these types: Reg, Base, Index, Disp20, Disp12, Len, Mask, Sign8, Sign16, Sign32, RegIm12, RegIm16, RegIm24, RegIm32.
export interface Arg {
    function is_arg()
    function string(pc: uint64) -> string
}

// An Args holds the instruction arguments.
// If an instruction has fewer than 6 arguments,
// the final elements in the array are nil.
export type Args = [Arg; 8]

// Base represents an 4-bit Base Register field
export type Base = uint8

export const B0: Base = 0
export const B1: Base = 1
export const B2: Base = 2
export const B3: Base = 3
export const B4: Base = 4
export const B5: Base = 5
export const B6: Base = 6
export const B7: Base = 7
export const B8: Base = 8
export const B9: Base = 9
export const B10: Base = 10
export const B11: Base = 11
export const B12: Base = 12
export const B13: Base = 13
export const B14: Base = 14
export const B15: Base = 15

export function (self_recv: Base).is_arg() {
}

export function (r: Base).string(pc: uint64) -> string {
    when {
        ((B1 <= r) and (r <= B15)) => {
            let s = "%"
            return fmt::sprintf("%sr%d)", s, ((r - B0) as integer))
        }
        (B0 == r) => {
            return fmt::sprintf("")
        }
        _ => {
            return fmt::sprintf("Base(%d)", (r as integer))
        }
    }
}

// Index represents an 4-bit Index Register field
export type Index = uint8

export const X0: Index = 0
export const X1: Index = 1
export const X2: Index = 2
export const X3: Index = 3
export const X4: Index = 4
export const X5: Index = 5
export const X6: Index = 6
export const X7: Index = 7
export const X8: Index = 8
export const X9: Index = 9
export const X10: Index = 10
export const X11: Index = 11
export const X12: Index = 12
export const X13: Index = 13
export const X14: Index = 14
export const X15: Index = 15

export function (self_recv: Index).is_arg() {
}

export function (r: Index).string(pc: uint64) -> string {
    when {
        ((X1 <= r) and (r <= X15)) => {
            let s = "%"
            return fmt::sprintf("%sr%d", s, ((r - X0) as integer))
        }
        (X0 == r) => {
            return fmt::sprintf("")
        }
        _ => {
            return fmt::sprintf("Base(%d)", (r as integer))
        }
    }
}

// Disp20 represents an 20-bit Unsigned Displacement
export type Disp20 = uint32

export function (self_recv: Disp20).is_arg() {
}

export function (r: Disp20).string(pc: uint64) -> string {
    if ((r >> 19) & 0x01) == 1 {
        return fmt::sprintf("%d", ((r | (0xfff << 20)) as int32))
    } else {
        return fmt::sprintf("%d", (r as int32))
    }
}

// Disp12 represents an 12-bit Unsigned Displacement
export type Disp12 = uint16

export function (self_recv: Disp12).is_arg() {
}

export function (r: Disp12).string(pc: uint64) -> string {
    return fmt::sprintf("%d", r)
}

// RegIm12 represents an 12-bit Register immediate number.
export type RegIm12 = uint16

export function (self_recv: RegIm12).is_arg() {
}

export function (r: RegIm12).string(pc: uint64) -> string {
    if ((r >> 11) & 0x01) == 1 {
        return fmt::sprintf("%#x", pc + (2 * (((r | (0xf << 12)) as int16) as uint64)))
    } else {
        return fmt::sprintf("%#x", pc + (2 * ((r as int16) as uint64)))
    }
}

// RegIm16 represents an 16-bit Register immediate number.
export type RegIm16 = uint16

export function (self_recv: RegIm16).is_arg() {
}

export function (r: RegIm16).string(pc: uint64) -> string {
    return fmt::sprintf("%#x", pc + (2 * ((r as int16) as uint64)))
}

// RegIm24 represents an 24-bit Register immediate number.
export type RegIm24 = uint32

export function (self_recv: RegIm24).is_arg() {
}

export function (r: RegIm24).string(pc: uint64) -> string {
    if ((r >> 23) & 0x01) == 1 {
        return fmt::sprintf("%#x", pc + (2 * (((r | (0xff << 24)) as int32) as uint64)))
    } else {
        return fmt::sprintf("%#x", pc + (2 * ((r as int32) as uint64)))
    }
}

// RegIm32 represents an 32-bit Register immediate number.
export type RegIm32 = uint32

export function (self_recv: RegIm32).is_arg() {
}

export function (r: RegIm32).string(pc: uint64) -> string {
    return fmt::sprintf("%#x", pc + (2 * ((r as int32) as uint64)))
}

// A Reg is a single register. The zero value means R0, not the absence of a register.
// It also includes special registers.
export type Reg = uint16

export const R0: Reg = 0
export const R1: Reg = 1
export const R2: Reg = 2
export const R3: Reg = 3
export const R4: Reg = 4
export const R5: Reg = 5
export const R6: Reg = 6
export const R7: Reg = 7
export const R8: Reg = 8
export const R9: Reg = 9
export const R10: Reg = 10
export const R11: Reg = 11
export const R12: Reg = 12
export const R13: Reg = 13
export const R14: Reg = 14
export const R15: Reg = 15
export const F0: Reg = 16
export const F1: Reg = 17
export const F2: Reg = 18
export const F3: Reg = 19
export const F4: Reg = 20
export const F5: Reg = 21
export const F6: Reg = 22
export const F7: Reg = 23
export const F8: Reg = 24
export const F9: Reg = 25
export const F10: Reg = 26
export const F11: Reg = 27
export const F12: Reg = 28
export const F13: Reg = 29
export const F14: Reg = 30
export const F15: Reg = 31
export const A0: Reg = 32
export const A1: Reg = 33
export const A2: Reg = 34
export const A3: Reg = 35
export const A4: Reg = 36
export const A5: Reg = 37
export const A6: Reg = 38
export const A7: Reg = 39
export const A8: Reg = 40
export const A9: Reg = 41
export const A10: Reg = 42
export const A11: Reg = 43
export const A12: Reg = 44
export const A13: Reg = 45
export const A14: Reg = 46
export const A15: Reg = 47
export const C0: Reg = 48
export const C1: Reg = 49
export const C2: Reg = 50
export const C3: Reg = 51
export const C4: Reg = 52
export const C5: Reg = 53
export const C6: Reg = 54
export const C7: Reg = 55
export const C8: Reg = 56
export const C9: Reg = 57
export const C10: Reg = 58
export const C11: Reg = 59
export const C12: Reg = 60
export const C13: Reg = 61
export const C14: Reg = 62
export const C15: Reg = 63

export function (self_recv: Reg).is_arg() {
}

export function (r: Reg).string(pc: uint64) -> string {
    let s = "%"
    when {
        ((R0 <= r) and (r <= R15)) => {
            return fmt::sprintf("%sr%d", s, ((r - R0) as integer))
        }
        ((F0 <= r) and (r <= F15)) => {
            return fmt::sprintf("%sf%d", s, ((r - F0) as integer))
        }
        ((A0 <= r) and (r <= A15)) => {
            return fmt::sprintf("%sa%d", s, ((r - A0) as integer))
        }
        ((C0 <= r) and (r <= C15)) => {
            return fmt::sprintf("%sc%d", s, ((r - C0) as integer))
        }
        _ => {
            return fmt::sprintf("Reg(%d)", (r as integer))
        }
    }
}

export type VReg = uint8

export const V0: VReg = 0
export const V1: VReg = 1
export const V2: VReg = 2
export const V3: VReg = 3
export const V4: VReg = 4
export const V5: VReg = 5
export const V6: VReg = 6
export const V7: VReg = 7
export const V8: VReg = 8
export const V9: VReg = 9
export const V10: VReg = 10
export const V11: VReg = 11
export const V12: VReg = 12
export const V13: VReg = 13
export const V14: VReg = 14
export const V15: VReg = 15
export const V16: VReg = 16
export const V17: VReg = 17
export const V18: VReg = 18
export const V19: VReg = 19
export const V20: VReg = 20
export const V21: VReg = 21
export const V22: VReg = 22
export const V23: VReg = 23
export const V24: VReg = 24
export const V25: VReg = 25
export const V26: VReg = 26
export const V27: VReg = 27
export const V28: VReg = 28
export const V29: VReg = 29
export const V30: VReg = 30
export const V31: VReg = 31

export function (self_recv: VReg).is_arg() {
}

export function (r: VReg).string(pc: uint64) -> string {
    let s = "%"
    if (V0 <= r) and (r <= V31) {
        return fmt::sprintf("%sv%d", s, ((r - V0) as integer))
    } else {
        return fmt::sprintf("VReg(%d)", (r as integer))
    }
}

// Imm represents an immediate number.
export type Imm = uint32

export function (self_recv: Imm).is_arg() {
}

export function (i: Imm).string(pc: uint64) -> string {
    return fmt::sprintf("%d", (i as uint32))
}

// Sign8 represents an 8-bit signed immediate number.
export type Sign8 = int8

export function (self_recv: Sign8).is_arg() {
}

export function (i: Sign8).string(pc: uint64) -> string {
    return fmt::sprintf("%d", i)
}

// Sign16 represents an 16-bit signed immediate number.
export type Sign16 = int16

export function (self_recv: Sign16).is_arg() {
}

export function (i: Sign16).string(pc: uint64) -> string {
    return fmt::sprintf("%d", i)
}

// Sign32 represents an 32-bit signed immediate number.
export type Sign32 = int32

export function (self_recv: Sign32).is_arg() {
}

export function (i: Sign32).string(pc: uint64) -> string {
    return fmt::sprintf("%d", i)
}

// Mask represents an 4-bit mask value
export type Mask = uint8

export function (self_recv: Mask).is_arg() {
}

export function (i: Mask).string(pc: uint64) -> string {
    return fmt::sprintf("%d", i)
}

// Len represents an 8-bit type holds 4/8-bit Len argument
export type Len = uint8

export function (self_recv: Len).is_arg() {
}

export function (i: Len).string(pc: uint64) -> string {
    return fmt::sprintf("%d", (i as uint16) + 1)
}
