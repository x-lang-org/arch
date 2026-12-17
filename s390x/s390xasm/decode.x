// Copyright 2024 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module s390xasm

import encoding.binary
import fmt

// instFormat is a decoding rule for one specific instruction form.
// An instruction ins matches the rule if ins&Mask == Value.
// DontCare bits are mainly used for finding the same instruction
// name differing with the number of argument fields.
// The Args are stored in the same order as the instruction manual.
struct InstFormat {
    export op: Op `json:"Op"`,
    export mask: uint64 `json:"Mask"`,
    export value: uint64 `json:"Value"`,
    export dont_care: uint64 `json:"DontCare"`,
    export args: [&ArgField; 8] `json:"Args"`,
}

// argField indicate how to decode an argument to an instruction.
// First parse the value from the BitFields, shift it left by Shift
// bits to get the actual numerical value.
struct ArgField {
    export type: ArgType `json:"Type"`,
    flags: uint16,
    export BitField,
}

// Parse parses the Arg out from the given binary instruction i.
export function (a: ArgField).parse(i: uint64) -> Arg {
    when a.type is {
        _ => {
            return nil
        }
        TYPE_UNKNOWN => {
            return nil
        }
        TYPE_REG => {
            return R0 + (a.BitField.parse(i) as Reg)
        }
        TYPE_FP_REG => {
            return F0 + (a.BitField.parse(i) as Reg)
        }
        TYPE_C_REG => {
            return C0 + (a.BitField.parse(i) as Reg)
        }
        TYPE_AC_REG => {
            return A0 + (a.BitField.parse(i) as Reg)
        }
        TYPE_BASE_REG => {
            return B0 + (a.BitField.parse(i) as Base)
        }
        TYPE_INDEX_REG => {
            return X0 + (a.BitField.parse(i) as Index)
        }
        TYPE_DISP_UNSIGNED => {
            return (a.BitField.parse(i) as Disp12)
        }
        TYPE_DISP_SIGNED20 => {
            return (a.BitField.parse_signed(i) as Disp20)
        }
        TYPE_VEC_REG => {
            let m = i >> 24
            if (((m >> 3) & 0x1) == 1) and (a.BitField.offs == 8) {
                return V0 + (a.BitField.parse(i) as VReg) + (16 as VReg)
            } else if (((m >> 2) & 0x1) == 1) and (a.BitField.offs == 12) {
                return V0 + (a.BitField.parse(i) as VReg) + (16 as VReg)
            } else if (((m >> 1) & 0x1) == 1) and (a.BitField.offs == 16) {
                return V0 + (a.BitField.parse(i) as VReg) + (16 as VReg)
            } else if (((m) & 0x1) == 1) and (a.BitField.offs == 32) {
                return V0 + (a.BitField.parse(i) as VReg) + (16 as VReg)
            } else {
                return V0 + (a.BitField.parse(i) as VReg)
            }
        }
        TYPE_IMM_SIGNED8 => {
            return (a.BitField.parse_signed(i) as Sign8)
        }
        TYPE_IMM_SIGNED16 => {
            return (a.BitField.parse_signed(i) as Sign16)
        }
        TYPE_IMM_SIGNED32 => {
            return (a.BitField.parse_signed(i) as Sign32)
        }
        TYPE_IMM_UNSIGNED => {
            return (a.BitField.parse(i) as Imm)
        }
        TYPE_REG_IM_SIGNED12 => {
            return (a.BitField.parse_signed(i) as RegIm12)
        }
        TYPE_REG_IM_SIGNED16 => {
            return (a.BitField.parse_signed(i) as RegIm16)
        }
        TYPE_REG_IM_SIGNED24 => {
            return (a.BitField.parse_signed(i) as RegIm24)
        }
        TYPE_REG_IM_SIGNED32 => {
            return (a.BitField.parse_signed(i) as RegIm32)
        }
        TYPE_MASK => {
            return (a.BitField.parse(i) as Mask)
        }
        TYPE_LEN => {
            return (a.BitField.parse(i) as Len)
        }
    }
}

export type ArgType = int8

export const TYPE_UNKNOWN: ArgType = 0
export const TYPE_REG: ArgType = 1
export const TYPE_FP_REG: ArgType = 2
export const TYPE_AC_REG: ArgType = 3
export const TYPE_C_REG: ArgType = 4
export const TYPE_VEC_REG: ArgType = 5
export const TYPE_IMM_UNSIGNED: ArgType = 6
export const TYPE_IMM_SIGNED8: ArgType = 7
export const TYPE_IMM_SIGNED16: ArgType = 8
export const TYPE_IMM_SIGNED32: ArgType = 9
export const TYPE_BASE_REG: ArgType = 10
export const TYPE_INDEX_REG: ArgType = 11
export const TYPE_DISP_UNSIGNED: ArgType = 12
export const TYPE_DISP_SIGNED20: ArgType = 13
export const TYPE_REG_IM_SIGNED12: ArgType = 14
export const TYPE_REG_IM_SIGNED16: ArgType = 15
export const TYPE_REG_IM_SIGNED24: ArgType = 16
export const TYPE_REG_IM_SIGNED32: ArgType = 17
export const TYPE_MASK: ArgType = 18
export const TYPE_LEN: ArgType = 19
export const TYPE_LAST: ArgType = 20

export function (t: ArgType).string() -> string {
    when t is {
        _ => {
            return fmt::sprintf("ArgType(%d)", (t as integer))
        }
        TYPE_UNKNOWN => {
            return "Unknown"
        }
        TYPE_REG => {
            return "Reg"
        }
        TYPE_FP_REG => {
            return "FPReg"
        }
        TYPE_AC_REG => {
            return "ACReg"
        }
        TYPE_C_REG => {
            return "CReg"
        }
        TYPE_DISP_UNSIGNED => {
            return "DispUnsigned"
        }
        TYPE_DISP_SIGNED20 => {
            return "DispSigned20"
        }
        TYPE_BASE_REG => {
            return "BaseReg"
        }
        TYPE_INDEX_REG => {
            return "IndexReg"
        }
        TYPE_VEC_REG => {
            return "VecReg"
        }
        TYPE_IMM_SIGNED8 => {
            return "ImmSigned8"
        }
        TYPE_IMM_SIGNED16 => {
            return "ImmSigned16"
        }
        TYPE_IMM_SIGNED32 => {
            return "ImmSigned32"
        }
        TYPE_IMM_UNSIGNED => {
            return "ImmUnsigned"
        }
        TYPE_REG_IM_SIGNED12 => {
            return "RegImSigned12"
        }
        TYPE_REG_IM_SIGNED16 => {
            return "RegImSigned16"
        }
        TYPE_REG_IM_SIGNED24 => {
            return "RegImSigned24"
        }
        TYPE_REG_IM_SIGNED32 => {
            return "RegImSigned32"
        }
        TYPE_MASK => {
            return "Mask"
        }
        TYPE_LEN => {
            return "Len"
        }
    }
}

export function (t: ArgType).go_string() -> string {
    let s = t.string()
    if (t > 0) and (t < TYPE_LAST) {
        return "Type" + s
    }
    return s
}

// Errors
let err_short = fmt::errorf("truncated instruction")
let err_unknown = fmt::errorf("unknown instruction")

let mutable decoder_cover: [boolean]

// Decode decodes the leading bytes in src as a single instruction using
// byte order ord.
export function decode(src: [byte]) -> (Inst, Error) {
    let mutable inst: Inst = Inst {}
    _ = inst
    if src.length() < 2 {
        return (inst, err_short)
    }
    if decoder_cover == nil {
        decoder_cover = ([boolean])::with_length(inst_formats.length())
    }
    let mutable bit_check = binary::big_endian.uint16(src[..<2])
    bit_check = bit_check >> 14
    let mutable l = (0 as integer)
    if (bit_check & 0x03) == 0 {
        l = 2
    } else if (bit_check & 0x03) == 3 {
        l = 6
    } else if ((bit_check & 0x01) == 1) or ((bit_check & 0x02) == 2) {
        l = 4
    }
    inst.len = l
    let mutable ui_extn = (0 as uint64)
    when l is {
        2 => {
            ui_extn = (binary::big_endian.uint16(src[..<inst.len]) as uint64)
            inst.enc = ui_extn
            ui_extn = ui_extn << 48
        }
        4 => {
            ui_extn = (binary::big_endian.uint32(src[..<inst.len]) as uint64)
            inst.enc = ui_extn
            ui_extn = ui_extn << 32
        }
        6 => {
            let u1 = binary::big_endian.uint32(src[..<(inst.len - 2)])
            let u2 = binary::big_endian.uint16(src[(inst.len - 2)..<inst.len])
            ui_extn = ((u1 as uint64) << 16) | (u2 as uint64)
            ui_extn = ui_extn << 16
            inst.enc = ui_extn
        }
        _ => {
            return (inst, err_short)
        }
    }
    for iform in inst_formats {
        if (ui_extn & iform.mask) != iform.value {
            continue
        }
        if (iform.dont_care & ~(ui_extn)) != iform.dont_care {
            continue
        }
        for (j, argfield) in iform.args {
            if argfield == nil {
                break
            }
            inst.args[j] = argfield.parse(ui_extn)
        }
        inst.op = iform.op
        break
    }
    if (inst.op == 0) and (inst.enc != 0) {
        return (inst, err_unknown)
    }
    return (inst, nil)
}
