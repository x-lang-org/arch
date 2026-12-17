// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package x86asm implements decoding of x86 machine code.

module x86asm

import bytes
import fmt

// An Inst is a single instruction.
export struct Inst {
    export prefix: Prefixes `json:"Prefix"`,
    export op: Op `json:"Op"`,
    export opcode: uint32 `json:"Opcode"`,
    export args: Args `json:"Args"`,
    export mode: integer `json:"Mode"`,
    export addr_size: integer `json:"AddrSize"`,
    export data_size: integer `json:"DataSize"`,
    export mem_bytes: integer `json:"MemBytes"`,
    export len: integer `json:"Len"`,
    export pc_rel: integer `json:"PCRel"`,
    export pc_rel_off: integer `json:"PCRelOff"`,
    export broadcast: boolean `json:"Broadcast"`,
    export zeroing: boolean `json:"Zeroing"`,
    export sae: boolean `json:"SAE"`,
    export rounding: int8 `json:"Rounding"`,
}

// Prefixes is an array of prefixes associated with a single instruction.
// The prefixes are listed in the same order as found in the instruction:
// each prefix byte corresponds to one slot in the array. The first zero
// in the array marks the end of the prefixes.
export type Prefixes = [Prefix; 14]

// A Prefix represents an Intel instruction prefix.
// The low 8 bits are the actual prefix byte encoding,
// and the top 8 bits contain distinguishing bits and metadata.
export type Prefix = uint16

// Metadata about the role of a prefix in an instruction.
export const PREFIX_IMPLICIT: Prefix = 0x8000
export const PREFIX_IGNORED: Prefix = 0x4000
export const PREFIX_INVALID: Prefix = 0x2000
// Memory segment overrides.
export const PREFIX_ES: Prefix = 0x26
export const PREFIX_CS: Prefix = 0x2E
export const PREFIX_SS: Prefix = 0x36
export const PREFIX_DS: Prefix = 0x3E
export const PREFIX_FS: Prefix = 0x64
export const PREFIX_GS: Prefix = 0x65
// Branch prediction.
export const PREFIX_PN: Prefix = 0x12E
export const PREFIX_PT: Prefix = 0x13E
// Size attributes.
export const PREFIX_DATA_SIZE: Prefix = 0x66
export const PREFIX_DATA16: Prefix = 0x166
export const PREFIX_DATA32: Prefix = 0x266
export const PREFIX_ADDR_SIZE: Prefix = 0x67
export const PREFIX_ADDR16: Prefix = 0x167
export const PREFIX_ADDR32: Prefix = 0x267
// One of a kind.
export const PREFIX_LOCK: Prefix = 0xF0
export const PREFIX_REPN: Prefix = 0xF2
export const PREFIX_XACQUIRE: Prefix = 0x1F2
export const PREFIX_BND: Prefix = 0x2F2
export const PREFIX_REP: Prefix = 0xF3
export const PREFIX_XRELEASE: Prefix = 0x1F3
// The REX prefixes must be in the range [PrefixREX, PrefixREX+0x10).
// the other bits are set or not according to the intended use.
export const PREFIX_REX: Prefix = 0x40
export const PREFIX_REXW: Prefix = 0x08
export const PREFIX_REXR: Prefix = 0x04
export const PREFIX_REXX: Prefix = 0x02
export const PREFIX_REXB: Prefix = 0x01
export const PREFIX_VEX2_BYTES: Prefix = 0xC5
export const PREFIX_VEX3_BYTES: Prefix = 0xC4
export const PREFIX_EVEX: Prefix = 0x62

// IsREX reports whether p is a REX prefix byte.
export function (p: Prefix).is_rex() -> boolean {
    return (p & 0xF0) == PREFIX_REX
}

export function (p: Prefix).is_vex() -> boolean {
    return ((p & 0xFF) == PREFIX_VEX2_BYTES) or ((p & 0xFF) == PREFIX_VEX3_BYTES)
}

export function (p: Prefix).is_evex() -> boolean {
    return (p & 0xFF) == PREFIX_EVEX
}

export function (mutable p: Prefix).string() -> string {
    p &= ~(PREFIX_IMPLICIT | PREFIX_IGNORED | PREFIX_INVALID as Prefix)
    {
        let mutable s = prefix_names[p]
        if s != "" {
            return s
        }
    }
    if p.is_rex() {
        let mutable s_1 = "REX."
        if (p & PREFIX_REXW) != 0 {
            s_1 += "W"
        }
        if (p & PREFIX_REXR) != 0 {
            s_1 += "R"
        }
        if (p & PREFIX_REXX) != 0 {
            s_1 += "X"
        }
        if (p & PREFIX_REXB) != 0 {
            s_1 += "B"
        }
        return s_1
    }
    return fmt::sprintf("Prefix(%#x)", (p as integer))
}

// An Op is an x86 opcode.
export type Op = uint32

export function (op: Op).string() -> string {
    let i = (op as integer)
    if (i < 0) or (i >= op_names.length()) or (op_names[i] == "") {
        if (i < avx_op_names.length()) and (avx_op_names[i] != "") {
            return avx_op_names[i]
        }
        return fmt::sprintf("Op(%d)", i)
    }
    return op_names[i]
}

// An Args holds the instruction arguments.
// If an instruction has fewer than 4 arguments,
// the final elements in the array are nil.
export type Args = [Arg; 6]

// An Arg is a single instruction argument,
// one of these types: Reg, Mem, Imm, Rel.
export interface Arg {
    function string() -> string
    private function is_arg()
}

// A Reg is a single register.
// The zero Reg value has no name but indicates “no register.”
export type Reg = uint8

const _: Reg = 0
// 8-bit
export const AL: Reg = 1
export const CL: Reg = 2
export const DL: Reg = 3
export const BL: Reg = 4
export const AH: Reg = 5
export const CH: Reg = 6
export const DH: Reg = 7
export const BH: Reg = 8
export const SPB: Reg = 9
export const BPB: Reg = 10
export const SIB: Reg = 11
export const DIB: Reg = 12
export const R8_B: Reg = 13
export const R9_B: Reg = 14
export const R10_B: Reg = 15
export const R11_B: Reg = 16
export const R12_B: Reg = 17
export const R13_B: Reg = 18
export const R14_B: Reg = 19
export const R15_B: Reg = 20
// 16-bit
export const AX: Reg = 21
export const CX: Reg = 22
export const DX: Reg = 23
export const BX: Reg = 24
export const SP: Reg = 25
export const BP: Reg = 26
export const SI: Reg = 27
export const DI: Reg = 28
export const R8_W: Reg = 29
export const R9_W: Reg = 30
export const R10_W: Reg = 31
export const R11_W: Reg = 32
export const R12_W: Reg = 33
export const R13_W: Reg = 34
export const R14_W: Reg = 35
export const R15_W: Reg = 36
// 32-bit
export const EAX: Reg = 37
export const ECX: Reg = 38
export const EDX: Reg = 39
export const EBX: Reg = 40
export const ESP: Reg = 41
export const EBP: Reg = 42
export const ESI: Reg = 43
export const EDI: Reg = 44
export const R8_L: Reg = 45
export const R9_L: Reg = 46
export const R10_L: Reg = 47
export const R11_L: Reg = 48
export const R12_L: Reg = 49
export const R13_L: Reg = 50
export const R14_L: Reg = 51
export const R15_L: Reg = 52
// 64-bit
export const RAX: Reg = 53
export const RCX: Reg = 54
export const RDX: Reg = 55
export const RBX: Reg = 56
export const RSP: Reg = 57
export const RBP: Reg = 58
export const RSI: Reg = 59
export const RDI: Reg = 60
export const R8: Reg = 61
export const R9: Reg = 62
export const R10: Reg = 63
export const R11: Reg = 64
export const R12: Reg = 65
export const R13: Reg = 66
export const R14: Reg = 67
export const R15: Reg = 68
// Instruction pointer.
export const IP: Reg = 69
export const EIP: Reg = 70
export const RIP: Reg = 71
// 387 floating point registers.
export const F0: Reg = 72
export const F1: Reg = 73
export const F2: Reg = 74
export const F3: Reg = 75
export const F4: Reg = 76
export const F5: Reg = 77
export const F6: Reg = 78
export const F7: Reg = 79
// MMX registers.
export const M0: Reg = 80
export const M1: Reg = 81
export const M2: Reg = 82
export const M3: Reg = 83
export const M4: Reg = 84
export const M5: Reg = 85
export const M6: Reg = 86
export const M7: Reg = 87
// XMM registers.
export const X0: Reg = 88
export const X1: Reg = 89
export const X2: Reg = 90
export const X3: Reg = 91
export const X4: Reg = 92
export const X5: Reg = 93
export const X6: Reg = 94
export const X7: Reg = 95
export const X8: Reg = 96
export const X9: Reg = 97
export const X10: Reg = 98
export const X11: Reg = 99
export const X12: Reg = 100
export const X13: Reg = 101
export const X14: Reg = 102
export const X15: Reg = 103
export const X16: Reg = 104
export const X17: Reg = 105
export const X18: Reg = 106
export const X19: Reg = 107
export const X20: Reg = 108
export const X21: Reg = 109
export const X22: Reg = 110
export const X23: Reg = 111
export const X24: Reg = 112
export const X25: Reg = 113
export const X26: Reg = 114
export const X27: Reg = 115
export const X28: Reg = 116
export const X29: Reg = 117
export const X30: Reg = 118
export const X31: Reg = 119
// YMM registers.
export const Y0: Reg = 120
export const Y1: Reg = 121
export const Y2: Reg = 122
export const Y3: Reg = 123
export const Y4: Reg = 124
export const Y5: Reg = 125
export const Y6: Reg = 126
export const Y7: Reg = 127
export const Y8: Reg = 128
export const Y9: Reg = 129
export const Y10: Reg = 130
export const Y11: Reg = 131
export const Y12: Reg = 132
export const Y13: Reg = 133
export const Y14: Reg = 134
export const Y15: Reg = 135
export const Y16: Reg = 136
export const Y17: Reg = 137
export const Y18: Reg = 138
export const Y19: Reg = 139
export const Y20: Reg = 140
export const Y21: Reg = 141
export const Y22: Reg = 142
export const Y23: Reg = 143
export const Y24: Reg = 144
export const Y25: Reg = 145
export const Y26: Reg = 146
export const Y27: Reg = 147
export const Y28: Reg = 148
export const Y29: Reg = 149
export const Y30: Reg = 150
export const Y31: Reg = 151
// ZMM registers.
export const Z0: Reg = 152
export const Z1: Reg = 153
export const Z2: Reg = 154
export const Z3: Reg = 155
export const Z4: Reg = 156
export const Z5: Reg = 157
export const Z6: Reg = 158
export const Z7: Reg = 159
export const Z8: Reg = 160
export const Z9: Reg = 161
export const Z10: Reg = 162
export const Z11: Reg = 163
export const Z12: Reg = 164
export const Z13: Reg = 165
export const Z14: Reg = 166
export const Z15: Reg = 167
export const Z16: Reg = 168
export const Z17: Reg = 169
export const Z18: Reg = 170
export const Z19: Reg = 171
export const Z20: Reg = 172
export const Z21: Reg = 173
export const Z22: Reg = 174
export const Z23: Reg = 175
export const Z24: Reg = 176
export const Z25: Reg = 177
export const Z26: Reg = 178
export const Z27: Reg = 179
export const Z28: Reg = 180
export const Z29: Reg = 181
export const Z30: Reg = 182
export const Z31: Reg = 183
// Mask registers.
export const K0: Reg = 184
export const K1: Reg = 185
export const K2: Reg = 186
export const K3: Reg = 187
export const K4: Reg = 188
export const K5: Reg = 189
export const K6: Reg = 190
export const K7: Reg = 191
// Segment registers.
export const ES: Reg = 192
export const CS: Reg = 193
export const SS: Reg = 194
export const DS: Reg = 195
export const FS: Reg = 196
export const GS: Reg = 197
// System registers.
export const GDTR: Reg = 198
export const IDTR: Reg = 199
export const LDTR: Reg = 200
export const MSW: Reg = 201
export const TASK: Reg = 202
// Control registers.
export const CR0: Reg = 203
export const CR1: Reg = 204
export const CR2: Reg = 205
export const CR3: Reg = 206
export const CR4: Reg = 207
export const CR5: Reg = 208
export const CR6: Reg = 209
export const CR7: Reg = 210
export const CR8: Reg = 211
export const CR9: Reg = 212
export const CR10: Reg = 213
export const CR11: Reg = 214
export const CR12: Reg = 215
export const CR13: Reg = 216
export const CR14: Reg = 217
export const CR15: Reg = 218
// Debug registers.
export const DR0: Reg = 219
export const DR1: Reg = 220
export const DR2: Reg = 221
export const DR3: Reg = 222
export const DR4: Reg = 223
export const DR5: Reg = 224
export const DR6: Reg = 225
export const DR7: Reg = 226
export const DR8: Reg = 227
export const DR9: Reg = 228
export const DR10: Reg = 229
export const DR11: Reg = 230
export const DR12: Reg = 231
export const DR13: Reg = 232
export const DR14: Reg = 233
export const DR15: Reg = 234
// Task registers.
export const TR0: Reg = 235
export const TR1: Reg = 236
export const TR2: Reg = 237
export const TR3: Reg = 238
export const TR4: Reg = 239
export const TR5: Reg = 240
export const TR6: Reg = 241
export const TR7: Reg = 242

const REG_MAX = TR7

function (self_recv: Reg).is_arg() {
}

export function (r: Reg).string() -> string {
    let i = (r as integer)
    if (i < 0) or (i >= reg_names.length()) or (reg_names[i] == "") {
        return fmt::sprintf("Reg(%d)", i)
    }
    return reg_names[i]
}

// A Mem is a memory reference.
// The general form is Segment:[Base+Scale*Index+Disp].
export struct Mem {
    export segment: Reg `json:"Segment"`,
    export base: Reg `json:"Base"`,
    export scale: uint8 `json:"Scale"`,
    export index: Reg `json:"Index"`,
    export disp: int64 `json:"Disp"`,
}

function (self_recv: Mem).is_arg() {
}

// String returns a debugging representation of m, not a specific assembly syntax.
export function (m: Mem).string() -> string {
    let mutable base: string = ""
    let mutable plus: string = ""
    let mutable scale: string = ""
    let mutable index_1: string = ""
    let mutable disp: string = ""
    if m.base != 0 {
        base = m.base.string()
    }
    if m.scale != 0 {
        if m.base != 0 {
            plus = "+"
        }
        if m.scale > 1 {
            scale = fmt::sprintf("%d*", m.scale)
        }
        index_1 = m.index.string()
    }
    if (m.disp != 0) or ((m.base == 0) and (m.scale == 0)) {
        disp = fmt::sprintf("%+#x", m.disp)
    }
    return "[" + base + plus + scale + index_1 + disp + "]"
}

// A Rel is an offset relative to the current instruction pointer.
export type Rel = int32

function (self_recv: Rel).is_arg() {
}

export function (r: Rel).string() -> string {
    return fmt::sprintf(".%+d", r)
}

// An Imm is an integer constant.
export type Imm = int64

function (self_recv: Imm).is_arg() {
}

export function (i: Imm).string() -> string {
    return fmt::sprintf("%#x", (i as int64))
}

// String returns a debugging representation of i; use [GoSyntax], [GNUSyntax], or [IntelSyntax] for assembly syntax.
export function (i: Inst).string() -> string {
    let buf: bytes::Buffer = bytes::Buffer {}
    for p in i.prefix {
        if p == 0 {
            break
        }
        if (p & PREFIX_IMPLICIT) != 0 {
            continue
        }
        fmt::fprintf(&buf, "%v ", p)
    }
    fmt::fprintf(&buf, "%v", i.op)
    let mutable sep = " "
    for v in i.args {
        if v == nil {
            break
        }
        fmt::fprintf(&buf, "%s%v", sep, v)
        sep = ", "
    }
    return buf.string()
}

function is_reg(a: Arg) -> boolean {
    let (_, ok) = try_as<Reg>(a)
    return ok
}

function is_seg_reg(a: Arg) -> boolean {
    let (r, ok) = try_as<Reg>(a)
    return ok and (ES <= r) and (r <= GS)
}

function is_mem(a: Arg) -> boolean {
    let (_, ok) = try_as<Mem>(a)
    return ok
}

function is_imm(a: Arg) -> boolean {
    let (_, ok) = try_as<Imm>(a)
    return ok
}

function reg_bytes(a: Arg) -> integer {
    let (r, ok) = try_as<Reg>(a)
    if not ok {
        return 0
    }
    if (AL <= r) and (r <= R15_B) {
        return 1
    }
    if (AX <= r) and (r <= R15_W) {
        return 2
    }
    if (EAX <= r) and (r <= R15_L) {
        return 4
    }
    if (RAX <= r) and (r <= R15) {
        return 8
    }
    return 0
}

function is_segment(p: Prefix) -> boolean {
    when p is {
        PREFIX_CS | PREFIX_DS | PREFIX_ES | PREFIX_FS | PREFIX_GS | PREFIX_SS => {
            return true
        }
    }
    return false
}

let prefix_names = ({Prefix: string}) { PREFIX_CS: "CS", PREFIX_DS: "DS", PREFIX_ES: "ES", PREFIX_FS: "FS", PREFIX_GS: "GS", PREFIX_SS: "SS", PREFIX_LOCK: "LOCK", PREFIX_REP: "REP", PREFIX_REPN: "REPN", PREFIX_ADDR_SIZE: "ADDRSIZE", PREFIX_DATA_SIZE: "DATASIZE", PREFIX_ADDR16: "ADDR16", PREFIX_DATA16: "DATA16", PREFIX_ADDR32: "ADDR32", PREFIX_DATA32: "DATA32", PREFIX_BND: "BND", PREFIX_XACQUIRE: "XACQUIRE", PREFIX_XRELEASE: "XRELEASE", PREFIX_REX: "REX", PREFIX_PT: "PT", PREFIX_PN: "PN" }

let reg_names = ([string]) { AL: "AL", CL: "CL", BL: "BL", DL: "DL", AH: "AH", CH: "CH", BH: "BH", DH: "DH", SPB: "SPB", BPB: "BPB", SIB: "SIB", DIB: "DIB", R8_B: "R8B", R9_B: "R9B", R10_B: "R10B", R11_B: "R11B", R12_B: "R12B", R13_B: "R13B", R14_B: "R14B", R15_B: "R15B", AX: "AX", CX: "CX", BX: "BX", DX: "DX", SP: "SP", BP: "BP", SI: "SI", DI: "DI", R8_W: "R8W", R9_W: "R9W", R10_W: "R10W", R11_W: "R11W", R12_W: "R12W", R13_W: "R13W", R14_W: "R14W", R15_W: "R15W", EAX: "EAX", ECX: "ECX", EDX: "EDX", EBX: "EBX", ESP: "ESP", EBP: "EBP", ESI: "ESI", EDI: "EDI", R8_L: "R8L", R9_L: "R9L", R10_L: "R10L", R11_L: "R11L", R12_L: "R12L", R13_L: "R13L", R14_L: "R14L", R15_L: "R15L", RAX: "RAX", RCX: "RCX", RDX: "RDX", RBX: "RBX", RSP: "RSP", RBP: "RBP", RSI: "RSI", RDI: "RDI", R8: "R8", R9: "R9", R10: "R10", R11: "R11", R12: "R12", R13: "R13", R14: "R14", R15: "R15", IP: "IP", EIP: "EIP", RIP: "RIP", F0: "F0", F1: "F1", F2: "F2", F3: "F3", F4: "F4", F5: "F5", F6: "F6", F7: "F7", M0: "M0", M1: "M1", M2: "M2", M3: "M3", M4: "M4", M5: "M5", M6: "M6", M7: "M7", X0: "X0", X1: "X1", X2: "X2", X3: "X3", X4: "X4", X5: "X5", X6: "X6", X7: "X7", X8: "X8", X9: "X9", X10: "X10", X11: "X11", X12: "X12", X13: "X13", X14: "X14", X15: "X15", X16: "X16", X17: "X17", X18: "X18", X19: "X19", X20: "X20", X21: "X21", X22: "X22", X23: "X23", X24: "X24", X25: "X25", X26: "X26", X27: "X27", X28: "X28", X29: "X29", X30: "X30", X31: "X31", Y0: "Y0", Y1: "Y1", Y2: "Y2", Y3: "Y3", Y4: "Y4", Y5: "Y5", Y6: "Y6", Y7: "Y7", Y8: "Y8", Y9: "Y9", Y10: "Y10", Y11: "Y11", Y12: "Y12", Y13: "Y13", Y14: "Y14", Y15: "Y15", Y16: "Y16", Y17: "Y17", Y18: "Y18", Y19: "Y19", Y20: "Y20", Y21: "Y21", Y22: "Y22", Y23: "Y23", Y24: "Y24", Y25: "Y25", Y26: "Y26", Y27: "Y27", Y28: "Y28", Y29: "Y29", Y30: "Y30", Y31: "Y31", Z0: "Z0", Z1: "Z1", Z2: "Z2", Z3: "Z3", Z4: "Z4", Z5: "Z5", Z6: "Z6", Z7: "Z7", Z8: "Z8", Z9: "Z9", Z10: "Z10", Z11: "Z11", Z12: "Z12", Z13: "Z13", Z14: "Z14", Z15: "Z15", Z16: "Z16", Z17: "Z17", Z18: "Z18", Z19: "Z19", Z20: "Z20", Z21: "Z21", Z22: "Z22", Z23: "Z23", Z24: "Z24", Z25: "Z25", Z26: "Z26", Z27: "Z27", Z28: "Z28", Z29: "Z29", Z30: "Z30", Z31: "Z31", K0: "K0", K1: "K1", K2: "K2", K3: "K3", K4: "K4", K5: "K5", K6: "K6", K7: "K7", CS: "CS", SS: "SS", DS: "DS", ES: "ES", FS: "FS", GS: "GS", GDTR: "GDTR", IDTR: "IDTR", LDTR: "LDTR", MSW: "MSW", TASK: "TASK", CR0: "CR0", CR1: "CR1", CR2: "CR2", CR3: "CR3", CR4: "CR4", CR5: "CR5", CR6: "CR6", CR7: "CR7", CR8: "CR8", CR9: "CR9", CR10: "CR10", CR11: "CR11", CR12: "CR12", CR13: "CR13", CR14: "CR14", CR15: "CR15", DR0: "DR0", DR1: "DR1", DR2: "DR2", DR3: "DR3", DR4: "DR4", DR5: "DR5", DR6: "DR6", DR7: "DR7", DR8: "DR8", DR9: "DR9", DR10: "DR10", DR11: "DR11", DR12: "DR12", DR13: "DR13", DR14: "DR14", DR15: "DR15", TR0: "TR0", TR1: "TR1", TR2: "TR2", TR3: "TR3", TR4: "TR4", TR5: "TR5", TR6: "TR6", TR7: "TR7" }
