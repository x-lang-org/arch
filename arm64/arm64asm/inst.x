// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module arm64asm

import fmt
import strings

// An Op is an ARM64 opcode.
export type Op = uint16

export function (op: Op).string() -> string {
    if (op >= (opstr.length() as Op)) or (opstr[op] == "") {
        if sve_is_op(op) {
            return sve_op_string(op)
        }
        return fmt::sprintf("Op(%d)", (op as integer))
    }
    return opstr[op]
}

// An Inst is a single instruction.
export struct Inst {
    export op: Op `json:"Op"`,
    export enc: uint32 `json:"Enc"`,
    export args: Args `json:"Args"`,
}

export function (i: Inst).string() -> string {
    let mutable args: [string] = nil
    for arg in i.args {
        if arg == nil {
            break
        }
        args = args.appending(arg.string())
    }
    return i.op.string() + " " + strings::join(args, ", ")
}

// An Args holds the instruction arguments.
// If an instruction has fewer than 5 arguments,
// the final elements in the array are nil.
export type Args = [Arg; 5]

// An Arg is a single instruction argument, one of these types:
// Reg, RegSP, ImmShift, RegExtshiftAmount, PCRel, MemImmediate,
// MemExtend, Imm, Imm64, Imm_hint, Imm_clrex, Imm_dcps, Cond,
// Imm_c, Imm_option, Imm_prfop, Pstatefield, Systemreg, Imm_fp
// RegisterWithArrangement, RegisterWithArrangementAndIndex,
// ImmSigned, MemScaledVL, MemVectorBase, MemVectorIndex, VLGroup.
export interface Arg {
    private function is_arg()
    function string() -> string
}

// A Reg is a single register.
// The zero value denotes W0, not the absence of a register.
export type Reg = uint16

export const W0: Reg = 0
export const W1: Reg = 1
export const W2: Reg = 2
export const W3: Reg = 3
export const W4: Reg = 4
export const W5: Reg = 5
export const W6: Reg = 6
export const W7: Reg = 7
export const W8: Reg = 8
export const W9: Reg = 9
export const W10: Reg = 10
export const W11: Reg = 11
export const W12: Reg = 12
export const W13: Reg = 13
export const W14: Reg = 14
export const W15: Reg = 15
export const W16: Reg = 16
export const W17: Reg = 17
export const W18: Reg = 18
export const W19: Reg = 19
export const W20: Reg = 20
export const W21: Reg = 21
export const W22: Reg = 22
export const W23: Reg = 23
export const W24: Reg = 24
export const W25: Reg = 25
export const W26: Reg = 26
export const W27: Reg = 27
export const W28: Reg = 28
export const W29: Reg = 29
export const W30: Reg = 30
export const WZR: Reg = 31
export const X0: Reg = 32
export const X1: Reg = 33
export const X2: Reg = 34
export const X3: Reg = 35
export const X4: Reg = 36
export const X5: Reg = 37
export const X6: Reg = 38
export const X7: Reg = 39
export const X8: Reg = 40
export const X9: Reg = 41
export const X10: Reg = 42
export const X11: Reg = 43
export const X12: Reg = 44
export const X13: Reg = 45
export const X14: Reg = 46
export const X15: Reg = 47
export const X16: Reg = 48
export const X17: Reg = 49
export const X18: Reg = 50
export const X19: Reg = 51
export const X20: Reg = 52
export const X21: Reg = 53
export const X22: Reg = 54
export const X23: Reg = 55
export const X24: Reg = 56
export const X25: Reg = 57
export const X26: Reg = 58
export const X27: Reg = 59
export const X28: Reg = 60
export const X29: Reg = 61
export const X30: Reg = 62
export const XZR: Reg = 63
export const B0: Reg = 64
export const B1: Reg = 65
export const B2: Reg = 66
export const B3: Reg = 67
export const B4: Reg = 68
export const B5: Reg = 69
export const B6: Reg = 70
export const B7: Reg = 71
export const B8: Reg = 72
export const B9: Reg = 73
export const B10: Reg = 74
export const B11: Reg = 75
export const B12: Reg = 76
export const B13: Reg = 77
export const B14: Reg = 78
export const B15: Reg = 79
export const B16: Reg = 80
export const B17: Reg = 81
export const B18: Reg = 82
export const B19: Reg = 83
export const B20: Reg = 84
export const B21: Reg = 85
export const B22: Reg = 86
export const B23: Reg = 87
export const B24: Reg = 88
export const B25: Reg = 89
export const B26: Reg = 90
export const B27: Reg = 91
export const B28: Reg = 92
export const B29: Reg = 93
export const B30: Reg = 94
export const B31: Reg = 95
export const H0: Reg = 96
export const H1: Reg = 97
export const H2: Reg = 98
export const H3: Reg = 99
export const H4: Reg = 100
export const H5: Reg = 101
export const H6: Reg = 102
export const H7: Reg = 103
export const H8: Reg = 104
export const H9: Reg = 105
export const H10: Reg = 106
export const H11: Reg = 107
export const H12: Reg = 108
export const H13: Reg = 109
export const H14: Reg = 110
export const H15: Reg = 111
export const H16: Reg = 112
export const H17: Reg = 113
export const H18: Reg = 114
export const H19: Reg = 115
export const H20: Reg = 116
export const H21: Reg = 117
export const H22: Reg = 118
export const H23: Reg = 119
export const H24: Reg = 120
export const H25: Reg = 121
export const H26: Reg = 122
export const H27: Reg = 123
export const H28: Reg = 124
export const H29: Reg = 125
export const H30: Reg = 126
export const H31: Reg = 127
export const S0: Reg = 128
export const S1: Reg = 129
export const S2: Reg = 130
export const S3: Reg = 131
export const S4: Reg = 132
export const S5: Reg = 133
export const S6: Reg = 134
export const S7: Reg = 135
export const S8: Reg = 136
export const S9: Reg = 137
export const S10: Reg = 138
export const S11: Reg = 139
export const S12: Reg = 140
export const S13: Reg = 141
export const S14: Reg = 142
export const S15: Reg = 143
export const S16: Reg = 144
export const S17: Reg = 145
export const S18: Reg = 146
export const S19: Reg = 147
export const S20: Reg = 148
export const S21: Reg = 149
export const S22: Reg = 150
export const S23: Reg = 151
export const S24: Reg = 152
export const S25: Reg = 153
export const S26: Reg = 154
export const S27: Reg = 155
export const S28: Reg = 156
export const S29: Reg = 157
export const S30: Reg = 158
export const S31: Reg = 159
export const D0: Reg = 160
export const D1: Reg = 161
export const D2: Reg = 162
export const D3: Reg = 163
export const D4: Reg = 164
export const D5: Reg = 165
export const D6: Reg = 166
export const D7: Reg = 167
export const D8: Reg = 168
export const D9: Reg = 169
export const D10: Reg = 170
export const D11: Reg = 171
export const D12: Reg = 172
export const D13: Reg = 173
export const D14: Reg = 174
export const D15: Reg = 175
export const D16: Reg = 176
export const D17: Reg = 177
export const D18: Reg = 178
export const D19: Reg = 179
export const D20: Reg = 180
export const D21: Reg = 181
export const D22: Reg = 182
export const D23: Reg = 183
export const D24: Reg = 184
export const D25: Reg = 185
export const D26: Reg = 186
export const D27: Reg = 187
export const D28: Reg = 188
export const D29: Reg = 189
export const D30: Reg = 190
export const D31: Reg = 191
export const Q0: Reg = 192
export const Q1: Reg = 193
export const Q2: Reg = 194
export const Q3: Reg = 195
export const Q4: Reg = 196
export const Q5: Reg = 197
export const Q6: Reg = 198
export const Q7: Reg = 199
export const Q8: Reg = 200
export const Q9: Reg = 201
export const Q10: Reg = 202
export const Q11: Reg = 203
export const Q12: Reg = 204
export const Q13: Reg = 205
export const Q14: Reg = 206
export const Q15: Reg = 207
export const Q16: Reg = 208
export const Q17: Reg = 209
export const Q18: Reg = 210
export const Q19: Reg = 211
export const Q20: Reg = 212
export const Q21: Reg = 213
export const Q22: Reg = 214
export const Q23: Reg = 215
export const Q24: Reg = 216
export const Q25: Reg = 217
export const Q26: Reg = 218
export const Q27: Reg = 219
export const Q28: Reg = 220
export const Q29: Reg = 221
export const Q30: Reg = 222
export const Q31: Reg = 223
export const V0: Reg = 224
export const V1: Reg = 225
export const V2: Reg = 226
export const V3: Reg = 227
export const V4: Reg = 228
export const V5: Reg = 229
export const V6: Reg = 230
export const V7: Reg = 231
export const V8: Reg = 232
export const V9: Reg = 233
export const V10: Reg = 234
export const V11: Reg = 235
export const V12: Reg = 236
export const V13: Reg = 237
export const V14: Reg = 238
export const V15: Reg = 239
export const V16: Reg = 240
export const V17: Reg = 241
export const V18: Reg = 242
export const V19: Reg = 243
export const V20: Reg = 244
export const V21: Reg = 245
export const V22: Reg = 246
export const V23: Reg = 247
export const V24: Reg = 248
export const V25: Reg = 249
export const V26: Reg = 250
export const V27: Reg = 251
export const V28: Reg = 252
export const V29: Reg = 253
export const V30: Reg = 254
export const V31: Reg = 255
export const WSP = WZR
export const SP = XZR

function (self_recv: Reg).is_arg() {
}

export function (r: Reg).string() -> string {
    when {
        (r == WZR) => {
            return "WZR"
        }
        (r == XZR) => {
            return "XZR"
        }
        ((W0 <= r) and (r <= W30)) => {
            return fmt::sprintf("W%d", ((r - W0) as integer))
        }
        ((X0 <= r) and (r <= X30)) => {
            return fmt::sprintf("X%d", ((r - X0) as integer))
        }
        ((B0 <= r) and (r <= B31)) => {
            return fmt::sprintf("B%d", ((r - B0) as integer))
        }
        ((H0 <= r) and (r <= H31)) => {
            return fmt::sprintf("H%d", ((r - H0) as integer))
        }
        ((S0 <= r) and (r <= S31)) => {
            return fmt::sprintf("S%d", ((r - S0) as integer))
        }
        ((D0 <= r) and (r <= D31)) => {
            return fmt::sprintf("D%d", ((r - D0) as integer))
        }
        ((Q0 <= r) and (r <= Q31)) => {
            return fmt::sprintf("Q%d", ((r - Q0) as integer))
        }
        ((V0 <= r) and (r <= V31)) => {
            return fmt::sprintf("V%d", ((r - V0) as integer))
        }
        _ => {
            {
                let s = sve_reg_string(r)
                if s != "" {
                    return s
                }
            }
            return fmt::sprintf("Reg(%d)", (r as integer))
        }
    }
}

// A RegSP represent a register and X31/W31 is regarded as SP/WSP.
export type RegSP = Reg

function (self_recv: RegSP).is_arg() {
}

export function (r: RegSP).string() -> string {
    when (r as Reg) is {
        WSP => {
            return "WSP"
        }
        SP => {
            return "SP"
        }
        _ => {
            return (r as Reg).string()
        }
    }
}

export struct ImmShift {
    imm: uint16,
    shift: uint8,
}

function (self_recv: ImmShift).is_arg() {
}

export function (is_: ImmShift).string() -> string {
    if is_.shift == 0 {
        return fmt::sprintf("#%#x", is_.imm)
    }
    if is_.shift < 128 {
        return fmt::sprintf("#%#x, LSL #%d", is_.imm, is_.shift)
    }
    return fmt::sprintf("#%#x, MSL #%d", is_.imm, is_.shift - 128)
}

export type ExtShift = uint8

const _: ExtShift = 0
const UXTB_1: ExtShift = 1
const UXTH_1: ExtShift = 2
const UXTW: ExtShift = 3
const UXTX: ExtShift = 4
const SXTB_1: ExtShift = 5
const SXTH_1: ExtShift = 6
const SXTW_1: ExtShift = 7
const SXTX: ExtShift = 8
const LSL_1: ExtShift = 9
const LSR_1: ExtShift = 10
const ASR_1: ExtShift = 11
const ROR_1: ExtShift = 12

export function (ext_shift: ExtShift).string() -> string {
    when ext_shift is {
        UXTB_1 => {
            return "UXTB"
        }
        UXTH_1 => {
            return "UXTH"
        }
        UXTW => {
            return "UXTW"
        }
        UXTX => {
            return "UXTX"
        }
        SXTB_1 => {
            return "SXTB"
        }
        SXTH_1 => {
            return "SXTH"
        }
        SXTW_1 => {
            return "SXTW"
        }
        SXTX => {
            return "SXTX"
        }
        LSL_1 => {
            return "LSL"
        }
        LSR_1 => {
            return "LSR"
        }
        ASR_1 => {
            return "ASR"
        }
        ROR_1 => {
            return "ROR"
        }
    }
    return ""
}

export struct RegExtshiftAmount {
    reg: Reg,
    ext_shift: ExtShift,
    amount: uint8,
    show_zero: boolean,
}

function (self_recv: RegExtshiftAmount).is_arg() {
}

export function (rea: RegExtshiftAmount).string() -> string {
    let mutable buf = rea.reg.string()
    if rea.ext_shift != (0 as ExtShift) {
        buf += ", " + rea.ext_shift.string()
        if rea.amount != 0 {
            buf += fmt::sprintf(" #%d", rea.amount)
        } else {
            if rea.show_zero {
                buf += fmt::sprintf(" #%d", rea.amount)
            }
        }
    }
    return buf
}

// A PCRel describes a memory address (usually a code label)
// as a distance relative to the program counter.
export type PCRel = int64

function (self_recv: PCRel).is_arg() {
}

export function (r: PCRel).string() -> string {
    return fmt::sprintf(".%+#x", (r as uint64))
}

// An AddrMode is an ARM addressing mode.
export type AddrMode = uint8

const _: AddrMode = 0
export const ADDR_POST_INDEX: AddrMode = 1
export const ADDR_PRE_INDEX: AddrMode = 2
export const ADDR_OFFSET: AddrMode = 3
export const ADDR_POST_REG: AddrMode = 4

// A MemImmediate is a memory reference made up of a base R and immediate X.
// The effective memory address is R or R+X depending on AddrMode.
export struct MemImmediate {
    export base: RegSP `json:"Base"`,
    export mode: AddrMode `json:"Mode"`,
    imm: int32,
}

function (self_recv: MemImmediate).is_arg() {
}

export function (m: MemImmediate).string() -> string {
    let r = m.base.string()
    let x = fmt::sprintf("#%d", m.imm)
    when m.mode is {
        ADDR_OFFSET => {
            if x == "#0" {
                return fmt::sprintf("[%s]", r)
            }
            return fmt::sprintf("[%s,%s]", r, x)
        }
        ADDR_PRE_INDEX => {
            return fmt::sprintf("[%s,%s]!", r, x)
        }
        ADDR_POST_INDEX => {
            return fmt::sprintf("[%s],%s", r, x)
        }
        ADDR_POST_REG => {
            let post = (X0 as Reg) + (m.imm as Reg)
            let post_r = post.string()
            return fmt::sprintf("[%s], %s", r, post_r)
        }
    }
    return "unimplemented!"
}

// A MemExtend is a memory reference made up of a base R and index expression X.
// The effective memory address is R or R+X depending on Index, Extend and Amount.
export struct MemExtend {
    export base: RegSP `json:"Base"`,
    export index: Reg `json:"Index"`,
    export extend: ExtShift `json:"Extend"`,
    export amount: uint8 `json:"Amount"`,
    export shift_must_be_zero: boolean `json:"ShiftMustBeZero"`,
}

function (self_recv: MemExtend).is_arg() {
}

export function (m: MemExtend).string() -> string {
    let rbase = m.base.string()
    let r_index = m.index.string()
    if m.shift_must_be_zero {
        if m.amount != 0 {
            return fmt::sprintf("[%s,%s,%s #0]", rbase, r_index, m.extend.string())
        } else {
            if m.extend != LSL_1 {
                return fmt::sprintf("[%s,%s,%s]", rbase, r_index, m.extend.string())
            } else {
                return fmt::sprintf("[%s,%s]", rbase, r_index)
            }
        }
    } else {
        if m.amount != 0 {
            return fmt::sprintf("[%s,%s,%s #%d]", rbase, r_index, m.extend.string(), m.amount)
        } else {
            if m.extend != LSL_1 {
                return fmt::sprintf("[%s,%s,%s]", rbase, r_index, m.extend.string())
            } else {
                return fmt::sprintf("[%s,%s]", rbase, r_index)
            }
        }
    }
}

// An Imm is an integer constant.
export struct Imm {
    export imm: uint32 `json:"Imm"`,
    export decimal: boolean `json:"Decimal"`,
}

function (self_recv: Imm).is_arg() {
}

export function (i: Imm).string() -> string {
    if not i.decimal {
        return fmt::sprintf("#%#x", i.imm)
    } else {
        return fmt::sprintf("#%d", i.imm)
    }
}

export struct Imm64 {
    export imm: uint64 `json:"Imm"`,
    export decimal: boolean `json:"Decimal"`,
}

function (self_recv: Imm64).is_arg() {
}

export function (i: Imm64).string() -> string {
    if not i.decimal {
        return fmt::sprintf("#%#x", i.imm)
    } else {
        return fmt::sprintf("#%d", i.imm)
    }
}

// An Imm_hint is an integer constant for HINT instruction.
export type Imm_hint = uint8

function (self_recv: Imm_hint).is_arg() {
}

export function (i: Imm_hint).string() -> string {
    return fmt::sprintf("#%#x", (i as uint32))
}

// An Imm_clrex is an integer constant for CLREX instruction.
export type Imm_clrex = uint8

function (self_recv: Imm_clrex).is_arg() {
}

export function (i: Imm_clrex).string() -> string {
    if i == 15 {
        return ""
    }
    return fmt::sprintf("#%#x", (i as uint32))
}

// An Imm_dcps is an integer constant for DCPS[123] instruction.
export type Imm_dcps = uint16

function (self_recv: Imm_dcps).is_arg() {
}

export function (i: Imm_dcps).string() -> string {
    if i == 0 {
        return ""
    }
    return fmt::sprintf("#%#x", (i as uint32))
}

// Standard conditions.
export struct Cond {
    export value: uint8 `json:"Value"`,
    export invert: boolean `json:"Invert"`,
}

function (self_recv: Cond).is_arg() {
}

export function (c: Cond).string() -> string {
    let cond31 = c.value >> 1
    let mutable invert = (((c.value & 1) == 1) as boolean)
    invert = (invert != c.invert)
    when cond31 is {
        0 => {
            if invert {
                return "NE"
            } else {
                return "EQ"
            }
        }
        1 => {
            if invert {
                return "CC"
            } else {
                return "CS"
            }
        }
        2 => {
            if invert {
                return "PL"
            } else {
                return "MI"
            }
        }
        3 => {
            if invert {
                return "VC"
            } else {
                return "VS"
            }
        }
        4 => {
            if invert {
                return "LS"
            } else {
                return "HI"
            }
        }
        5 => {
            if invert {
                return "LT"
            } else {
                return "GE"
            }
        }
        6 => {
            if invert {
                return "LE"
            } else {
                return "GT"
            }
        }
        7 => {
            return "AL"
        }
    }
    return ""
}

// An Imm_c is an integer constant for SYS/SYSL/TLBI instruction.
export type Imm_c = uint8

function (self_recv: Imm_c).is_arg() {
}

export function (i: Imm_c).string() -> string {
    return fmt::sprintf("C%d", (i as uint8))
}

// An Imm_option is an integer constant for DMB/DSB/ISB instruction.
export type Imm_option = uint8

function (self_recv: Imm_option).is_arg() {
}

export function (i: Imm_option).string() -> string {
    when (i as uint8) is {
        15 => {
            return "SY"
        }
        14 => {
            return "ST"
        }
        13 => {
            return "LD"
        }
        11 => {
            return "ISH"
        }
        10 => {
            return "ISHST"
        }
        9 => {
            return "ISHLD"
        }
        7 => {
            return "NSH"
        }
        6 => {
            return "NSHST"
        }
        5 => {
            return "NSHLD"
        }
        3 => {
            return "OSH"
        }
        2 => {
            return "OSHST"
        }
        1 => {
            return "OSHLD"
        }
    }
    return fmt::sprintf("#%#02x", (i as uint8))
}

// An Imm_prfop is an integer constant for PRFM instruction.
export type Imm_prfop = uint8

function (self_recv: Imm_prfop).is_arg() {
}

export function (i: Imm_prfop).string() -> string {
    let prf_type = (i >> 3) & ((1 << 2) - 1)
    let prf_target = (i >> 1) & ((1 << 2) - 1)
    let prf_policy = i & 1
    let mutable result: string = ""
    when prf_type is {
        0 => {
            result = "PLD"
        }
        1 => {
            result = "PLI"
        }
        2 => {
            result = "PST"
        }
        3 => {
            return fmt::sprintf("#%#02x", (i as uint8))
        }
    }
    when prf_target is {
        0 => {
            result += "L1"
        }
        1 => {
            result += "L2"
        }
        2 => {
            result += "L3"
        }
        3 => {
            return fmt::sprintf("#%#02x", (i as uint8))
        }
    }
    if prf_policy == 0 {
        result += "KEEP"
    } else {
        result += "STRM"
    }
    return result
}

export type Pstatefield = uint8

export const SP_SEL: Pstatefield = 0
export const DAIF_SET: Pstatefield = 1
export const DAIF_CLR: Pstatefield = 2

function (self_recv: Pstatefield).is_arg() {
}

export function (p: Pstatefield).string() -> string {
    when p is {
        SP_SEL => {
            return "SPSel"
        }
        DAIF_SET => {
            return "DAIFSet"
        }
        DAIF_CLR => {
            return "DAIFClr"
        }
        _ => {
            return "unimplemented"
        }
    }
}

export struct Systemreg {
    op0: uint8,
    op1: uint8,
    cn: uint8,
    cm: uint8,
    op2: uint8,
}

function (self_recv: Systemreg).is_arg() {
}

export function (s: Systemreg).string() -> string {
    return fmt::sprintf("S%d_%d_C%d_C%d_%d", s.op0, s.op1, s.cn, s.cm, s.op2)
}

// An Imm_fp is a signed floating-point constant.
export struct Imm_fp {
    s: uint8,
    exp: int8,
    pre: uint8,
}

function (self_recv: Imm_fp).is_arg() {
}

export function (i: Imm_fp).string() -> string {
    let mutable s: int16 = 0
    let mutable pre: int16 = 0
    let mutable numerator: int16 = 0
    let mutable denominator: int16 = 0
    let mutable result: float = 0.0
    if i.s == 0 {
        s = 1
    } else {
        s = -1
    }
    pre = s * ((16 + i.pre) as int16)
    if i.exp > 0 {
        numerator = (pre << (i.exp as uint8))
        denominator = 16
    } else {
        numerator = pre
        denominator = (16 << ((-1 * i.exp) as uint8))
    }
    result = (numerator as float) / (denominator as float)
    return fmt::sprintf("#%.18e", result)
}

export type Arrangement = uint8

const _: Arrangement = 0
export const ARRANGEMENT_B: Arrangement = 1
export const ARRANGEMENT8_B: Arrangement = 2
export const ARRANGEMENT16_B: Arrangement = 3
export const ARRANGEMENT_H: Arrangement = 4
export const ARRANGEMENT4_H: Arrangement = 5
export const ARRANGEMENT8_H: Arrangement = 6
export const ARRANGEMENT_S: Arrangement = 7
export const ARRANGEMENT2_S: Arrangement = 8
export const ARRANGEMENT4_S: Arrangement = 9
export const ARRANGEMENT_D: Arrangement = 10
export const ARRANGEMENT1_D: Arrangement = 11
export const ARRANGEMENT2_D: Arrangement = 12
export const ARRANGEMENT1_Q: Arrangement = 13

export function (a: Arrangement).string() -> string {
    let mutable result: string = ""
    _ = result
    when a is {
        ARRANGEMENT_B => {
            result = ".B"
        }
        ARRANGEMENT8_B => {
            result = ".8B"
        }
        ARRANGEMENT16_B => {
            result = ".16B"
        }
        ARRANGEMENT_H => {
            result = ".H"
        }
        ARRANGEMENT4_H => {
            result = ".4H"
        }
        ARRANGEMENT8_H => {
            result = ".8H"
        }
        ARRANGEMENT_S => {
            result = ".S"
        }
        ARRANGEMENT2_S => {
            result = ".2S"
        }
        ARRANGEMENT4_S => {
            result = ".4S"
        }
        ARRANGEMENT_D => {
            result = ".D"
        }
        ARRANGEMENT1_D => {
            result = ".1D"
        }
        ARRANGEMENT2_D => {
            result = ".2D"
        }
        ARRANGEMENT1_Q => {
            result = ".1Q"
        }
        _ => {
            result = sve_arrangement_string(a)
        }
    }
    return result
}

// Register with arrangement: <Vd>.<T>, { <Vt>.8B, <Vt2>.8B},
export struct RegisterWithArrangement {
    r: Reg,
    a: Arrangement,
    cnt: uint8,
}

function (self_recv: RegisterWithArrangement).is_arg() {
}

export function (r: RegisterWithArrangement).string() -> string {
    {
        let (n, rng) = list_count(r.cnt)
        if rng or (file_base(r.r) != V0) {
            if n == 0 {
                return r.r.string() + r.a.string()
            }
            return sve_list_string(r.r, r.a, n)
        }
    }
    let mutable result = r.r.string()
    result += r.a.string()
    if r.cnt > 0 {
        result = "{" + result
        if r.cnt == 2 {
            let r1 = V0 + (((((r.r as uint16) - (V0 as uint16)) + 1) & 31) as Reg)
            result += ", " + r1.string() + r.a.string()
        } else if r.cnt > 2 {
            if ((r.cnt as uint16) + (((r.r as uint16) - (V0 as uint16)) & 31)) > 32 {
                {
                    let mutable i = 1
                    while i < (r.cnt as integer) {
                        let cur = V0 + (((((r.r as uint16) - (V0 as uint16)) + (i as uint16)) & 31) as Reg)
                        result += ", " + cur.string() + r.a.string()
                        i += 1
                    }
                }
            } else {
                let r1_1 = V0 + ((((((r.r as uint16) - (V0 as uint16)) + (r.cnt as uint16)) - 1) & 31) as Reg)
                result += "-" + r1_1.string() + r.a.string()
            }
        }
        result += "}"
    }
    return result
}

// Register with arrangement and index:
//
//	<Vm>.<Ts>[<index>],
//	{ <Vt>.B, <Vt2>.B }[<index>].
export struct RegisterWithArrangementAndIndex {
    r: Reg,
    a: Arrangement,
    index: uint8,
    cnt: uint8,
}

function (self_recv: RegisterWithArrangementAndIndex).is_arg() {
}

export function (r: RegisterWithArrangementAndIndex).string() -> string {
    {
        let (n, rng) = list_count(r.cnt)
        if rng or (file_base(r.r) != V0) {
            let mutable s = r.r.string() + r.a.string()
            if n > 1 {
                s = sve_list_string(r.r, r.a, n)
            }
            return fmt::sprintf("%s[%d]", s, r.index)
        }
    }
    let mutable result = r.r.string()
    result += r.a.string()
    if r.cnt > 0 {
        result = "{" + result
        if r.cnt == 2 {
            let r1 = V0 + (((((r.r as uint16) - (V0 as uint16)) + 1) & 31) as Reg)
            result += ", " + r1.string() + r.a.string()
        } else if r.cnt > 2 {
            if ((r.cnt as uint16) + (((r.r as uint16) - (V0 as uint16)) & 31)) > 32 {
                {
                    let mutable i = 1
                    while i < (r.cnt as integer) {
                        let cur = V0 + (((((r.r as uint16) - (V0 as uint16)) + (i as uint16)) & 31) as Reg)
                        result += ", " + cur.string() + r.a.string()
                        i += 1
                    }
                }
            } else {
                let r1_1 = V0 + ((((((r.r as uint16) - (V0 as uint16)) + (r.cnt as uint16)) - 1) & 31) as Reg)
                result += "-" + r1_1.string() + r.a.string()
            }
        }
        result += "}"
    }
    return fmt::sprintf("%s[%d]", result, r.index)
}

struct SysOp {
    op: SysInstFields,
    r: Reg,
    has_operand2: boolean,
}

function (s: SysOp).is_arg() {
}

export function (s: SysOp).string() -> string {
    let mutable result = s.op.string()
    if s.has_operand2 {
        result += ", " + s.r.string()
    }
    return result
}

struct SysInstFields {
    op1: uint8,
    cn: uint8,
    cm: uint8,
    op2: uint8,
}

struct SysInstAttrs {
    typ: Sys,
    name: string,
    has_operand2: boolean,
}

function (s: SysInstFields).is_arg() {
}

function (s: SysInstFields).get_attrs() -> SysInstAttrs {
    let (attrs, ok) = sys_insts_attrs[SysInstFields { op1: s.op1, cn: s.cn, cm: s.cm, op2: s.op2 }]
    if not ok {
        return SysInstAttrs { typ: SYS_SYS }
    }
    return attrs
}

export function (s: SysInstFields).string() -> string {
    return s.get_attrs().name
}

function (s: SysInstFields).get_type() -> Sys {
    return s.get_attrs().typ
}

let sys_insts_attrs = ({SysInstFields: SysInstAttrs}) { SysInstFields { op1: 0, cn: 8, cm: 3, op2: 0 }: SysInstAttrs { typ: SYS_TLBI, name: "VMALLE1IS", has_operand2: false }, SysInstFields { op1: 0, cn: 8, cm: 3, op2: 1 }: SysInstAttrs { typ: SYS_TLBI, name: "VAE1IS", has_operand2: true }, SysInstFields { op1: 0, cn: 8, cm: 3, op2: 2 }: SysInstAttrs { typ: SYS_TLBI, name: "ASIDE1IS", has_operand2: true }, SysInstFields { op1: 0, cn: 8, cm: 3, op2: 3 }: SysInstAttrs { typ: SYS_TLBI, name: "VAAE1IS", has_operand2: true }, SysInstFields { op1: 0, cn: 8, cm: 3, op2: 5 }: SysInstAttrs { typ: SYS_TLBI, name: "VALE1IS", has_operand2: true }, SysInstFields { op1: 0, cn: 8, cm: 3, op2: 7 }: SysInstAttrs { typ: SYS_TLBI, name: "VAALE1IS", has_operand2: true }, SysInstFields { op1: 0, cn: 8, cm: 7, op2: 0 }: SysInstAttrs { typ: SYS_TLBI, name: "VMALLE1", has_operand2: false }, SysInstFields { op1: 0, cn: 8, cm: 7, op2: 1 }: SysInstAttrs { typ: SYS_TLBI, name: "VAE1", has_operand2: true }, SysInstFields { op1: 0, cn: 8, cm: 7, op2: 2 }: SysInstAttrs { typ: SYS_TLBI, name: "ASIDE1", has_operand2: true }, SysInstFields { op1: 0, cn: 8, cm: 7, op2: 3 }: SysInstAttrs { typ: SYS_TLBI, name: "VAAE1", has_operand2: true }, SysInstFields { op1: 0, cn: 8, cm: 7, op2: 5 }: SysInstAttrs { typ: SYS_TLBI, name: "VALE1", has_operand2: true }, SysInstFields { op1: 0, cn: 8, cm: 7, op2: 7 }: SysInstAttrs { typ: SYS_TLBI, name: "VAALE1", has_operand2: true }, SysInstFields { op1: 4, cn: 8, cm: 0, op2: 1 }: SysInstAttrs { typ: SYS_TLBI, name: "IPAS2E1IS", has_operand2: true }, SysInstFields { op1: 4, cn: 8, cm: 0, op2: 5 }: SysInstAttrs { typ: SYS_TLBI, name: "IPAS2LE1IS", has_operand2: true }, SysInstFields { op1: 4, cn: 8, cm: 3, op2: 0 }: SysInstAttrs { typ: SYS_TLBI, name: "ALLE2IS", has_operand2: false }, SysInstFields { op1: 4, cn: 8, cm: 3, op2: 1 }: SysInstAttrs { typ: SYS_TLBI, name: "VAE2IS", has_operand2: true }, SysInstFields { op1: 4, cn: 8, cm: 3, op2: 4 }: SysInstAttrs { typ: SYS_TLBI, name: "ALLE1IS", has_operand2: false }, SysInstFields { op1: 4, cn: 8, cm: 3, op2: 5 }: SysInstAttrs { typ: SYS_TLBI, name: "VALE2IS", has_operand2: true }, SysInstFields { op1: 4, cn: 8, cm: 3, op2: 6 }: SysInstAttrs { typ: SYS_TLBI, name: "VMALLS12E1IS", has_operand2: false }, SysInstFields { op1: 4, cn: 8, cm: 4, op2: 1 }: SysInstAttrs { typ: SYS_TLBI, name: "IPAS2E1", has_operand2: true }, SysInstFields { op1: 4, cn: 8, cm: 4, op2: 5 }: SysInstAttrs { typ: SYS_TLBI, name: "IPAS2LE1", has_operand2: true }, SysInstFields { op1: 4, cn: 8, cm: 7, op2: 0 }: SysInstAttrs { typ: SYS_TLBI, name: "ALLE2", has_operand2: false }, SysInstFields { op1: 4, cn: 8, cm: 7, op2: 1 }: SysInstAttrs { typ: SYS_TLBI, name: "VAE2", has_operand2: true }, SysInstFields { op1: 4, cn: 8, cm: 7, op2: 4 }: SysInstAttrs { typ: SYS_TLBI, name: "ALLE1", has_operand2: false }, SysInstFields { op1: 4, cn: 8, cm: 7, op2: 5 }: SysInstAttrs { typ: SYS_TLBI, name: "VALE2", has_operand2: true }, SysInstFields { op1: 4, cn: 8, cm: 7, op2: 6 }: SysInstAttrs { typ: SYS_TLBI, name: "VMALLS12E1", has_operand2: false }, SysInstFields { op1: 6, cn: 8, cm: 3, op2: 0 }: SysInstAttrs { typ: SYS_TLBI, name: "ALLE3IS", has_operand2: false }, SysInstFields { op1: 6, cn: 8, cm: 3, op2: 1 }: SysInstAttrs { typ: SYS_TLBI, name: "VAE3IS", has_operand2: true }, SysInstFields { op1: 6, cn: 8, cm: 3, op2: 5 }: SysInstAttrs { typ: SYS_TLBI, name: "VALE3IS", has_operand2: true }, SysInstFields { op1: 6, cn: 8, cm: 7, op2: 0 }: SysInstAttrs { typ: SYS_TLBI, name: "ALLE3", has_operand2: false }, SysInstFields { op1: 6, cn: 8, cm: 7, op2: 1 }: SysInstAttrs { typ: SYS_TLBI, name: "VAE3", has_operand2: true }, SysInstFields { op1: 6, cn: 8, cm: 7, op2: 5 }: SysInstAttrs { typ: SYS_TLBI, name: "VALE3", has_operand2: true }, SysInstFields { op1: 0, cn: 8, cm: 1, op2: 0 }: SysInstAttrs { typ: SYS_TLBI, name: "VMALLE1OS", has_operand2: false }, SysInstFields { op1: 0, cn: 8, cm: 1, op2: 1 }: SysInstAttrs { typ: SYS_TLBI, name: "VAE1OS", has_operand2: true }, SysInstFields { op1: 0, cn: 8, cm: 1, op2: 2 }: SysInstAttrs { typ: SYS_TLBI, name: "ASIDE1OS", has_operand2: true }, SysInstFields { op1: 0, cn: 8, cm: 1, op2: 3 }: SysInstAttrs { typ: SYS_TLBI, name: "VAAE1OS", has_operand2: true }, SysInstFields { op1: 0, cn: 8, cm: 1, op2: 5 }: SysInstAttrs { typ: SYS_TLBI, name: "VALE1OS", has_operand2: true }, SysInstFields { op1: 0, cn: 8, cm: 1, op2: 7 }: SysInstAttrs { typ: SYS_TLBI, name: "VAALE1OS", has_operand2: true }, SysInstFields { op1: 0, cn: 8, cm: 2, op2: 1 }: SysInstAttrs { typ: SYS_TLBI, name: "RVAE1IS", has_operand2: true }, SysInstFields { op1: 0, cn: 8, cm: 2, op2: 3 }: SysInstAttrs { typ: SYS_TLBI, name: "RVAAE1IS", has_operand2: true }, SysInstFields { op1: 0, cn: 8, cm: 2, op2: 5 }: SysInstAttrs { typ: SYS_TLBI, name: "RVALE1IS", has_operand2: true }, SysInstFields { op1: 0, cn: 8, cm: 2, op2: 7 }: SysInstAttrs { typ: SYS_TLBI, name: "RVAALE1IS", has_operand2: true }, SysInstFields { op1: 0, cn: 8, cm: 5, op2: 1 }: SysInstAttrs { typ: SYS_TLBI, name: "RVAE1OS", has_operand2: true }, SysInstFields { op1: 0, cn: 8, cm: 5, op2: 3 }: SysInstAttrs { typ: SYS_TLBI, name: "RVAAE1OS", has_operand2: true }, SysInstFields { op1: 0, cn: 8, cm: 5, op2: 5 }: SysInstAttrs { typ: SYS_TLBI, name: "RVALE1OS", has_operand2: true }, SysInstFields { op1: 0, cn: 8, cm: 5, op2: 7 }: SysInstAttrs { typ: SYS_TLBI, name: "RVAALE1OS", has_operand2: true }, SysInstFields { op1: 0, cn: 8, cm: 6, op2: 1 }: SysInstAttrs { typ: SYS_TLBI, name: "RVAE1", has_operand2: true }, SysInstFields { op1: 0, cn: 8, cm: 6, op2: 3 }: SysInstAttrs { typ: SYS_TLBI, name: "RVAAE1", has_operand2: true }, SysInstFields { op1: 0, cn: 8, cm: 6, op2: 5 }: SysInstAttrs { typ: SYS_TLBI, name: "RVALE1", has_operand2: true }, SysInstFields { op1: 0, cn: 8, cm: 6, op2: 7 }: SysInstAttrs { typ: SYS_TLBI, name: "RVAALE1", has_operand2: true }, SysInstFields { op1: 4, cn: 8, cm: 0, op2: 2 }: SysInstAttrs { typ: SYS_TLBI, name: "RIPAS2E1IS", has_operand2: true }, SysInstFields { op1: 4, cn: 8, cm: 0, op2: 6 }: SysInstAttrs { typ: SYS_TLBI, name: "RIPAS2LE1IS", has_operand2: true }, SysInstFields { op1: 4, cn: 8, cm: 1, op2: 0 }: SysInstAttrs { typ: SYS_TLBI, name: "ALLE2OS", has_operand2: false }, SysInstFields { op1: 4, cn: 8, cm: 1, op2: 1 }: SysInstAttrs { typ: SYS_TLBI, name: "VAE2OS", has_operand2: true }, SysInstFields { op1: 4, cn: 8, cm: 1, op2: 4 }: SysInstAttrs { typ: SYS_TLBI, name: "ALLE1OS", has_operand2: false }, SysInstFields { op1: 4, cn: 8, cm: 1, op2: 5 }: SysInstAttrs { typ: SYS_TLBI, name: "VALE2OS", has_operand2: true }, SysInstFields { op1: 4, cn: 8, cm: 1, op2: 6 }: SysInstAttrs { typ: SYS_TLBI, name: "VMALLS12E1OS", has_operand2: false }, SysInstFields { op1: 4, cn: 8, cm: 2, op2: 1 }: SysInstAttrs { typ: SYS_TLBI, name: "RVAE2IS", has_operand2: true }, SysInstFields { op1: 4, cn: 8, cm: 2, op2: 5 }: SysInstAttrs { typ: SYS_TLBI, name: "RVALE2IS", has_operand2: true }, SysInstFields { op1: 4, cn: 8, cm: 4, op2: 0 }: SysInstAttrs { typ: SYS_TLBI, name: "IPAS2E1OS", has_operand2: true }, SysInstFields { op1: 4, cn: 8, cm: 4, op2: 2 }: SysInstAttrs { typ: SYS_TLBI, name: "RIPAS2E1", has_operand2: true }, SysInstFields { op1: 4, cn: 8, cm: 4, op2: 3 }: SysInstAttrs { typ: SYS_TLBI, name: "RIPAS2E1OS", has_operand2: true }, SysInstFields { op1: 4, cn: 8, cm: 4, op2: 4 }: SysInstAttrs { typ: SYS_TLBI, name: "IPAS2LE1OS", has_operand2: true }, SysInstFields { op1: 4, cn: 8, cm: 4, op2: 6 }: SysInstAttrs { typ: SYS_TLBI, name: "RIPAS2LE1", has_operand2: true }, SysInstFields { op1: 4, cn: 8, cm: 4, op2: 7 }: SysInstAttrs { typ: SYS_TLBI, name: "RIPAS2LE1OS", has_operand2: true }, SysInstFields { op1: 4, cn: 8, cm: 5, op2: 1 }: SysInstAttrs { typ: SYS_TLBI, name: "RVAE2OS", has_operand2: true }, SysInstFields { op1: 4, cn: 8, cm: 5, op2: 5 }: SysInstAttrs { typ: SYS_TLBI, name: "RVALE2OS", has_operand2: true }, SysInstFields { op1: 4, cn: 8, cm: 6, op2: 1 }: SysInstAttrs { typ: SYS_TLBI, name: "RVAE2", has_operand2: true }, SysInstFields { op1: 4, cn: 8, cm: 6, op2: 5 }: SysInstAttrs { typ: SYS_TLBI, name: "RVALE2", has_operand2: true }, SysInstFields { op1: 6, cn: 8, cm: 1, op2: 0 }: SysInstAttrs { typ: SYS_TLBI, name: "ALLE3OS", has_operand2: false }, SysInstFields { op1: 6, cn: 8, cm: 1, op2: 1 }: SysInstAttrs { typ: SYS_TLBI, name: "VAE3OS", has_operand2: true }, SysInstFields { op1: 6, cn: 8, cm: 1, op2: 5 }: SysInstAttrs { typ: SYS_TLBI, name: "VALE3OS", has_operand2: true }, SysInstFields { op1: 6, cn: 8, cm: 2, op2: 1 }: SysInstAttrs { typ: SYS_TLBI, name: "RVAE3IS", has_operand2: true }, SysInstFields { op1: 6, cn: 8, cm: 2, op2: 5 }: SysInstAttrs { typ: SYS_TLBI, name: "RVALE3IS", has_operand2: true }, SysInstFields { op1: 6, cn: 8, cm: 5, op2: 1 }: SysInstAttrs { typ: SYS_TLBI, name: "RVAE3OS", has_operand2: true }, SysInstFields { op1: 6, cn: 8, cm: 5, op2: 5 }: SysInstAttrs { typ: SYS_TLBI, name: "RVALE3OS", has_operand2: true }, SysInstFields { op1: 6, cn: 8, cm: 6, op2: 1 }: SysInstAttrs { typ: SYS_TLBI, name: "RVAE3", has_operand2: true }, SysInstFields { op1: 6, cn: 8, cm: 6, op2: 5 }: SysInstAttrs { typ: SYS_TLBI, name: "RVALE3", has_operand2: true }, SysInstFields { op1: 0, cn: 7, cm: 6, op2: 1 }: SysInstAttrs { typ: SYS_DC, name: "IVAC", has_operand2: true }, SysInstFields { op1: 0, cn: 7, cm: 6, op2: 2 }: SysInstAttrs { typ: SYS_DC, name: "ISW", has_operand2: true }, SysInstFields { op1: 0, cn: 7, cm: 10, op2: 2 }: SysInstAttrs { typ: SYS_DC, name: "CSW", has_operand2: true }, SysInstFields { op1: 0, cn: 7, cm: 14, op2: 2 }: SysInstAttrs { typ: SYS_DC, name: "CISW", has_operand2: true }, SysInstFields { op1: 3, cn: 7, cm: 4, op2: 1 }: SysInstAttrs { typ: SYS_DC, name: "ZVA", has_operand2: true }, SysInstFields { op1: 3, cn: 7, cm: 10, op2: 1 }: SysInstAttrs { typ: SYS_DC, name: "CVAC", has_operand2: true }, SysInstFields { op1: 3, cn: 7, cm: 11, op2: 1 }: SysInstAttrs { typ: SYS_DC, name: "CVAU", has_operand2: true }, SysInstFields { op1: 3, cn: 7, cm: 14, op2: 1 }: SysInstAttrs { typ: SYS_DC, name: "CIVAC", has_operand2: true }, SysInstFields { op1: 0, cn: 7, cm: 6, op2: 3 }: SysInstAttrs { typ: SYS_DC, name: "IGVAC", has_operand2: true }, SysInstFields { op1: 0, cn: 7, cm: 6, op2: 4 }: SysInstAttrs { typ: SYS_DC, name: "IGSW", has_operand2: true }, SysInstFields { op1: 0, cn: 7, cm: 6, op2: 5 }: SysInstAttrs { typ: SYS_DC, name: "IGDVAC", has_operand2: true }, SysInstFields { op1: 0, cn: 7, cm: 6, op2: 6 }: SysInstAttrs { typ: SYS_DC, name: "IGDSW", has_operand2: true }, SysInstFields { op1: 0, cn: 7, cm: 10, op2: 4 }: SysInstAttrs { typ: SYS_DC, name: "CGSW", has_operand2: true }, SysInstFields { op1: 0, cn: 7, cm: 10, op2: 6 }: SysInstAttrs { typ: SYS_DC, name: "CGDSW", has_operand2: true }, SysInstFields { op1: 0, cn: 7, cm: 14, op2: 4 }: SysInstAttrs { typ: SYS_DC, name: "CIGSW", has_operand2: true }, SysInstFields { op1: 0, cn: 7, cm: 14, op2: 6 }: SysInstAttrs { typ: SYS_DC, name: "CIGDSW", has_operand2: true }, SysInstFields { op1: 3, cn: 7, cm: 4, op2: 3 }: SysInstAttrs { typ: SYS_DC, name: "GVA", has_operand2: true }, SysInstFields { op1: 3, cn: 7, cm: 4, op2: 4 }: SysInstAttrs { typ: SYS_DC, name: "GZVA", has_operand2: true }, SysInstFields { op1: 3, cn: 7, cm: 10, op2: 3 }: SysInstAttrs { typ: SYS_DC, name: "CGVAC", has_operand2: true }, SysInstFields { op1: 3, cn: 7, cm: 10, op2: 5 }: SysInstAttrs { typ: SYS_DC, name: "CGDVAC", has_operand2: true }, SysInstFields { op1: 3, cn: 7, cm: 12, op2: 3 }: SysInstAttrs { typ: SYS_DC, name: "CGVAP", has_operand2: true }, SysInstFields { op1: 3, cn: 7, cm: 12, op2: 5 }: SysInstAttrs { typ: SYS_DC, name: "CGDVAP", has_operand2: true }, SysInstFields { op1: 3, cn: 7, cm: 13, op2: 3 }: SysInstAttrs { typ: SYS_DC, name: "CGVADP", has_operand2: true }, SysInstFields { op1: 3, cn: 7, cm: 13, op2: 5 }: SysInstAttrs { typ: SYS_DC, name: "CGDVADP", has_operand2: true }, SysInstFields { op1: 3, cn: 7, cm: 14, op2: 3 }: SysInstAttrs { typ: SYS_DC, name: "CIGVAC", has_operand2: true }, SysInstFields { op1: 3, cn: 7, cm: 14, op2: 5 }: SysInstAttrs { typ: SYS_DC, name: "CIGDVAC", has_operand2: true }, SysInstFields { op1: 3, cn: 7, cm: 12, op2: 1 }: SysInstAttrs { typ: SYS_DC, name: "CVAP", has_operand2: true }, SysInstFields { op1: 3, cn: 7, cm: 13, op2: 1 }: SysInstAttrs { typ: SYS_DC, name: "CVADP", has_operand2: true } }
