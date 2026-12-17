// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module ppc64asm

import bytes
import fmt

export struct Inst {
    export op: Op `json:"Op"`,
    export enc: uint32 `json:"Enc"`,
    export len: integer `json:"Len"`,
    export suffix_enc: uint32 `json:"SuffixEnc"`,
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

// An Op is an instruction operation.
export type Op = uint16

export function (o: Op).string() -> string {
    if ((o as integer) >= opstr.length()) or (opstr[o] == "") {
        return fmt::sprintf("Op(%d)", (o as integer))
    }
    return opstr[o]
}

// An Arg is a single instruction argument, one of these types: Reg, CondReg, SpReg, Imm, PCRel, Label, or Offset.
export interface Arg {
    function is_arg()
    function string() -> string
}

// An Args holds the instruction arguments.
// If an instruction has fewer than 6 arguments,
// the final elements in the array are nil.
export type Args = [Arg; 6]

// A Reg is a single register. The zero value means R0, not the absence of a register.
// It also includes special registers.
export type Reg = uint16

const _: Reg = 0
export const R0: Reg = 1
export const R1: Reg = 2
export const R2: Reg = 3
export const R3: Reg = 4
export const R4: Reg = 5
export const R5: Reg = 6
export const R6: Reg = 7
export const R7: Reg = 8
export const R8: Reg = 9
export const R9: Reg = 10
export const R10: Reg = 11
export const R11: Reg = 12
export const R12: Reg = 13
export const R13: Reg = 14
export const R14: Reg = 15
export const R15: Reg = 16
export const R16: Reg = 17
export const R17: Reg = 18
export const R18: Reg = 19
export const R19: Reg = 20
export const R20: Reg = 21
export const R21: Reg = 22
export const R22: Reg = 23
export const R23: Reg = 24
export const R24: Reg = 25
export const R25: Reg = 26
export const R26: Reg = 27
export const R27: Reg = 28
export const R28: Reg = 29
export const R29: Reg = 30
export const R30: Reg = 31
export const R31: Reg = 32
export const F0: Reg = 33
export const F1: Reg = 34
export const F2: Reg = 35
export const F3: Reg = 36
export const F4: Reg = 37
export const F5: Reg = 38
export const F6: Reg = 39
export const F7: Reg = 40
export const F8: Reg = 41
export const F9: Reg = 42
export const F10: Reg = 43
export const F11: Reg = 44
export const F12: Reg = 45
export const F13: Reg = 46
export const F14: Reg = 47
export const F15: Reg = 48
export const F16: Reg = 49
export const F17: Reg = 50
export const F18: Reg = 51
export const F19: Reg = 52
export const F20: Reg = 53
export const F21: Reg = 54
export const F22: Reg = 55
export const F23: Reg = 56
export const F24: Reg = 57
export const F25: Reg = 58
export const F26: Reg = 59
export const F27: Reg = 60
export const F28: Reg = 61
export const F29: Reg = 62
export const F30: Reg = 63
export const F31: Reg = 64
export const V0: Reg = 65
export const V1: Reg = 66
export const V2: Reg = 67
export const V3: Reg = 68
export const V4: Reg = 69
export const V5: Reg = 70
export const V6: Reg = 71
export const V7: Reg = 72
export const V8: Reg = 73
export const V9: Reg = 74
export const V10: Reg = 75
export const V11: Reg = 76
export const V12: Reg = 77
export const V13: Reg = 78
export const V14: Reg = 79
export const V15: Reg = 80
export const V16: Reg = 81
export const V17: Reg = 82
export const V18: Reg = 83
export const V19: Reg = 84
export const V20: Reg = 85
export const V21: Reg = 86
export const V22: Reg = 87
export const V23: Reg = 88
export const V24: Reg = 89
export const V25: Reg = 90
export const V26: Reg = 91
export const V27: Reg = 92
export const V28: Reg = 93
export const V29: Reg = 94
export const V30: Reg = 95
export const V31: Reg = 96
export const VS0: Reg = 97
export const VS1: Reg = 98
export const VS2: Reg = 99
export const VS3: Reg = 100
export const VS4: Reg = 101
export const VS5: Reg = 102
export const VS6: Reg = 103
export const VS7: Reg = 104
export const VS8: Reg = 105
export const VS9: Reg = 106
export const VS10: Reg = 107
export const VS11: Reg = 108
export const VS12: Reg = 109
export const VS13: Reg = 110
export const VS14: Reg = 111
export const VS15: Reg = 112
export const VS16: Reg = 113
export const VS17: Reg = 114
export const VS18: Reg = 115
export const VS19: Reg = 116
export const VS20: Reg = 117
export const VS21: Reg = 118
export const VS22: Reg = 119
export const VS23: Reg = 120
export const VS24: Reg = 121
export const VS25: Reg = 122
export const VS26: Reg = 123
export const VS27: Reg = 124
export const VS28: Reg = 125
export const VS29: Reg = 126
export const VS30: Reg = 127
export const VS31: Reg = 128
export const VS32: Reg = 129
export const VS33: Reg = 130
export const VS34: Reg = 131
export const VS35: Reg = 132
export const VS36: Reg = 133
export const VS37: Reg = 134
export const VS38: Reg = 135
export const VS39: Reg = 136
export const VS40: Reg = 137
export const VS41: Reg = 138
export const VS42: Reg = 139
export const VS43: Reg = 140
export const VS44: Reg = 141
export const VS45: Reg = 142
export const VS46: Reg = 143
export const VS47: Reg = 144
export const VS48: Reg = 145
export const VS49: Reg = 146
export const VS50: Reg = 147
export const VS51: Reg = 148
export const VS52: Reg = 149
export const VS53: Reg = 150
export const VS54: Reg = 151
export const VS55: Reg = 152
export const VS56: Reg = 153
export const VS57: Reg = 154
export const VS58: Reg = 155
export const VS59: Reg = 156
export const VS60: Reg = 157
export const VS61: Reg = 158
export const VS62: Reg = 159
export const VS63: Reg = 160
export const A0: Reg = 161
export const A1: Reg = 162
export const A2: Reg = 163
export const A3: Reg = 164
export const A4: Reg = 165
export const A5: Reg = 166
export const A6: Reg = 167
export const A7: Reg = 168

export function (self_recv: Reg).is_arg() {
}

export function (r: Reg).string() -> string {
    when {
        ((R0 <= r) and (r <= R31)) => {
            return fmt::sprintf("r%d", ((r - R0) as integer))
        }
        ((F0 <= r) and (r <= F31)) => {
            return fmt::sprintf("f%d", ((r - F0) as integer))
        }
        ((V0 <= r) and (r <= V31)) => {
            return fmt::sprintf("v%d", ((r - V0) as integer))
        }
        ((VS0 <= r) and (r <= VS63)) => {
            return fmt::sprintf("vs%d", ((r - VS0) as integer))
        }
        ((A0 <= r) and (r <= A7)) => {
            return fmt::sprintf("a%d", ((r - A0) as integer))
        }
        _ => {
            return fmt::sprintf("Reg(%d)", (r as integer))
        }
    }
}

// CondReg is a bit or field in the condition register.
export type CondReg = int8

const _: CondReg = 0
// Condition Regster bits
export const COND0_LT: CondReg = 1
export const COND0_GT: CondReg = 2
export const COND0_EQ: CondReg = 3
export const COND0_SO: CondReg = 4
export const COND1_LT: CondReg = 5
export const COND1_GT: CondReg = 6
export const COND1_EQ: CondReg = 7
export const COND1_SO: CondReg = 8
export const COND2_LT: CondReg = 9
export const COND2_GT: CondReg = 10
export const COND2_EQ: CondReg = 11
export const COND2_SO: CondReg = 12
export const COND3_LT: CondReg = 13
export const COND3_GT: CondReg = 14
export const COND3_EQ: CondReg = 15
export const COND3_SO: CondReg = 16
export const COND4_LT: CondReg = 17
export const COND4_GT: CondReg = 18
export const COND4_EQ: CondReg = 19
export const COND4_SO: CondReg = 20
export const COND5_LT: CondReg = 21
export const COND5_GT: CondReg = 22
export const COND5_EQ: CondReg = 23
export const COND5_SO: CondReg = 24
export const COND6_LT: CondReg = 25
export const COND6_GT: CondReg = 26
export const COND6_EQ: CondReg = 27
export const COND6_SO: CondReg = 28
export const COND7_LT: CondReg = 29
export const COND7_GT: CondReg = 30
export const COND7_EQ: CondReg = 31
export const COND7_SO: CondReg = 32
// Condition Register Fields
export const CR0: CondReg = 33
export const CR1: CondReg = 34
export const CR2: CondReg = 35
export const CR3: CondReg = 36
export const CR4: CondReg = 37
export const CR5: CondReg = 38
export const CR6: CondReg = 39
export const CR7: CondReg = 40

export function (self_recv: CondReg).is_arg() {
}

export function (c: CondReg).string() -> string {
    when {
        _ => {
            return fmt::sprintf("CondReg(%d)", (c as integer))
        }
        (c >= CR0) => {
            return fmt::sprintf("CR%d", ((c - CR0) as integer))
        }
        ((c >= COND0_LT) and (c < CR0)) => {
            return fmt::sprintf("Cond%d%s", (((c - COND0_LT) / 4) as integer), ([string; 4]) { "LT", "GT", "EQ", "SO" }[(c - COND0_LT) % 4])
        }
    }
}

// SpReg is a special register, its meaning depends on Op.
export type SpReg = uint16

export const SP_REG_ZERO: SpReg = 0

export function (self_recv: SpReg).is_arg() {
}

export function (s: SpReg).string() -> string {
    return fmt::sprintf("SpReg(%d)", (s as integer))
}

// PCRel is a PC-relative offset, used only in branch instructions.
export type PCRel = int32

export function (self_recv: PCRel).is_arg() {
}

export function (r: PCRel).string() -> string {
    return fmt::sprintf("PC%+#x", (r as int32))
}

// A Label is a code (text) address, used only in absolute branch instructions.
export type Label = uint32

export function (self_recv: Label).is_arg() {
}

export function (l: Label).string() -> string {
    return fmt::sprintf("%#x", (l as uint32))
}

// Imm represents an immediate number.
export type Imm = int64

export function (self_recv: Imm).is_arg() {
}

export function (i: Imm).string() -> string {
    return fmt::sprintf("%d", (i as int32))
}

// Offset represents a memory offset immediate.
export type Offset = int64

export function (self_recv: Offset).is_arg() {
}

export function (o: Offset).string() -> string {
    return fmt::sprintf("%+d", (o as int32))
}
