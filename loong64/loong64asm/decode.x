// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module loong64asm

import encoding.binary
import fmt

type InstArgs = [InstArg; 5]

// An instFormat describes the format of an instruction encoding.
struct InstFormat {
    mask: uint32,
    value: uint32,
    op: Op,
    args: InstArgs,
}

let err_short = fmt::errorf("truncated instruction")
let err_unknown = fmt::errorf("unknown instruction")

let mutable decoder_cover: [boolean]

function init() {
    decoder_cover = ([boolean])::with_length(inst_formats.length())
}

// Decode decodes the 4 bytes in src as a single instruction.
export function decode(src: [byte]) -> (Inst, Error) {
    let mutable inst: Inst = Inst {}
    _ = inst
    if src.length() < 4 {
        return (Inst {}, err_short)
    }
    let x = binary::little_endian.uint32(src)
    label 'search:
    for i in 0..<inst_formats.length() {
        let f = &inst_formats[i]
        if (x & f.mask) != f.value {
            continue
        }
        let mutable args: Args = ([Arg; 5])::zero()
        for (j, aop) in f.args {
            if aop == 0 {
                break
            }
            let arg = decode_arg(aop, x, i)
            if arg == nil {
                continue 'search
            }
            args[j] = arg
        }
        decoder_cover[i] = true
        inst = Inst { op: f.op, args: args, enc: x }
        return (inst, nil)
    }
    return (Inst {}, err_unknown)
}

// decodeArg decodes the arg described by aop from the instruction bits x.
// It returns nil if x cannot be decoded according to aop.
function decode_arg(aop: InstArg, x: uint32, index_1: integer) -> Arg {
    when aop is {
        ARG_FD => {
            return F0 + ((x & ((1 << 5) - 1)) as Reg)
        }
        ARG_FJ => {
            return F0 + (((x >> 5) & ((1 << 5) - 1)) as Reg)
        }
        ARG_FK => {
            return F0 + (((x >> 10) & ((1 << 5) - 1)) as Reg)
        }
        ARG_FA => {
            return F0 + (((x >> 15) & ((1 << 5) - 1)) as Reg)
        }
        ARG_RD => {
            return R0 + ((x & ((1 << 5) - 1)) as Reg)
        }
        ARG_RJ => {
            return R0 + (((x >> 5) & ((1 << 5) - 1)) as Reg)
        }
        ARG_RK => {
            return R0 + (((x >> 10) & ((1 << 5) - 1)) as Reg)
        }
        ARG_VD => {
            return V0 + ((x & ((1 << 5) - 1)) as Reg)
        }
        ARG_VJ => {
            return V0 + (((x >> 5) & ((1 << 5) - 1)) as Reg)
        }
        ARG_VK => {
            return V0 + (((x >> 10) & ((1 << 5) - 1)) as Reg)
        }
        ARG_VA => {
            return V0 + (((x >> 15) & ((1 << 5) - 1)) as Reg)
        }
        ARG_XD => {
            return X0 + ((x & ((1 << 5) - 1)) as Reg)
        }
        ARG_XJ => {
            return X0 + (((x >> 5) & ((1 << 5) - 1)) as Reg)
        }
        ARG_XK => {
            return X0 + (((x >> 10) & ((1 << 5) - 1)) as Reg)
        }
        ARG_XA => {
            return X0 + (((x >> 15) & ((1 << 5) - 1)) as Reg)
        }
        ARG_FCSR_4_0 => {
            return FCSR0 + ((x & ((1 << 5) - 1)) as Fcsr)
        }
        ARG_FCSR_9_5 => {
            return FCSR0 + (((x >> 5) & ((1 << 5) - 1)) as Fcsr)
        }
        ARG_CD => {
            return FCC0 + ((x & ((1 << 3) - 1)) as Fcc)
        }
        ARG_CJ => {
            return FCC0 + (((x >> 5) & ((1 << 3) - 1)) as Fcc)
        }
        ARG_CA => {
            return FCC0 + (((x >> 15) & ((1 << 3) - 1)) as Fcc)
        }
        ARG_OP_4_0 => {
            let mutable tmp = x & ((1 << 5) - 1)
            return Uimm { imm: tmp, decimal: false }
        }
        ARG_CSR_23_10 => {
            let mutable tmp_1 = (x >> 10) & ((1 << 14) - 1)
            return Uimm { imm: tmp_1, decimal: false }
        }
        ARG_SA2_16_15 => {
            let f = &inst_formats[index_1]
            let mutable tmp_2 = (((x >> 15) & ((1 << 2) - 1)) as SaSimm)
            if (f.op == ALSL_D) or (f.op == ALSL_W) or (f.op == ALSL_WU) {
                return tmp_2 + 1
            } else {
                return tmp_2 + 0
            }
        }
        ARG_SA3_17_15 => {
            return (((x >> 15) & ((1 << 3) - 1)) as SaSimm)
        }
        ARG_CODE_4_0 => {
            return ((x & ((1 << 5) - 1)) as CodeSimm)
        }
        ARG_CODE_14_0 => {
            return ((x & ((1 << 15) - 1)) as CodeSimm)
        }
        ARG_UI1_10_10 => {
            let mutable tmp_3 = (x >> 10) & ((1 << 1) - 1)
            return Uimm { imm: tmp_3, decimal: false }
        }
        ARG_UI2_11_10 => {
            let mutable tmp_4 = (x >> 10) & ((1 << 2) - 1)
            return Uimm { imm: tmp_4, decimal: false }
        }
        ARG_UI3_12_10 => {
            let mutable tmp_5 = (x >> 10) & ((1 << 3) - 1)
            return Uimm { imm: tmp_5, decimal: false }
        }
        ARG_UI4_13_10 => {
            let mutable tmp_6 = (x >> 10) & ((1 << 4) - 1)
            return Uimm { imm: tmp_6, decimal: false }
        }
        ARG_UI5_14_10 => {
            let mutable tmp_7 = (x >> 10) & ((1 << 5) - 1)
            return Uimm { imm: tmp_7, decimal: false }
        }
        ARG_UI6_15_10 => {
            let mutable tmp_8 = (x >> 10) & ((1 << 6) - 1)
            return Uimm { imm: tmp_8, decimal: false }
        }
        ARG_UI7_16_10 => {
            let mutable tmp_9 = (x >> 10) & ((1 << 7) - 1)
            return Uimm { imm: tmp_9, decimal: false }
        }
        ARG_UI8_17_10 => {
            let mutable tmp_10 = (x >> 10) & ((1 << 8) - 1)
            return Uimm { imm: tmp_10, decimal: false }
        }
        ARG_UI12_21_10 => {
            let mutable tmp_11 = ((x >> 10) & ((1 << 12) - 1) & 0xfff)
            return Uimm { imm: tmp_11, decimal: false }
        }
        ARG_LSBW => {
            let mutable tmp_12 = (x >> 10) & ((1 << 5) - 1)
            return Uimm { imm: tmp_12, decimal: false }
        }
        ARG_MSBW => {
            let mutable tmp_13 = (x >> 16) & ((1 << 5) - 1)
            return Uimm { imm: tmp_13, decimal: false }
        }
        ARG_LSBD => {
            let mutable tmp_14 = (x >> 10) & ((1 << 6) - 1)
            return Uimm { imm: tmp_14, decimal: false }
        }
        ARG_MSBD => {
            let mutable tmp_15 = (x >> 16) & ((1 << 6) - 1)
            return Uimm { imm: tmp_15, decimal: false }
        }
        ARG_HINT_4_0 => {
            let mutable tmp_16 = x & ((1 << 5) - 1)
            return Uimm { imm: tmp_16, decimal: false }
        }
        ARG_HINT_14_0 => {
            let mutable tmp_17 = x & ((1 << 15) - 1)
            return Uimm { imm: tmp_17, decimal: false }
        }
        ARG_LEVEL_14_0 => {
            let mutable tmp_18 = x & ((1 << 15) - 1)
            return Uimm { imm: tmp_18, decimal: false }
        }
        ARG_LEVEL_17_10 => {
            let mutable tmp_19 = (x >> 10) & ((1 << 8) - 1)
            return Uimm { imm: tmp_19, decimal: false }
        }
        ARG_SEQ_17_10 => {
            let mutable tmp_20 = (x >> 10) & ((1 << 8) - 1)
            return Uimm { imm: tmp_20, decimal: false }
        }
        ARG_SI5_14_10 => {
            let mutable tmp_21: int16 = 0
            if (x & 0x4000) == 0x4000 {
                tmp_21 = ((((x >> 10) & ((1 << 5) - 1)) | 0xffe0) as int16)
            } else {
                tmp_21 = ((((x >> 10) & ((1 << 5) - 1)) | 0x0000) as int16)
            }
            return Simm16 { imm: tmp_21, width: 5 }
        }
        ARG_SI8_17_10 => {
            let mutable tmp_22: int16 = 0
            if (x & 0x20000) == 0x20000 {
                tmp_22 = ((((x >> 10) & ((1 << 8) - 1)) | 0xff80) as int16)
            } else {
                tmp_22 = ((((x >> 10) & ((1 << 8) - 1)) | 0x0000) as int16)
            }
            return Simm16 { imm: tmp_22, width: 8 }
        }
        ARG_SI9_18_10 => {
            let mutable tmp_23: int16 = 0
            if (x & 0x40000) == 0x40000 {
                tmp_23 = ((((x >> 10) & ((1 << 9) - 1)) | 0xff00) as int16)
            } else {
                tmp_23 = ((((x >> 10) & ((1 << 9) - 1)) | 0x0000) as int16)
            }
            return Simm16 { imm: tmp_23, width: 9 }
        }
        ARG_SI10_19_10 => {
            let mutable tmp_24: int16 = 0
            if (x & 0x80000) == 0x80000 {
                tmp_24 = ((((x >> 10) & ((1 << 10) - 1)) | 0xfe00) as int16)
            } else {
                tmp_24 = ((((x >> 10) & ((1 << 10) - 1)) | 0x0000) as int16)
            }
            return Simm16 { imm: tmp_24, width: 10 }
        }
        ARG_SI11_20_10 => {
            let mutable tmp_25: int16 = 0
            if (x & 0x100000) == 0x100000 {
                tmp_25 = ((((x >> 10) & ((1 << 11) - 1)) | 0xfc00) as int16)
            } else {
                tmp_25 = ((((x >> 10) & ((1 << 11) - 1)) | 0x0000) as int16)
            }
            return Simm16 { imm: tmp_25, width: 11 }
        }
        ARG_SI12_21_10 => {
            let mutable tmp_26: int16 = 0
            if (x & 0x200000) == 0x200000 {
                tmp_26 = ((((x >> 10) & ((1 << 12) - 1)) | 0xf000) as int16)
            } else {
                tmp_26 = ((((x >> 10) & ((1 << 12) - 1)) | 0x0000) as int16)
            }
            return Simm16 { imm: tmp_26, width: 12 }
        }
        ARG_SI14_23_10 => {
            let mutable tmp_27: int32 = 0
            if (x & 0x800000) == 0x800000 {
                tmp_27 = (((((x >> 10) & ((1 << 14) - 1)) << 2) | 0xffff0000) as int32)
            } else {
                tmp_27 = (((((x >> 10) & ((1 << 14) - 1)) << 2) | 0x00000000) as int32)
            }
            return Simm32 { imm: tmp_27, width: 14 }
        }
        ARG_SI16_25_10 => {
            let mutable tmp_28: int32 = 0
            if (x & 0x2000000) == 0x2000000 {
                tmp_28 = ((((x >> 10) & ((1 << 16) - 1)) | 0xffff0000) as int32)
            } else {
                tmp_28 = ((((x >> 10) & ((1 << 16) - 1)) | 0x00000000) as int32)
            }
            return Simm32 { imm: tmp_28, width: 16 }
        }
        ARG_SI20_24_5 => {
            let mutable tmp_29: int32 = 0
            if (x & 0x1000000) == 0x1000000 {
                tmp_29 = ((((x >> 5) & ((1 << 20) - 1)) | 0xfff00000) as int32)
            } else {
                tmp_29 = ((((x >> 5) & ((1 << 20) - 1)) | 0x00000000) as int32)
            }
            return Simm32 { imm: tmp_29, width: 20 }
        }
        ARG_OFFSET_20_0 => {
            let mutable tmp_30: int32 = 0
            if (x & 0x10) == 0x10 {
                tmp_30 = ((((((x << 16) | ((x >> 10) & ((1 << 16) - 1))) & ((1 << 21) - 1)) << 2) | 0xff800000) as int32)
            } else {
                tmp_30 = (((((x << 16) | ((x >> 10) & ((1 << 16) - 1))) & ((1 << 21) - 1)) << 2) as int32)
            }
            return OffsetSimm { imm: tmp_30, width: 21 }
        }
        ARG_OFFSET_15_0 => {
            let mutable tmp_31: int32 = 0
            if (x & 0x2000000) == 0x2000000 {
                tmp_31 = (((((x >> 10) & ((1 << 16) - 1)) << 2) | 0xfffc0000) as int32)
            } else {
                tmp_31 = (((((x >> 10) & ((1 << 16) - 1)) << 2) | 0x00000000) as int32)
            }
            return OffsetSimm { imm: tmp_31, width: 16 }
        }
        ARG_OFFSET_25_0 => {
            let mutable tmp_32: int32 = 0
            if (x & 0x200) == 0x200 {
                tmp_32 = ((((((x << 16) | ((x >> 10) & ((1 << 16) - 1))) & ((1 << 26) - 1)) << 2) | 0xf0000000) as int32)
            } else {
                tmp_32 = ((((((x << 16) | ((x >> 10) & ((1 << 16) - 1))) & ((1 << 26) - 1)) << 2) | 0x00000000) as int32)
            }
            return OffsetSimm { imm: tmp_32, width: 26 }
        }
        ARG_IDX1_18_18 => {
            let mutable tmp_33 = (x >> 18) & ((1 << 1) - 1)
            return (tmp_33 as IdxUimm)
        }
        ARG_IDX2_19_18 => {
            let mutable tmp_34 = (x >> 18) & ((1 << 2) - 1)
            return (tmp_34 as IdxUimm)
        }
        ARG_IDX3_20_18 => {
            let mutable tmp_35 = (x >> 18) & ((1 << 3) - 1)
            return (tmp_35 as IdxUimm)
        }
        ARG_IDX4_21_18 => {
            let mutable tmp_36 = (x >> 18) & ((1 << 4) - 1)
            return (tmp_36 as IdxUimm)
        }
        ARG_IDX5_22_18 => {
            let mutable tmp_37 = (x >> 18) & ((1 << 5) - 1)
            return (tmp_37 as IdxUimm)
        }
        ARG_I13_17_5 => {
            let mutable tmp_38 = (x >> 5) & ((1 << 13) - 1)
            return Uimm { imm: tmp_38, decimal: true }
        }
        _ => {
            return nil
        }
    }
}
