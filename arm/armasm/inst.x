// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module armasm

import bytes
import fmt

// A Mode is an instruction execution mode.
export type Mode = integer

const _: Mode = 0
export const MODE_ARM: Mode = 1
export const MODE_THUMB: Mode = 2

export function (m: Mode).string() -> string {
    when m is {
        MODE_ARM => {
            return "ARM"
        }
        MODE_THUMB => {
            return "Thumb"
        }
    }
    return fmt::sprintf("Mode(%d)", (m as integer))
}

// An Op is an ARM opcode.
export type Op = uint16

export function (op: Op).string() -> string {
    if (op >= (opstr.length() as Op)) or (opstr[op] == "") {
        return fmt::sprintf("Op(%d)", (op as integer))
    }
    return opstr[op]
}

// An Inst is a single instruction.
export struct Inst {
    export op: Op `json:"Op"`,
    export enc: uint32 `json:"Enc"`,
    export len: integer `json:"Len"`,
    export args: Args `json:"Args"`,
}

export function (i: Inst).string() -> string {
    let buf: bytes::Buffer = bytes::Buffer {}
    buf.write_string(i.op.string())
    for (j, arg) in i.args {
        if arg == nil {
            break
        }
        if j == 0 {
            buf.write_string(" ")
        } else {
            buf.write_string(", ")
        }
        buf.write_string(arg.string())
    }
    return buf.string()
}

// An Args holds the instruction arguments.
// If an instruction has fewer than 4 arguments,
// the final elements in the array are nil.
export type Args = [Arg; 4]

// An Arg is a single instruction argument, one of these types:
// Endian, Imm, Mem, PCRel, Reg, RegList, RegShift, RegShiftReg.
export interface Arg {
    function is_arg()
    function string() -> string
}

export type Float32Imm = float32

export function (self_recv: Float32Imm).is_arg() {
}

export function (f: Float32Imm).string() -> string {
    return fmt::sprintf("#%v", (f as float32))
}

export type Float64Imm = float32

export function (self_recv: Float64Imm).is_arg() {
}

export function (f: Float64Imm).string() -> string {
    return fmt::sprintf("#%v", (f as float))
}

// An Imm is an integer constant.
export type Imm = uint32

export function (self_recv: Imm).is_arg() {
}

export function (i: Imm).string() -> string {
    return fmt::sprintf("#%#x", (i as uint32))
}

// An ImmAlt is an alternate encoding of an integer constant.
export struct ImmAlt {
    export val: uint8 `json:"Val"`,
    export rot: uint8 `json:"Rot"`,
}

export function (self_recv: ImmAlt).is_arg() {
}

export function (i: ImmAlt).imm() -> Imm {
    let v = (i.val as uint32)
    let r = (i.rot as uint)
    return (((v >> r) | (v << (32 - r))) as Imm)
}

export function (i: ImmAlt).string() -> string {
    return fmt::sprintf("#%#x, %d", i.val, i.rot)
}

// A Label is a text (code) address.
export type Label = uint32

export function (self_recv: Label).is_arg() {
}

export function (i: Label).string() -> string {
    return fmt::sprintf("%#x", (i as uint32))
}

// A Reg is a single register.
// The zero value denotes R0, not the absence of a register.
export type Reg = uint8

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
export const S0: Reg = 16
export const S1: Reg = 17
export const S2: Reg = 18
export const S3: Reg = 19
export const S4: Reg = 20
export const S5: Reg = 21
export const S6: Reg = 22
export const S7: Reg = 23
export const S8: Reg = 24
export const S9: Reg = 25
export const S10: Reg = 26
export const S11: Reg = 27
export const S12: Reg = 28
export const S13: Reg = 29
export const S14: Reg = 30
export const S15: Reg = 31
export const S16: Reg = 32
export const S17: Reg = 33
export const S18: Reg = 34
export const S19: Reg = 35
export const S20: Reg = 36
export const S21: Reg = 37
export const S22: Reg = 38
export const S23: Reg = 39
export const S24: Reg = 40
export const S25: Reg = 41
export const S26: Reg = 42
export const S27: Reg = 43
export const S28: Reg = 44
export const S29: Reg = 45
export const S30: Reg = 46
export const S31: Reg = 47
export const D0: Reg = 48
export const D1: Reg = 49
export const D2: Reg = 50
export const D3: Reg = 51
export const D4: Reg = 52
export const D5: Reg = 53
export const D6: Reg = 54
export const D7: Reg = 55
export const D8: Reg = 56
export const D9: Reg = 57
export const D10: Reg = 58
export const D11: Reg = 59
export const D12: Reg = 60
export const D13: Reg = 61
export const D14: Reg = 62
export const D15: Reg = 63
export const D16: Reg = 64
export const D17: Reg = 65
export const D18: Reg = 66
export const D19: Reg = 67
export const D20: Reg = 68
export const D21: Reg = 69
export const D22: Reg = 70
export const D23: Reg = 71
export const D24: Reg = 72
export const D25: Reg = 73
export const D26: Reg = 74
export const D27: Reg = 75
export const D28: Reg = 76
export const D29: Reg = 77
export const D30: Reg = 78
export const D31: Reg = 79
export const APSR: Reg = 80
export const APSR_NZCV: Reg = 81
export const FPSCR: Reg = 82
export const SP = R13
export const LR = R14
export const PC = R15

export function (self_recv: Reg).is_arg() {
}

export function (r: Reg).string() -> string {
    when r is {
        APSR => {
            return "APSR"
        }
        APSR_NZCV => {
            return "APSR_nzcv"
        }
        FPSCR => {
            return "FPSCR"
        }
        SP => {
            return "SP"
        }
        PC => {
            return "PC"
        }
        LR => {
            return "LR"
        }
    }
    if (R0 <= r) and (r <= R15) {
        return fmt::sprintf("R%d", ((r - R0) as integer))
    }
    if (S0 <= r) and (r <= S31) {
        return fmt::sprintf("S%d", ((r - S0) as integer))
    }
    if (D0 <= r) and (r <= D31) {
        return fmt::sprintf("D%d", ((r - D0) as integer))
    }
    return fmt::sprintf("Reg(%d)", (r as integer))
}

// A RegX represents a fraction of a multi-value register.
// The Index field specifies the index number,
// but the size of the fraction is not specified.
// It must be inferred from the instruction and the register type.
// For example, in a VMOV instruction, RegX{D5, 1} represents
// the top 32 bits of the 64-bit D5 register.
export struct RegX {
    export reg: Reg `json:"Reg"`,
    export index: integer `json:"Index"`,
}

export function (self_recv: RegX).is_arg() {
}

export function (r: RegX).string() -> string {
    return fmt::sprintf("%s[%d]", r.reg, r.index)
}

// A RegList is a register list.
// Bits at indexes x = 0 through 15 indicate whether the corresponding Rx register is in the list.
export type RegList = uint16

export function (self_recv: RegList).is_arg() {
}

export function (r: RegList).string() -> string {
    let buf: bytes::Buffer = bytes::Buffer {}
    fmt::fprintf(&buf, "{")
    let mutable sep = ""
    {
        let mutable i = 0
        while i < 16 {
            if (r & (1 << (i as uint))) != 0 {
                fmt::fprintf(&buf, "%s%s", sep, (i as Reg).string())
                sep = ","
            }
            i += 1
        }
    }
    fmt::fprintf(&buf, "}")
    return buf.string()
}

// An Endian is the argument to the SETEND instruction.
export type Endian = uint8

export const LITTLE_ENDIAN: Endian = 0
export const BIG_ENDIAN: Endian = 1

export function (self_recv: Endian).is_arg() {
}

export function (e: Endian).string() -> string {
    if e != 0 {
        return "BE"
    }
    return "LE"
}

// A Shift describes an ARM shift operation.
export type Shift = uint8

export const SHIFT_LEFT: Shift = 0
export const SHIFT_RIGHT: Shift = 1
export const SHIFT_RIGHT_SIGNED: Shift = 2
export const ROTATE_RIGHT: Shift = 3
export const ROTATE_RIGHT_EXT: Shift = 4

let shift_name = ([string; 5]) { "LSL", "LSR", "ASR", "ROR", "RRX" }

export function (s: Shift).string() -> string {
    if s < 5 {
        return shift_name[s]
    }
    return fmt::sprintf("Shift(%d)", (s as integer))
}

// A RegShift is a register shifted by a constant.
export struct RegShift {
    export reg: Reg `json:"Reg"`,
    export shift: Shift `json:"Shift"`,
    export count: uint8 `json:"Count"`,
}

export function (self_recv: RegShift).is_arg() {
}

export function (r: RegShift).string() -> string {
    return fmt::sprintf("%s %s #%d", r.reg, r.shift, r.count)
}

// A RegShiftReg is a register shifted by a register.
export struct RegShiftReg {
    export reg: Reg `json:"Reg"`,
    export shift: Shift `json:"Shift"`,
    export reg_count: Reg `json:"RegCount"`,
}

export function (self_recv: RegShiftReg).is_arg() {
}

export function (r: RegShiftReg).string() -> string {
    return fmt::sprintf("%s %s %s", r.reg, r.shift, r.reg_count)
}

// A PCRel describes a memory address (usually a code label)
// as a distance relative to the program counter.
// TODO(rsc): Define which program counter (PC+4? PC+8? PC?).
export type PCRel = int32

export function (self_recv: PCRel).is_arg() {
}

export function (r: PCRel).string() -> string {
    return fmt::sprintf("PC%+#x", (r as int32))
}

// An AddrMode is an ARM addressing mode.
export type AddrMode = uint8

const _: AddrMode = 0
export const ADDR_POST_INDEX: AddrMode = 1
export const ADDR_PRE_INDEX: AddrMode = 2
export const ADDR_OFFSET: AddrMode = 3
export const ADDR_LDM: AddrMode = 4
export const ADDR_LDM_WB: AddrMode = 5

// A Mem is a memory reference made up of a base R and index expression X.
// The effective memory address is R or R+X depending on AddrMode.
// The index expression is X = Sign*(Index Shift Count) + Offset,
// but in any instruction either Sign = 0 or Offset = 0.
export struct Mem {
    export base: Reg `json:"Base"`,
    export mode: AddrMode `json:"Mode"`,
    export sign: int8 `json:"Sign"`,
    export index: Reg `json:"Index"`,
    export shift: Shift `json:"Shift"`,
    export count: uint8 `json:"Count"`,
    export offset: int16 `json:"Offset"`,
}

export function (self_recv: Mem).is_arg() {
}

export function (m: Mem).string() -> string {
    let r = m.base.string()
    let mutable x = ""
    if m.sign != 0 {
        x = "+"
        if m.sign < 0 {
            x = "-"
        }
        x += m.index.string()
        if (m.shift != SHIFT_LEFT) or (m.count != 0) {
            x += fmt::sprintf(", %s #%d", m.shift, m.count)
        }
    } else {
        x = fmt::sprintf("#%d", m.offset)
    }
    when m.mode is {
        ADDR_OFFSET => {
            if x == "#0" {
                return fmt::sprintf("[%s]", r)
            }
            return fmt::sprintf("[%s, %s]", r, x)
        }
        ADDR_PRE_INDEX => {
            return fmt::sprintf("[%s, %s]!", r, x)
        }
        ADDR_POST_INDEX => {
            return fmt::sprintf("[%s], %s", r, x)
        }
        ADDR_LDM => {
            if x == "#0" {
                return r
            }
        }
        ADDR_LDM_WB => {
            if x == "#0" {
                return r + "!"
            }
        }
    }
    return fmt::sprintf("[%s Mode(%d) %s]", r, (m.mode as integer), x)
}
