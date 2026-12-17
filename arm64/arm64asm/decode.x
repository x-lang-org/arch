// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module arm64asm

import encoding.binary
import fmt

type InstArgs = [InstArg; 5]

// An instFormat describes the format of an instruction encoding.
// An instruction with 32-bit value x matches the format if x&mask == value
// and the predicator: canDecode(x) return true.
struct InstFormat {
    mask: uint32,
    value: uint32,
    op: Op,
    args: InstArgs,
    can_decode: (instr: uint32) -> boolean,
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
        if (f.can_decode != nil) and not f.can_decode(x) {
            continue
        }
        let mutable args: Args = ([Arg; 5])::zero()
        for (j, aop) in f.args {
            if aop == 0 {
                break
            }
            let arg = decode_arg(aop, x)
            if arg == nil {
                continue 'search
            }
            args[j] = arg
        }
        decoder_cover[i] = true
        inst = Inst { op: f.op, args: args, enc: x }
        return (inst, nil)
    }
    {
        let (mutable inst_1, ok) = sve_decode(x)
        if ok {
            return (inst_1, nil)
        }
    }
    return (Inst {}, err_unknown)
}

// decodeArg decodes the arg described by aop from the instruction bits x.
// It returns nil if x cannot be decoded according to aop.
function decode_arg(aop: InstArg, x: uint32) -> Arg {
    when aop is {
        _ => {
            return nil
        }
        ARG_DA => {
            return D0 + (((x >> 10) & ((1 << 5) - 1)) as Reg)
        }
        ARG_DD => {
            return D0 + ((x & ((1 << 5) - 1)) as Reg)
        }
        ARG_DM => {
            return D0 + (((x >> 16) & ((1 << 5) - 1)) as Reg)
        }
        ARG_DN => {
            return D0 + (((x >> 5) & ((1 << 5) - 1)) as Reg)
        }
        ARG_HD => {
            return H0 + ((x & ((1 << 5) - 1)) as Reg)
        }
        ARG_HN => {
            return H0 + (((x >> 5) & ((1 << 5) - 1)) as Reg)
        }
        ARG_I_ADD_SUB => {
            let imm12 = (x >> 10) & ((1 << 12) - 1)
            let mutable shift = (x >> 22) & ((1 << 2) - 1)
            if shift > 1 {
                return nil
            }
            shift = shift * 12
            return ImmShift { imm: (imm12 as uint16), shift: (shift as uint8) }
        }
        ARG_SA => {
            return S0 + (((x >> 10) & ((1 << 5) - 1)) as Reg)
        }
        ARG_SD => {
            return S0 + ((x & ((1 << 5) - 1)) as Reg)
        }
        ARG_SM => {
            return S0 + (((x >> 16) & ((1 << 5) - 1)) as Reg)
        }
        ARG_SN => {
            return S0 + (((x >> 5) & ((1 << 5) - 1)) as Reg)
        }
        ARG_WA => {
            return W0 + (((x >> 10) & ((1 << 5) - 1)) as Reg)
        }
        ARG_WD => {
            return W0 + ((x & ((1 << 5) - 1)) as Reg)
        }
        ARG_WDS => {
            return (W0 as RegSP) + ((x & ((1 << 5) - 1)) as RegSP)
        }
        ARG_WM => {
            return W0 + (((x >> 16) & ((1 << 5) - 1)) as Reg)
        }
        ARG_RM_EXTEND_UXTB0_UXTH1_UXTW2_LSL_UXTX3_SXTB4_SXTH5_SXTW6_SXTX7_0_4 => {
            return handle_extended_register(x, true)
        }
        ARG_WM_EXTEND_UXTB0_UXTH1_LSL_UXTW2_UXTX3_SXTB4_SXTH5_SXTW6_SXTX7_0_4 => {
            return handle_extended_register(x, false)
        }
        ARG_WN => {
            return W0 + (((x >> 5) & ((1 << 5) - 1)) as Reg)
        }
        ARG_WNS => {
            return (W0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
        }
        ARG_XA => {
            return X0 + (((x >> 10) & ((1 << 5) - 1)) as Reg)
        }
        ARG_XD => {
            return X0 + ((x & ((1 << 5) - 1)) as Reg)
        }
        ARG_XDS => {
            return (X0 as RegSP) + ((x & ((1 << 5) - 1)) as RegSP)
        }
        ARG_XM => {
            return X0 + (((x >> 16) & ((1 << 5) - 1)) as Reg)
        }
        ARG_WM_SHIFT_LSL0_LSR1_ASR2_0_31 => {
            return handle_immediate_shifted_register(x, 31, true, false)
        }
        ARG_WM_SHIFT_LSL0_LSR1_ASR2_ROR3_0_31 => {
            return handle_immediate_shifted_register(x, 31, true, true)
        }
        ARG_XM_SHIFT_LSL0_LSR1_ASR2_0_63 => {
            return handle_immediate_shifted_register(x, 63, false, false)
        }
        ARG_XM_SHIFT_LSL0_LSR1_ASR2_ROR3_0_63 => {
            return handle_immediate_shifted_register(x, 63, false, true)
        }
        ARG_XN => {
            return X0 + (((x >> 5) & ((1 << 5) - 1)) as Reg)
        }
        ARG_XNS => {
            return (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
        }
        ARG_SLABEL_IMM14_2 => {
            let imm14 = ((x >> 5) & ((1 << 14) - 1))
            return (((((imm14 as int64) << 2) << 48) >> 48) as PCRel)
        }
        ARG_SLABEL_IMM19_2 => {
            let imm19 = ((x >> 5) & ((1 << 19) - 1))
            return (((((imm19 as int64) << 2) << 43) >> 43) as PCRel)
        }
        ARG_SLABEL_IMM26_2 => {
            let imm26 = (x & ((1 << 26) - 1))
            return (((((imm26 as int64) << 2) << 36) >> 36) as PCRel)
        }
        ARG_SLABEL_IMMHI_IMMLO_0 => {
            let immhi = ((x >> 5) & ((1 << 19) - 1))
            let immlo = ((x >> 29) & ((1 << 2) - 1))
            let immhilo = ((immhi) << 2) | immlo
            return ((((immhilo as int64) << 43) >> 43) as PCRel)
        }
        ARG_SLABEL_IMMHI_IMMLO_12 => {
            let immhi_1 = ((x >> 5) & ((1 << 19) - 1))
            let immlo_1 = ((x >> 29) & ((1 << 2) - 1))
            let immhilo_1 = ((immhi_1) << 2) | immlo_1
            return (((((immhilo_1 as int64) << 12) << 31) >> 31) as PCRel)
        }
        ARG_XNS_MEM => {
            let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            return MemImmediate { base: rn, mode: ADDR_OFFSET, imm: 0 }
        }
        ARG_XNS_MEM_EXTEND_M_UXTW2_LSL3_SXTW6_SXTX7_0_0_1_1 => {
            return handle_mem_extend(x, 1, false)
        }
        ARG_XNS_MEM_EXTEND_M_UXTW2_LSL3_SXTW6_SXTX7_0_0_2_1 => {
            return handle_mem_extend(x, 2, false)
        }
        ARG_XNS_MEM_EXTEND_M_UXTW2_LSL3_SXTW6_SXTX7_0_0_3_1 => {
            return handle_mem_extend(x, 3, false)
        }
        ARG_XNS_MEM_EXTEND_M_UXTW2_LSL3_SXTW6_SXTX7_ABSENT_0_0_1 => {
            return handle_mem_extend(x, 1, true)
        }
        ARG_XNS_MEM_OPTIONAL_IMM12_1_UNSIGNED => {
            let rn_1 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm12_1 = (x >> 10) & ((1 << 12) - 1)
            return MemImmediate { base: rn_1, mode: ADDR_OFFSET, imm: (imm12_1 as int32) }
        }
        ARG_XNS_MEM_OPTIONAL_IMM12_2_UNSIGNED => {
            let rn_2 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm12_2 = (x >> 10) & ((1 << 12) - 1)
            return MemImmediate { base: rn_2, mode: ADDR_OFFSET, imm: ((imm12_2 << 1) as int32) }
        }
        ARG_XNS_MEM_OPTIONAL_IMM12_4_UNSIGNED => {
            let rn_3 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm12_3 = (x >> 10) & ((1 << 12) - 1)
            return MemImmediate { base: rn_3, mode: ADDR_OFFSET, imm: ((imm12_3 << 2) as int32) }
        }
        ARG_XNS_MEM_OPTIONAL_IMM12_8_UNSIGNED => {
            let rn_4 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm12_4 = (x >> 10) & ((1 << 12) - 1)
            return MemImmediate { base: rn_4, mode: ADDR_OFFSET, imm: ((imm12_4 << 3) as int32) }
        }
        ARG_XNS_MEM_OPTIONAL_IMM7_4_SIGNED => {
            let rn_5 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm7 = (x >> 15) & ((1 << 7) - 1)
            return MemImmediate { base: rn_5, mode: ADDR_OFFSET, imm: ((((imm7 << 2) as int32)) << 23) >> 23 }
        }
        ARG_XNS_MEM_OPTIONAL_IMM7_8_SIGNED => {
            let rn_6 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm7_1 = (x >> 15) & ((1 << 7) - 1)
            return MemImmediate { base: rn_6, mode: ADDR_OFFSET, imm: ((((imm7_1 << 3) as int32)) << 22) >> 22 }
        }
        ARG_XNS_MEM_OPTIONAL_IMM9_1_SIGNED => {
            let rn_7 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm9 = (x >> 12) & ((1 << 9) - 1)
            return MemImmediate { base: rn_7, mode: ADDR_OFFSET, imm: ((imm9 as int32) << 23) >> 23 }
        }
        ARG_XNS_MEM_POST_IMM7_4_SIGNED => {
            let rn_8 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm7_2 = (x >> 15) & ((1 << 7) - 1)
            return MemImmediate { base: rn_8, mode: ADDR_POST_INDEX, imm: ((((imm7_2 << 2) as int32)) << 23) >> 23 }
        }
        ARG_XNS_MEM_POST_IMM7_8_SIGNED => {
            let rn_9 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm7_3 = (x >> 15) & ((1 << 7) - 1)
            return MemImmediate { base: rn_9, mode: ADDR_POST_INDEX, imm: ((((imm7_3 << 3) as int32)) << 22) >> 22 }
        }
        ARG_XNS_MEM_POST_IMM9_1_SIGNED => {
            let rn_10 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm9_1 = (x >> 12) & ((1 << 9) - 1)
            return MemImmediate { base: rn_10, mode: ADDR_POST_INDEX, imm: (((imm9_1 as int32)) << 23) >> 23 }
        }
        ARG_XNS_MEM_WB_IMM7_4_SIGNED => {
            let rn_11 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm7_4 = (x >> 15) & ((1 << 7) - 1)
            return MemImmediate { base: rn_11, mode: ADDR_PRE_INDEX, imm: ((((imm7_4 << 2) as int32)) << 23) >> 23 }
        }
        ARG_XNS_MEM_WB_IMM7_8_SIGNED => {
            let rn_12 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm7_5 = (x >> 15) & ((1 << 7) - 1)
            return MemImmediate { base: rn_12, mode: ADDR_PRE_INDEX, imm: ((((imm7_5 << 3) as int32)) << 22) >> 22 }
        }
        ARG_XNS_MEM_WB_IMM9_1_SIGNED => {
            let rn_13 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm9_2 = (x >> 12) & ((1 << 9) - 1)
            return MemImmediate { base: rn_13, mode: ADDR_PRE_INDEX, imm: (((imm9_2 as int32)) << 23) >> 23 }
        }
        ARG_WS => {
            return W0 + (((x >> 16) & ((1 << 5) - 1)) as Reg)
        }
        ARG_WT => {
            return W0 + ((x & ((1 << 5) - 1)) as Reg)
        }
        ARG_WT2 => {
            return W0 + (((x >> 10) & ((1 << 5) - 1)) as Reg)
        }
        ARG_XS => {
            return X0 + (((x >> 16) & ((1 << 5) - 1)) as Reg)
        }
        ARG_XT => {
            return X0 + ((x & ((1 << 5) - 1)) as Reg)
        }
        ARG_XT2 => {
            return X0 + (((x >> 10) & ((1 << 5) - 1)) as Reg)
        }
        ARG_IMMEDIATE_0_127_C_RM_OP2 => {
            let crm_op2 = (x >> 5) & ((1 << 7) - 1)
            return (crm_op2 as Imm_hint)
        }
        ARG_IMMEDIATE_0_15_C_RM => {
            let crm = (x >> 8) & ((1 << 4) - 1)
            return Imm { imm: crm, decimal: false }
        }
        ARG_IMMEDIATE_0_15_NZCV => {
            let nzcv = x & ((1 << 4) - 1)
            return Imm { imm: nzcv, decimal: false }
        }
        ARG_IMMEDIATE_0_31_IMM5 => {
            let imm5 = (x >> 16) & ((1 << 5) - 1)
            return Imm { imm: imm5, decimal: false }
        }
        ARG_IMMEDIATE_0_31_IMMR => {
            let immr = (x >> 16) & ((1 << 6) - 1)
            if immr > 31 {
                return nil
            }
            return Imm { imm: immr, decimal: false }
        }
        ARG_IMMEDIATE_0_31_IMMS => {
            let imms = (x >> 10) & ((1 << 6) - 1)
            if imms > 31 {
                return nil
            }
            return Imm { imm: imms, decimal: true }
        }
        ARG_IMMEDIATE_0_63_B5_B40 => {
            let b5 = (x >> 31) & 1
            let b40 = (x >> 19) & ((1 << 5) - 1)
            return Imm { imm: (b5 << 5) | b40, decimal: true }
        }
        ARG_IMMEDIATE_0_63_IMMR => {
            let immr_1 = (x >> 16) & ((1 << 6) - 1)
            return Imm { imm: immr_1, decimal: false }
        }
        ARG_IMMEDIATE_0_63_IMMS => {
            let imms_1 = (x >> 10) & ((1 << 6) - 1)
            return Imm { imm: imms_1, decimal: true }
        }
        ARG_IMMEDIATE_0_65535_IMM16 => {
            let imm16 = (x >> 5) & ((1 << 16) - 1)
            return Imm { imm: imm16, decimal: false }
        }
        ARG_IMMEDIATE_0_7_OP1 => {
            let op1 = (x >> 16) & ((1 << 3) - 1)
            return Imm { imm: op1, decimal: true }
        }
        ARG_IMMEDIATE_0_7_OP2 => {
            let op2 = (x >> 5) & ((1 << 3) - 1)
            return Imm { imm: op2, decimal: true }
        }
        ARG_IMMEDIATE_ASR_SBFM32_M_BITFIELD_0_31_IMMR => {
            let immr_2 = (x >> 16) & ((1 << 6) - 1)
            if immr_2 > 31 {
                return nil
            }
            return Imm { imm: immr_2, decimal: true }
        }
        ARG_IMMEDIATE_ASR_SBFM64_M_BITFIELD_0_63_IMMR => {
            let immr_3 = (x >> 16) & ((1 << 6) - 1)
            return Imm { imm: immr_3, decimal: true }
        }
        ARG_IMMEDIATE_BFI_BFM32_M_BITFIELD_LSB_32_IMMR => {
            let immr_4 = (x >> 16) & ((1 << 6) - 1)
            if immr_4 > 31 {
                return nil
            }
            return Imm { imm: 32 - immr_4, decimal: true }
        }
        ARG_IMMEDIATE_BFI_BFM32_M_BITFIELD_WIDTH_32_IMMS => {
            let imms_2 = (x >> 10) & ((1 << 6) - 1)
            if imms_2 > 31 {
                return nil
            }
            return Imm { imm: imms_2 + 1, decimal: true }
        }
        ARG_IMMEDIATE_BFI_BFM64_M_BITFIELD_LSB_64_IMMR => {
            let immr_5 = (x >> 16) & ((1 << 6) - 1)
            return Imm { imm: 64 - immr_5, decimal: true }
        }
        ARG_IMMEDIATE_BFI_BFM64_M_BITFIELD_WIDTH_64_IMMS => {
            let imms_3 = (x >> 10) & ((1 << 6) - 1)
            return Imm { imm: imms_3 + 1, decimal: true }
        }
        ARG_IMMEDIATE_BFXIL_BFM32_M_BITFIELD_LSB_32_IMMR => {
            let immr_6 = (x >> 16) & ((1 << 6) - 1)
            if immr_6 > 31 {
                return nil
            }
            return Imm { imm: immr_6, decimal: true }
        }
        ARG_IMMEDIATE_BFXIL_BFM32_M_BITFIELD_WIDTH_32_IMMS => {
            let immr_7 = (x >> 16) & ((1 << 6) - 1)
            let imms_4 = (x >> 10) & ((1 << 6) - 1)
            let width = (imms_4 - immr_7) + 1
            if (width < 1) or (width > (32 - immr_7)) {
                return nil
            }
            return Imm { imm: width, decimal: true }
        }
        ARG_IMMEDIATE_BFXIL_BFM64_M_BITFIELD_LSB_64_IMMR => {
            let immr_8 = (x >> 16) & ((1 << 6) - 1)
            return Imm { imm: immr_8, decimal: true }
        }
        ARG_IMMEDIATE_BFXIL_BFM64_M_BITFIELD_WIDTH_64_IMMS => {
            let immr_9 = (x >> 16) & ((1 << 6) - 1)
            let imms_5 = (x >> 10) & ((1 << 6) - 1)
            let width_1 = (imms_5 - immr_9) + 1
            if (width_1 < 1) or (width_1 > (64 - immr_9)) {
                return nil
            }
            return Imm { imm: width_1, decimal: true }
        }
        ARG_IMMEDIATE_BITMASK_32_IMMS_IMMR => {
            return handle_bitmasks(x, 32)
        }
        ARG_IMMEDIATE_BITMASK_64_N_IMMS_IMMR => {
            return handle_bitmasks(x, 64)
        }
        ARG_IMMEDIATE_LSL_UBFM32_M_BITFIELD_0_31_IMMR => {
            let imms_6 = (x >> 10) & ((1 << 6) - 1)
            let mutable shift_1 = 31 - imms_6
            if shift_1 > 31 {
                return nil
            }
            return Imm { imm: shift_1, decimal: true }
        }
        ARG_IMMEDIATE_LSL_UBFM64_M_BITFIELD_0_63_IMMR => {
            let imms_7 = (x >> 10) & ((1 << 6) - 1)
            let mutable shift_2 = 63 - imms_7
            if shift_2 > 63 {
                return nil
            }
            return Imm { imm: shift_2, decimal: true }
        }
        ARG_IMMEDIATE_LSR_UBFM32_M_BITFIELD_0_31_IMMR => {
            let immr_10 = (x >> 16) & ((1 << 6) - 1)
            if immr_10 > 31 {
                return nil
            }
            return Imm { imm: immr_10, decimal: true }
        }
        ARG_IMMEDIATE_LSR_UBFM64_M_BITFIELD_0_63_IMMR => {
            let immr_11 = (x >> 16) & ((1 << 6) - 1)
            return Imm { imm: immr_11, decimal: true }
        }
        ARG_IMMEDIATE_OPTIONAL_0_15_C_RM => {
            let crm_1 = (x >> 8) & ((1 << 4) - 1)
            return (crm_1 as Imm_clrex)
        }
        ARG_IMMEDIATE_OPTIONAL_0_65535_IMM16 => {
            let imm16_1 = (x >> 5) & ((1 << 16) - 1)
            return (imm16_1 as Imm_dcps)
        }
        ARG_IMMEDIATE_OPT_LSL_AMOUNT_16_0_16 => {
            let imm16_2 = (x >> 5) & ((1 << 16) - 1)
            let hw = (x >> 21) & ((1 << 2) - 1)
            let mutable shift_3 = hw * 16
            if shift_3 > 16 {
                return nil
            }
            return ImmShift { imm: (imm16_2 as uint16), shift: (shift_3 as uint8) }
        }
        ARG_IMMEDIATE_OPT_LSL_AMOUNT_16_0_48 => {
            let imm16_3 = (x >> 5) & ((1 << 16) - 1)
            let hw_1 = (x >> 21) & ((1 << 2) - 1)
            let mutable shift_4 = hw_1 * 16
            return ImmShift { imm: (imm16_3 as uint16), shift: (shift_4 as uint8) }
        }
        ARG_IMMEDIATE_SBFIZ_SBFM32_M_BITFIELD_LSB_32_IMMR => {
            let immr_12 = (x >> 16) & ((1 << 6) - 1)
            if immr_12 > 31 {
                return nil
            }
            return Imm { imm: 32 - immr_12, decimal: true }
        }
        ARG_IMMEDIATE_SBFIZ_SBFM32_M_BITFIELD_WIDTH_32_IMMS => {
            let imms_8 = (x >> 10) & ((1 << 6) - 1)
            if imms_8 > 31 {
                return nil
            }
            return Imm { imm: imms_8 + 1, decimal: true }
        }
        ARG_IMMEDIATE_SBFIZ_SBFM64_M_BITFIELD_LSB_64_IMMR => {
            let immr_13 = (x >> 16) & ((1 << 6) - 1)
            return Imm { imm: 64 - immr_13, decimal: true }
        }
        ARG_IMMEDIATE_SBFIZ_SBFM64_M_BITFIELD_WIDTH_64_IMMS => {
            let imms_9 = (x >> 10) & ((1 << 6) - 1)
            return Imm { imm: imms_9 + 1, decimal: true }
        }
        ARG_IMMEDIATE_SBFX_SBFM32_M_BITFIELD_LSB_32_IMMR => {
            let immr_14 = (x >> 16) & ((1 << 6) - 1)
            if immr_14 > 31 {
                return nil
            }
            return Imm { imm: immr_14, decimal: true }
        }
        ARG_IMMEDIATE_SBFX_SBFM32_M_BITFIELD_WIDTH_32_IMMS => {
            let immr_15 = (x >> 16) & ((1 << 6) - 1)
            let imms_10 = (x >> 10) & ((1 << 6) - 1)
            let width_2 = (imms_10 - immr_15) + 1
            if (width_2 < 1) or (width_2 > (32 - immr_15)) {
                return nil
            }
            return Imm { imm: width_2, decimal: true }
        }
        ARG_IMMEDIATE_SBFX_SBFM64_M_BITFIELD_LSB_64_IMMR => {
            let immr_16 = (x >> 16) & ((1 << 6) - 1)
            return Imm { imm: immr_16, decimal: true }
        }
        ARG_IMMEDIATE_SBFX_SBFM64_M_BITFIELD_WIDTH_64_IMMS => {
            let immr_17 = (x >> 16) & ((1 << 6) - 1)
            let imms_11 = (x >> 10) & ((1 << 6) - 1)
            let width_3 = (imms_11 - immr_17) + 1
            if (width_3 < 1) or (width_3 > (64 - immr_17)) {
                return nil
            }
            return Imm { imm: width_3, decimal: true }
        }
        ARG_IMMEDIATE_SHIFT_32_IMPLICIT_IMM16_HW => {
            let imm16_4 = (x >> 5) & ((1 << 16) - 1)
            let hw_2 = (x >> 21) & ((1 << 2) - 1)
            let mutable shift_5 = hw_2 * 16
            if shift_5 > 16 {
                return nil
            }
            let result = (imm16_4 as uint32) << shift_5
            return Imm { imm: result, decimal: false }
        }
        ARG_IMMEDIATE_SHIFT_32_IMPLICIT_INVERSE_IMM16_HW => {
            let imm16_5 = (x >> 5) & ((1 << 16) - 1)
            let hw_3 = (x >> 21) & ((1 << 2) - 1)
            let mutable shift_6 = hw_3 * 16
            if shift_6 > 16 {
                return nil
            }
            let result_1 = (imm16_5 as uint32) << shift_6
            return Imm { imm: ~result_1, decimal: false }
        }
        ARG_IMMEDIATE_SHIFT_64_IMPLICIT_IMM16_HW => {
            let imm16_6 = (x >> 5) & ((1 << 16) - 1)
            let hw_4 = (x >> 21) & ((1 << 2) - 1)
            let mutable shift_7 = hw_4 * 16
            let result_2 = (imm16_6 as uint64) << shift_7
            return Imm64 { imm: result_2, decimal: false }
        }
        ARG_IMMEDIATE_SHIFT_64_IMPLICIT_INVERSE_IMM16_HW => {
            let imm16_7 = (x >> 5) & ((1 << 16) - 1)
            let hw_5 = (x >> 21) & ((1 << 2) - 1)
            let mutable shift_8 = hw_5 * 16
            let result_3 = (imm16_7 as uint64) << shift_8
            return Imm64 { imm: ~result_3, decimal: false }
        }
        ARG_IMMEDIATE_UBFIZ_UBFM32_M_BITFIELD_LSB_32_IMMR => {
            let immr_18 = (x >> 16) & ((1 << 6) - 1)
            if immr_18 > 31 {
                return nil
            }
            return Imm { imm: 32 - immr_18, decimal: true }
        }
        ARG_IMMEDIATE_UBFIZ_UBFM32_M_BITFIELD_WIDTH_32_IMMS => {
            let imms_12 = (x >> 10) & ((1 << 6) - 1)
            if imms_12 > 31 {
                return nil
            }
            return Imm { imm: imms_12 + 1, decimal: true }
        }
        ARG_IMMEDIATE_UBFIZ_UBFM64_M_BITFIELD_LSB_64_IMMR => {
            let immr_19 = (x >> 16) & ((1 << 6) - 1)
            return Imm { imm: 64 - immr_19, decimal: true }
        }
        ARG_IMMEDIATE_UBFIZ_UBFM64_M_BITFIELD_WIDTH_64_IMMS => {
            let imms_13 = (x >> 10) & ((1 << 6) - 1)
            return Imm { imm: imms_13 + 1, decimal: true }
        }
        ARG_IMMEDIATE_UBFX_UBFM32_M_BITFIELD_LSB_32_IMMR => {
            let immr_20 = (x >> 16) & ((1 << 6) - 1)
            if immr_20 > 31 {
                return nil
            }
            return Imm { imm: immr_20, decimal: true }
        }
        ARG_IMMEDIATE_UBFX_UBFM32_M_BITFIELD_WIDTH_32_IMMS => {
            let immr_21 = (x >> 16) & ((1 << 6) - 1)
            let imms_14 = (x >> 10) & ((1 << 6) - 1)
            let width_4 = (imms_14 - immr_21) + 1
            if (width_4 < 1) or (width_4 > (32 - immr_21)) {
                return nil
            }
            return Imm { imm: width_4, decimal: true }
        }
        ARG_IMMEDIATE_UBFX_UBFM64_M_BITFIELD_LSB_64_IMMR => {
            let immr_22 = (x >> 16) & ((1 << 6) - 1)
            return Imm { imm: immr_22, decimal: true }
        }
        ARG_IMMEDIATE_UBFX_UBFM64_M_BITFIELD_WIDTH_64_IMMS => {
            let immr_23 = (x >> 16) & ((1 << 6) - 1)
            let imms_15 = (x >> 10) & ((1 << 6) - 1)
            let width_5 = (imms_15 - immr_23) + 1
            if (width_5 < 1) or (width_5 > (64 - immr_23)) {
                return nil
            }
            return Imm { imm: width_5, decimal: true }
        }
        ARG_RT_31_1_W0_X1 => {
            let b5_1 = (x >> 31) & 1
            let rt = x & ((1 << 5) - 1)
            if b5_1 == 0 {
                return W0 + (rt as Reg)
            } else {
                return X0 + (rt as Reg)
            }
        }
        ARG_COND_ALLOW_ALNV_NORMAL => {
            let cond = (x >> 12) & ((1 << 4) - 1)
            return Cond { value: (cond as uint8), invert: false }
        }
        ARG_CONDITIONAL => {
            let cond_1 = x & ((1 << 4) - 1)
            return Cond { value: (cond_1 as uint8), invert: false }
        }
        ARG_COND_NOT_ALLOW_ALNV_INVERT => {
            let cond_2 = (x >> 12) & ((1 << 4) - 1)
            if (cond_2 >> 1) == 7 {
                return nil
            }
            return Cond { value: (cond_2 as uint8), invert: true }
        }
        ARG_CM => {
            let c_rm = (x >> 8) & ((1 << 4) - 1)
            return (c_rm as Imm_c)
        }
        ARG_CN => {
            let c_rn = (x >> 12) & ((1 << 4) - 1)
            return (c_rn as Imm_c)
        }
        ARG_OPTION_DMB_BO_SYSTEM_C_RM => {
            let c_rm_1 = (x >> 8) & ((1 << 4) - 1)
            return (c_rm_1 as Imm_option)
        }
        ARG_OPTION_DSB_BO_SYSTEM_C_RM => {
            let c_rm_2 = (x >> 8) & ((1 << 4) - 1)
            return (c_rm_2 as Imm_option)
        }
        ARG_OPTION_ISB_BI_SYSTEM_C_RM => {
            let c_rm_3 = (x >> 8) & ((1 << 4) - 1)
            if c_rm_3 == 15 {
                return (c_rm_3 as Imm_option)
            }
            return Imm { imm: c_rm_3, decimal: false }
        }
        ARG_PRFOP_RT => {
            let rt_1 = x & ((1 << 5) - 1)
            return (rt_1 as Imm_prfop)
        }
        ARG_PSTATEFIELD_OP1_OP2_SP_SEL_05_DAIF_SET_36_DAIF_CLR_37 => {
            let op1_1 = (x >> 16) & ((1 << 3) - 1)
            let op2_1 = (x >> 5) & ((1 << 3) - 1)
            if (op1_1 == 0) and (op2_1 == 5) {
                return SP_SEL
            } else if (op1_1 == 3) and (op2_1 == 6) {
                return DAIF_SET
            } else if (op1_1 == 3) and (op2_1 == 7) {
                return DAIF_CLR
            }
            return nil
        }
        ARG_SYSREG_O0_OP1_C_RN_C_RM_OP2 => {
            let op0 = (x >> 19) & ((1 << 2) - 1)
            let op1_2 = (x >> 16) & ((1 << 3) - 1)
            let c_rn_1 = (x >> 12) & ((1 << 4) - 1)
            let c_rm_4 = (x >> 8) & ((1 << 4) - 1)
            let op2_2 = (x >> 5) & ((1 << 3) - 1)
            return Systemreg { op0: (op0 as uint8), op1: (op1_2 as uint8), cn: (c_rn_1 as uint8), cm: (c_rm_4 as uint8), op2: (op2_2 as uint8) }
        }
        ARG_SYSOP_AT_SYS_CR_SYSTEM => {
            return nil
        }
        ARG_SYSOP_SYS_CR_SYSTEM => {
            return nil
        }
        ARG_SYSOP_DC_SYS_CR_SYSTEM | ARG_SYSOP_TLBI_SYS_CR_SYSTEM => {
            let op1_3 = (x >> 16) & 7
            let cn = (x >> 12) & 15
            let cm = (x >> 8) & 15
            let op2_3 = (x >> 5) & 7
            let sys_inst = SysInstFields { op1: (op1_3 as uint8), cn: (cn as uint8), cm: (cm as uint8), op2: (op2_3 as uint8) }
            let attrs = sys_inst.get_attrs()
            let reg = ((x & 31) as integer)
            if not attrs.has_operand2 {
                if reg == 31 {
                    return SysOp { op: sys_inst, r: 0, has_operand2: false }
                }
                return nil
            }
            return SysOp { op: sys_inst, r: X0 + (reg as Reg), has_operand2: true }
        }
        ARG_BT => {
            return B0 + ((x & ((1 << 5) - 1)) as Reg)
        }
        ARG_DT => {
            return D0 + ((x & ((1 << 5) - 1)) as Reg)
        }
        ARG_DT2 => {
            return D0 + (((x >> 10) & ((1 << 5) - 1)) as Reg)
        }
        ARG_HT => {
            return H0 + ((x & ((1 << 5) - 1)) as Reg)
        }
        ARG_IMMEDIATE_0_63_IMMH_IMMB_U_INTIMMHIMMB64_8 => {
            let immh = (x >> 19) & ((1 << 4) - 1)
            if (immh & 8) == 0 {
                return nil
            }
            let immb = (x >> 16) & ((1 << 3) - 1)
            return Imm { imm: ((immh << 3) + immb) - 64, decimal: true }
        }
        ARG_IMMEDIATE_0_WIDTH_IMMH_IMMB_SEE_ADVANCED_SIM_DMODIFIEDIMMEDIATE_0_U_INTIMMHIMMB8_1_U_INTIMMHIMMB16_2_U_INTIMMHIMMB32_4 => {
            let immh_1 = (x >> 19) & ((1 << 4) - 1)
            let immb_1 = (x >> 16) & ((1 << 3) - 1)
            if immh_1 == 1 {
                return Imm { imm: ((immh_1 << 3) + immb_1) - 8, decimal: true }
            } else if (immh_1 >> 1) == 1 {
                return Imm { imm: ((immh_1 << 3) + immb_1) - 16, decimal: true }
            } else if (immh_1 >> 2) == 1 {
                return Imm { imm: ((immh_1 << 3) + immb_1) - 32, decimal: true }
            } else {
                return nil
            }
        }
        ARG_IMMEDIATE_0_WIDTH_IMMH_IMMB_SEE_ADVANCED_SIM_DMODIFIEDIMMEDIATE_0_U_INTIMMHIMMB8_1_U_INTIMMHIMMB16_2_U_INTIMMHIMMB32_4_U_INTIMMHIMMB64_8 => {
            {
                let immh_2 = (x >> 19) & ((1 << 4) - 1)
                let immb_2 = (x >> 16) & ((1 << 3) - 1)
                if immh_2 == 1 {
                    return Imm { imm: ((immh_2 << 3) + immb_2) - 8, decimal: true }
                } else if (immh_2 >> 1) == 1 {
                    return Imm { imm: ((immh_2 << 3) + immb_2) - 16, decimal: true }
                } else if (immh_2 >> 2) == 1 {
                    return Imm { imm: ((immh_2 << 3) + immb_2) - 32, decimal: true }
                } else if (immh_2 >> 3) == 1 {
                    return Imm { imm: ((immh_2 << 3) + immb_2) - 64, decimal: true }
                } else {
                    return nil
                }
            }
        }
        ARG_IMMEDIATE_0_WIDTH_M1_IMMH_IMMB_U_INTIMMHIMMB8_1_U_INTIMMHIMMB16_2_U_INTIMMHIMMB32_4_U_INTIMMHIMMB64_8 => {
            let immh_3 = (x >> 19) & ((1 << 4) - 1)
            let immb_3 = (x >> 16) & ((1 << 3) - 1)
            if immh_3 == 1 {
                return Imm { imm: ((immh_3 << 3) + immb_3) - 8, decimal: true }
            } else if (immh_3 >> 1) == 1 {
                return Imm { imm: ((immh_3 << 3) + immb_3) - 16, decimal: true }
            } else if (immh_3 >> 2) == 1 {
                return Imm { imm: ((immh_3 << 3) + immb_3) - 32, decimal: true }
            } else if (immh_3 >> 3) == 1 {
                return Imm { imm: ((immh_3 << 3) + immb_3) - 64, decimal: true }
            } else {
                return nil
            }
        }
        ARG_IMMEDIATE_0_WIDTH_SIZE_8_0_16_1_32_2 => {
            let size = (x >> 22) & ((1 << 2) - 1)
            when size is {
                0 => {
                    return Imm { imm: 8, decimal: true }
                }
                1 => {
                    return Imm { imm: 16, decimal: true }
                }
                2 => {
                    return Imm { imm: 32, decimal: true }
                }
                _ => {
                    return nil
                }
            }
        }
        ARG_IMMEDIATE_1_64_IMMH_IMMB_128_U_INTIMMHIMMB_8 => {
            let immh_4 = (x >> 19) & ((1 << 4) - 1)
            if (immh_4 & 8) == 0 {
                return nil
            }
            let immb_4 = (x >> 16) & ((1 << 3) - 1)
            return Imm { imm: 128 - ((immh_4 << 3) + immb_4), decimal: true }
        }
        ARG_IMMEDIATE_1_WIDTH_IMMH_IMMB_16_U_INTIMMHIMMB_1_32_U_INTIMMHIMMB_2_64_U_INTIMMHIMMB_4 => {
            {
                let immh_5 = (x >> 19) & ((1 << 4) - 1)
                let immb_5 = (x >> 16) & ((1 << 3) - 1)
                if immh_5 == 1 {
                    return Imm { imm: 16 - ((immh_5 << 3) + immb_5), decimal: true }
                } else if (immh_5 >> 1) == 1 {
                    return Imm { imm: 32 - ((immh_5 << 3) + immb_5), decimal: true }
                } else if (immh_5 >> 2) == 1 {
                    return Imm { imm: 64 - ((immh_5 << 3) + immb_5), decimal: true }
                } else {
                    return nil
                }
            }
        }
        ARG_IMMEDIATE_1_WIDTH_IMMH_IMMB_SEE_ADVANCED_SIM_DMODIFIEDIMMEDIATE_0_16_U_INTIMMHIMMB_1_32_U_INTIMMHIMMB_2_64_U_INTIMMHIMMB_4 => {
            let immh_6 = (x >> 19) & ((1 << 4) - 1)
            let immb_6 = (x >> 16) & ((1 << 3) - 1)
            if immh_6 == 1 {
                return Imm { imm: 16 - ((immh_6 << 3) + immb_6), decimal: true }
            } else if (immh_6 >> 1) == 1 {
                return Imm { imm: 32 - ((immh_6 << 3) + immb_6), decimal: true }
            } else if (immh_6 >> 2) == 1 {
                return Imm { imm: 64 - ((immh_6 << 3) + immb_6), decimal: true }
            } else {
                return nil
            }
        }
        ARG_IMMEDIATE_1_WIDTH_IMMH_IMMB_SEE_ADVANCED_SIM_DMODIFIEDIMMEDIATE_0_16_U_INTIMMHIMMB_1_32_U_INTIMMHIMMB_2_64_U_INTIMMHIMMB_4_128_U_INTIMMHIMMB_8 => {
            let immh_7 = (x >> 19) & ((1 << 4) - 1)
            let immb_7 = (x >> 16) & ((1 << 3) - 1)
            if immh_7 == 1 {
                return Imm { imm: 16 - ((immh_7 << 3) + immb_7), decimal: true }
            } else if (immh_7 >> 1) == 1 {
                return Imm { imm: 32 - ((immh_7 << 3) + immb_7), decimal: true }
            } else if (immh_7 >> 2) == 1 {
                return Imm { imm: 64 - ((immh_7 << 3) + immb_7), decimal: true }
            } else if (immh_7 >> 3) == 1 {
                return Imm { imm: 128 - ((immh_7 << 3) + immb_7), decimal: true }
            } else {
                return nil
            }
        }
        ARG_IMMEDIATE_8X8_A_B_C_D_E_F_G_H => {
            let mutable imm: uint64 = 0
            if (x & (1 << 5)) != 0 {
                imm = (1 << 8) - 1
            } else {
                imm = 0
            }
            if (x & (1 << 6)) != 0 {
                imm += ((1 << 8) - 1) << 8
            }
            if (x & (1 << 7)) != 0 {
                imm += ((1 << 8) - 1) << 16
            }
            if (x & (1 << 8)) != 0 {
                imm += ((1 << 8) - 1) << 24
            }
            if (x & (1 << 9)) != 0 {
                imm += ((1 << 8) - 1) << 32
            }
            if (x & (1 << 16)) != 0 {
                imm += ((1 << 8) - 1) << 40
            }
            if (x & (1 << 17)) != 0 {
                imm += ((1 << 8) - 1) << 48
            }
            if (x & (1 << 18)) != 0 {
                imm += ((1 << 8) - 1) << 56
            }
            return Imm64 { imm: imm, decimal: false }
        }
        ARG_IMMEDIATE_EXP_3_PRE_4_A_B_C_D_E_F_G_H => {
            let pre = (x >> 5) & ((1 << 4) - 1)
            let mutable exp = 1 - ((x >> 17) & 1)
            exp = (exp << 2) + (((x >> 16) & 1) << 1) + ((x >> 9) & 1)
            let s = ((x >> 18) & 1)
            return Imm_fp { s: (s as uint8), exp: (exp as int8) - 3, pre: (pre as uint8) }
        }
        ARG_IMMEDIATE_EXP_3_PRE_4_IMM8 => {
            let pre_1 = (x >> 13) & ((1 << 4) - 1)
            let mutable exp_1 = 1 - ((x >> 19) & 1)
            exp_1 = (exp_1 << 2) + ((x >> 17) & ((1 << 2) - 1))
            let s_1 = ((x >> 20) & 1)
            return Imm_fp { s: (s_1 as uint8), exp: (exp_1 as int8) - 3, pre: (pre_1 as uint8) }
        }
        ARG_IMMEDIATE_FBITS_MIN_1_MAX_0_SUB_0_IMMH_IMMB_64_U_INTIMMHIMMB_4_128_U_INTIMMHIMMB_8 => {
            {
                let immh_8 = (x >> 19) & ((1 << 4) - 1)
                let immb_8 = (x >> 16) & ((1 << 3) - 1)
                if (immh_8 >> 2) == 1 {
                    return Imm { imm: 64 - ((immh_8 << 3) + immb_8), decimal: true }
                } else if (immh_8 >> 3) == 1 {
                    return Imm { imm: 128 - ((immh_8 << 3) + immb_8), decimal: true }
                } else {
                    return nil
                }
            }
        }
        ARG_IMMEDIATE_FBITS_MIN_1_MAX_0_SUB_0_IMMH_IMMB_SEE_ADVANCED_SIM_DMODIFIEDIMMEDIATE_0_64_U_INTIMMHIMMB_4_128_U_INTIMMHIMMB_8 => {
            let immh_9 = (x >> 19) & ((1 << 4) - 1)
            let immb_9 = (x >> 16) & ((1 << 3) - 1)
            if (immh_9 >> 2) == 1 {
                return Imm { imm: 64 - ((immh_9 << 3) + immb_9), decimal: true }
            } else if (immh_9 >> 3) == 1 {
                return Imm { imm: 128 - ((immh_9 << 3) + immb_9), decimal: true }
            } else {
                return nil
            }
        }
        ARG_IMMEDIATE_FBITS_MIN_1_MAX_32_SUB_64_SCALE => {
            let scale = (x >> 10) & ((1 << 6) - 1)
            let fbits = 64 - scale
            if fbits > 32 {
                return nil
            }
            return Imm { imm: fbits, decimal: true }
        }
        ARG_IMMEDIATE_FBITS_MIN_1_MAX_64_SUB_64_SCALE => {
            let scale_1 = (x >> 10) & ((1 << 6) - 1)
            let fbits_1 = 64 - scale_1
            return Imm { imm: fbits_1, decimal: true }
        }
        ARG_IMMEDIATE_FLOATZERO => {
            return Imm { imm: 0, decimal: true }
        }
        ARG_IMMEDIATE_INDEX_Q_IMM4_IMM4LT20GT_00_IMM4_10 => {
            let q = (x >> 30) & 1
            let imm4 = (x >> 11) & ((1 << 4) - 1)
            if (q == 1) or ((imm4 >> 3) == 0) {
                return Imm { imm: imm4, decimal: true }
            } else {
                return nil
            }
        }
        ARG_IMMEDIATE_MSL_A_B_C_D_E_F_G_H_CMODE_8_0_16_1 => {
            let mutable shift_9: uint8 = 0
            let mutable imm8 = (x >> 16) & ((1 << 3) - 1)
            imm8 = (imm8 << 5) | ((x >> 5) & ((1 << 5) - 1))
            if ((x >> 12) & 1) == 0 {
                shift_9 = 8 + 128
            } else {
                shift_9 = 16 + 128
            }
            return ImmShift { imm: (imm8 as uint16), shift: shift_9 }
        }
        ARG_IMMEDIATE_OPT_LSL_A_B_C_D_E_F_G_H_CMODE_0_0_8_1 => {
            let mutable imm8_1 = (x >> 16) & ((1 << 3) - 1)
            imm8_1 = (imm8_1 << 5) | ((x >> 5) & ((1 << 5) - 1))
            let cmode1 = (x >> 13) & 1
            let mutable shift_10 = 8 * cmode1
            return ImmShift { imm: (imm8_1 as uint16), shift: (shift_10 as uint8) }
        }
        ARG_IMMEDIATE_OPT_LSL_A_B_C_D_E_F_G_H_CMODE_0_0_8_1_16_2_24_3 => {
            let mutable imm8_2 = (x >> 16) & ((1 << 3) - 1)
            imm8_2 = (imm8_2 << 5) | ((x >> 5) & ((1 << 5) - 1))
            let cmode1_1 = (x >> 13) & ((1 << 2) - 1)
            let mutable shift_11 = 8 * cmode1_1
            return ImmShift { imm: (imm8_2 as uint16), shift: (shift_11 as uint8) }
        }
        ARG_IMMEDIATE_OPT_LSL_ZERO_A_B_C_D_E_F_G_H => {
            let mutable imm8_3 = (x >> 16) & ((1 << 3) - 1)
            imm8_3 = (imm8_3 << 5) | ((x >> 5) & ((1 << 5) - 1))
            return ImmShift { imm: (imm8_3 as uint16), shift: 0 }
        }
        ARG_IMMEDIATE_ZERO => {
            return Imm { imm: 0, decimal: true }
        }
        ARG_QD => {
            return Q0 + ((x & ((1 << 5) - 1)) as Reg)
        }
        ARG_QN => {
            return Q0 + (((x >> 5) & ((1 << 5) - 1)) as Reg)
        }
        ARG_QT => {
            return Q0 + ((x & ((1 << 5) - 1)) as Reg)
        }
        ARG_QT2 => {
            return Q0 + (((x >> 10) & ((1 << 5) - 1)) as Reg)
        }
        ARG_RN_16_5_W1_W2_W4_X8 => {
            let imm5_1 = (x >> 16) & ((1 << 5) - 1)
            if ((imm5_1 & 1) == 1) or ((imm5_1 & 2) == 2) or ((imm5_1 & 4) == 4) {
                return W0 + (((x >> 5) & ((1 << 5) - 1)) as Reg)
            } else if (imm5_1 & 8) == 8 {
                return X0 + (((x >> 5) & ((1 << 5) - 1)) as Reg)
            } else {
                return nil
            }
        }
        ARG_ST => {
            return S0 + ((x & ((1 << 5) - 1)) as Reg)
        }
        ARG_ST2 => {
            return S0 + (((x >> 10) & ((1 << 5) - 1)) as Reg)
        }
        ARG_VD_16_5_B1_H2_S4_D8 => {
            let imm5_2 = (x >> 16) & ((1 << 5) - 1)
            let rd = x & ((1 << 5) - 1)
            if (imm5_2 & 1) == 1 {
                return B0 + (rd as Reg)
            } else if (imm5_2 & 2) == 2 {
                return H0 + (rd as Reg)
            } else if (imm5_2 & 4) == 4 {
                return S0 + (rd as Reg)
            } else if (imm5_2 & 8) == 8 {
                return D0 + (rd as Reg)
            } else {
                return nil
            }
        }
        ARG_VD_19_4_B1_H2_S4 => {
            let immh_10 = (x >> 19) & ((1 << 4) - 1)
            let rd_1 = x & ((1 << 5) - 1)
            if immh_10 == 1 {
                return B0 + (rd_1 as Reg)
            } else if (immh_10 >> 1) == 1 {
                return H0 + (rd_1 as Reg)
            } else if (immh_10 >> 2) == 1 {
                return S0 + (rd_1 as Reg)
            } else {
                return nil
            }
        }
        ARG_VD_19_4_B1_H2_S4_D8 => {
            let immh_11 = (x >> 19) & ((1 << 4) - 1)
            let rd_2 = x & ((1 << 5) - 1)
            if immh_11 == 1 {
                return B0 + (rd_2 as Reg)
            } else if (immh_11 >> 1) == 1 {
                return H0 + (rd_2 as Reg)
            } else if (immh_11 >> 2) == 1 {
                return S0 + (rd_2 as Reg)
            } else if (immh_11 >> 3) == 1 {
                return D0 + (rd_2 as Reg)
            } else {
                return nil
            }
        }
        ARG_VD_19_4_D8 => {
            let immh_12 = (x >> 19) & ((1 << 4) - 1)
            let rd_3 = x & ((1 << 5) - 1)
            if (immh_12 >> 3) == 1 {
                return D0 + (rd_3 as Reg)
            } else {
                return nil
            }
        }
        ARG_VD_19_4_S4_D8 => {
            let immh_13 = (x >> 19) & ((1 << 4) - 1)
            let rd_4 = x & ((1 << 5) - 1)
            if (immh_13 >> 2) == 1 {
                return S0 + (rd_4 as Reg)
            } else if (immh_13 >> 3) == 1 {
                return D0 + (rd_4 as Reg)
            } else {
                return nil
            }
        }
        ARG_VD_22_1_S0 => {
            let sz = (x >> 22) & 1
            let rd_5 = x & ((1 << 5) - 1)
            if sz == 0 {
                return S0 + (rd_5 as Reg)
            } else {
                return nil
            }
        }
        ARG_VD_22_1_S0_D1 => {
            let sz_1 = (x >> 22) & 1
            let rd_6 = x & ((1 << 5) - 1)
            if sz_1 == 0 {
                return S0 + (rd_6 as Reg)
            } else {
                return D0 + (rd_6 as Reg)
            }
        }
        ARG_VD_22_1_S1 => {
            let sz_2 = (x >> 22) & 1
            let rd_7 = x & ((1 << 5) - 1)
            if sz_2 == 1 {
                return S0 + (rd_7 as Reg)
            } else {
                return nil
            }
        }
        ARG_VD_22_2_B0_H1_S2 => {
            let size_1 = (x >> 22) & ((1 << 2) - 1)
            let rd_8 = x & ((1 << 5) - 1)
            if size_1 == 0 {
                return B0 + (rd_8 as Reg)
            } else if size_1 == 1 {
                return H0 + (rd_8 as Reg)
            } else if size_1 == 2 {
                return S0 + (rd_8 as Reg)
            } else {
                return nil
            }
        }
        ARG_VD_22_2_B0_H1_S2_D3 => {
            let size_2 = (x >> 22) & ((1 << 2) - 1)
            let rd_9 = x & ((1 << 5) - 1)
            if size_2 == 0 {
                return B0 + (rd_9 as Reg)
            } else if size_2 == 1 {
                return H0 + (rd_9 as Reg)
            } else if size_2 == 2 {
                return S0 + (rd_9 as Reg)
            } else {
                return D0 + (rd_9 as Reg)
            }
        }
        ARG_VD_22_2_D3 => {
            let size_3 = (x >> 22) & ((1 << 2) - 1)
            let rd_10 = x & ((1 << 5) - 1)
            if size_3 == 3 {
                return D0 + (rd_10 as Reg)
            } else {
                return nil
            }
        }
        ARG_VD_22_2_H0_S1_D2 => {
            let size_4 = (x >> 22) & ((1 << 2) - 1)
            let rd_11 = x & ((1 << 5) - 1)
            if size_4 == 0 {
                return H0 + (rd_11 as Reg)
            } else if size_4 == 1 {
                return S0 + (rd_11 as Reg)
            } else if size_4 == 2 {
                return D0 + (rd_11 as Reg)
            } else {
                return nil
            }
        }
        ARG_VD_22_2_H1_S2 => {
            let size_5 = (x >> 22) & ((1 << 2) - 1)
            let rd_12 = x & ((1 << 5) - 1)
            if size_5 == 1 {
                return H0 + (rd_12 as Reg)
            } else if size_5 == 2 {
                return S0 + (rd_12 as Reg)
            } else {
                return nil
            }
        }
        ARG_VD_22_2_S1_D2 => {
            let size_6 = (x >> 22) & ((1 << 2) - 1)
            let rd_13 = x & ((1 << 5) - 1)
            if size_6 == 1 {
                return S0 + (rd_13 as Reg)
            } else if size_6 == 2 {
                return D0 + (rd_13 as Reg)
            } else {
                return nil
            }
        }
        ARG_VD_ARRANGEMENT_16_B => {
            let rd_14 = x & ((1 << 5) - 1)
            return RegisterWithArrangement { r: V0 + (rd_14 as Reg), a: ARRANGEMENT16_B, cnt: 0 }
        }
        ARG_VD_ARRANGEMENT_2_D => {
            let rd_15 = x & ((1 << 5) - 1)
            return RegisterWithArrangement { r: V0 + (rd_15 as Reg), a: ARRANGEMENT2_D, cnt: 0 }
        }
        ARG_VD_ARRANGEMENT_4_S => {
            let rd_16 = x & ((1 << 5) - 1)
            return RegisterWithArrangement { r: V0 + (rd_16 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
        }
        ARG_VD_ARRANGEMENT_D_INDEX_1 => {
            let rd_17 = x & ((1 << 5) - 1)
            return RegisterWithArrangementAndIndex { r: V0 + (rd_17 as Reg), a: ARRANGEMENT_D, index: 1, cnt: 0 }
        }
        ARG_VD_ARRANGEMENT_IMM5_B1_H2_S4_D8_INDEX_IMM5_IMM5LT41GT_1_IMM5LT42GT_2_IMM5LT43GT_4_IMM5LT4GT_8_1 => {
            let mutable a: Arrangement = 0
            let mutable index_1: uint32 = 0
            let rd_18 = x & ((1 << 5) - 1)
            let imm5_3 = (x >> 16) & ((1 << 5) - 1)
            if (imm5_3 & 1) == 1 {
                a = ARRANGEMENT_B
                index_1 = imm5_3 >> 1
            } else if (imm5_3 & 2) == 2 {
                a = ARRANGEMENT_H
                index_1 = imm5_3 >> 2
            } else if (imm5_3 & 4) == 4 {
                a = ARRANGEMENT_S
                index_1 = imm5_3 >> 3
            } else if (imm5_3 & 8) == 8 {
                a = ARRANGEMENT_D
                index_1 = imm5_3 >> 4
            } else {
                return nil
            }
            return RegisterWithArrangementAndIndex { r: V0 + (rd_18 as Reg), a: a, index: (index_1 as uint8), cnt: 0 }
        }
        ARG_VD_ARRANGEMENT_IMM5_Q8_B10_16_B11_4_H20_8_H21_2_S40_4_S41_2_D81 => {
            let rd_19 = x & ((1 << 5) - 1)
            let imm5_4 = (x >> 16) & ((1 << 5) - 1)
            let q_1 = (x >> 30) & 1
            if (imm5_4 & 1) == 1 {
                if q_1 == 0 {
                    return RegisterWithArrangement { r: V0 + (rd_19 as Reg), a: ARRANGEMENT8_B, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rd_19 as Reg), a: ARRANGEMENT16_B, cnt: 0 }
                }
            } else if (imm5_4 & 2) == 2 {
                if q_1 == 0 {
                    return RegisterWithArrangement { r: V0 + (rd_19 as Reg), a: ARRANGEMENT4_H, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rd_19 as Reg), a: ARRANGEMENT8_H, cnt: 0 }
                }
            } else if (imm5_4 & 4) == 4 {
                if q_1 == 0 {
                    return RegisterWithArrangement { r: V0 + (rd_19 as Reg), a: ARRANGEMENT2_S, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rd_19 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
                }
            } else if ((imm5_4 & 8) == 8) and (q_1 == 1) {
                return RegisterWithArrangement { r: V0 + (rd_19 as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            } else {
                return nil
            }
        }
        ARG_VD_ARRANGEMENT_IMMH_Q_SEE_ADVANCED_SIM_DMODIFIEDIMMEDIATE_00_2_S40_4_S41_2_D81 => {
            let rd_20 = x & ((1 << 5) - 1)
            let immh_14 = (x >> 19) & ((1 << 4) - 1)
            let q_2 = (x >> 30) & 1
            if (immh_14 >> 2) == 1 {
                if q_2 == 0 {
                    return RegisterWithArrangement { r: V0 + (rd_20 as Reg), a: ARRANGEMENT2_S, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rd_20 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
                }
            } else if (immh_14 >> 3) == 1 {
                if q_2 == 1 {
                    return RegisterWithArrangement { r: V0 + (rd_20 as Reg), a: ARRANGEMENT2_D, cnt: 0 }
                }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_IMMH_Q_SEE_ADVANCED_SIM_DMODIFIEDIMMEDIATE_00_8_B10_16_B11_4_H20_8_H21_2_S40_4_S41 => {
            let rd_21 = x & ((1 << 5) - 1)
            let immh_15 = (x >> 19) & ((1 << 4) - 1)
            let q_3 = (x >> 30) & 1
            if immh_15 == 1 {
                if q_3 == 0 {
                    return RegisterWithArrangement { r: V0 + (rd_21 as Reg), a: ARRANGEMENT8_B, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rd_21 as Reg), a: ARRANGEMENT16_B, cnt: 0 }
                }
            } else if (immh_15 >> 1) == 1 {
                if q_3 == 0 {
                    return RegisterWithArrangement { r: V0 + (rd_21 as Reg), a: ARRANGEMENT4_H, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rd_21 as Reg), a: ARRANGEMENT8_H, cnt: 0 }
                }
            } else if (immh_15 >> 2) == 1 {
                if q_3 == 0 {
                    return RegisterWithArrangement { r: V0 + (rd_21 as Reg), a: ARRANGEMENT2_S, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rd_21 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
                }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_IMMH_Q_SEE_ADVANCED_SIM_DMODIFIEDIMMEDIATE_00_8_B10_16_B11_4_H20_8_H21_2_S40_4_S41_2_D81 => {
            let rd_22 = x & ((1 << 5) - 1)
            let immh_16 = (x >> 19) & ((1 << 4) - 1)
            let q_4 = (x >> 30) & 1
            if immh_16 == 1 {
                if q_4 == 0 {
                    return RegisterWithArrangement { r: V0 + (rd_22 as Reg), a: ARRANGEMENT8_B, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rd_22 as Reg), a: ARRANGEMENT16_B, cnt: 0 }
                }
            } else if (immh_16 >> 1) == 1 {
                if q_4 == 0 {
                    return RegisterWithArrangement { r: V0 + (rd_22 as Reg), a: ARRANGEMENT4_H, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rd_22 as Reg), a: ARRANGEMENT8_H, cnt: 0 }
                }
            } else if (immh_16 >> 2) == 1 {
                if q_4 == 0 {
                    return RegisterWithArrangement { r: V0 + (rd_22 as Reg), a: ARRANGEMENT2_S, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rd_22 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
                }
            } else if (immh_16 >> 3) == 1 {
                if q_4 == 1 {
                    return RegisterWithArrangement { r: V0 + (rd_22 as Reg), a: ARRANGEMENT2_D, cnt: 0 }
                }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_IMMH_SEE_ADVANCED_SIM_DMODIFIEDIMMEDIATE_0_8_H1_4_S2_2_D4 => {
            let rd_23 = x & ((1 << 5) - 1)
            let immh_17 = (x >> 19) & ((1 << 4) - 1)
            if immh_17 == 1 {
                return RegisterWithArrangement { r: V0 + (rd_23 as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if (immh_17 >> 1) == 1 {
                return RegisterWithArrangement { r: V0 + (rd_23 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else if (immh_17 >> 2) == 1 {
                return RegisterWithArrangement { r: V0 + (rd_23 as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_Q2_S0_4_S1 => {
            let rd_24 = x & ((1 << 5) - 1)
            let q_5 = (x >> 30) & 1
            if q_5 == 0 {
                return RegisterWithArrangement { r: V0 + (rd_24 as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else {
                return RegisterWithArrangement { r: V0 + (rd_24 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            }
        }
        ARG_VD_ARRANGEMENT_Q4_H0_8_H1 => {
            let rd_25 = x & ((1 << 5) - 1)
            let q_6 = (x >> 30) & 1
            if q_6 == 0 {
                return RegisterWithArrangement { r: V0 + (rd_25 as Reg), a: ARRANGEMENT4_H, cnt: 0 }
            } else {
                return RegisterWithArrangement { r: V0 + (rd_25 as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            }
        }
        ARG_VD_ARRANGEMENT_Q8_B0_16_B1 => {
            let rd_26 = x & ((1 << 5) - 1)
            let q_7 = (x >> 30) & 1
            if q_7 == 0 {
                return RegisterWithArrangement { r: V0 + (rd_26 as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else {
                return RegisterWithArrangement { r: V0 + (rd_26 as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            }
        }
        ARG_VD_ARRANGEMENT_Q_SZ_2_S00_4_S10_2_D11 => {
            let rd_27 = x & ((1 << 5) - 1)
            let q_8 = (x >> 30) & 1
            let sz_3 = (x >> 22) & 1
            if (sz_3 == 0) and (q_8 == 0) {
                return RegisterWithArrangement { r: V0 + (rd_27 as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if (sz_3 == 0) and (q_8 == 1) {
                return RegisterWithArrangement { r: V0 + (rd_27 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else if (sz_3 == 1) and (q_8 == 1) {
                return RegisterWithArrangement { r: V0 + (rd_27 as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_SIZE_4_S1_2_D2 => {
            let rd_28 = x & ((1 << 5) - 1)
            let size_7 = (x >> 22) & 3
            if size_7 == 1 {
                return RegisterWithArrangement { r: V0 + (rd_28 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else if size_7 == 2 {
                return RegisterWithArrangement { r: V0 + (rd_28 as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_SIZE_8_H0_1_Q3 => {
            let rd_29 = x & ((1 << 5) - 1)
            let size_8 = (x >> 22) & 3
            if size_8 == 0 {
                return RegisterWithArrangement { r: V0 + (rd_29 as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if size_8 == 3 {
                return RegisterWithArrangement { r: V0 + (rd_29 as Reg), a: ARRANGEMENT1_Q, cnt: 0 }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_SIZE_8_H0_4_S1_2_D2 => {
            let rd_30 = x & ((1 << 5) - 1)
            let size_9 = (x >> 22) & 3
            if size_9 == 0 {
                return RegisterWithArrangement { r: V0 + (rd_30 as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if size_9 == 1 {
                return RegisterWithArrangement { r: V0 + (rd_30 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else if size_9 == 2 {
                return RegisterWithArrangement { r: V0 + (rd_30 as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_SIZE_Q4_H00_8_H01_2_S10_4_S11_1_D20_2_D21 => {
            let rd_31 = x & ((1 << 5) - 1)
            let size_10 = (x >> 22) & 3
            let q_9 = (x >> 30) & 1
            if (size_10 == 0) and (q_9 == 0) {
                return RegisterWithArrangement { r: V0 + (rd_31 as Reg), a: ARRANGEMENT4_H, cnt: 0 }
            } else if (size_10 == 0) and (q_9 == 1) {
                return RegisterWithArrangement { r: V0 + (rd_31 as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if (size_10 == 1) and (q_9 == 0) {
                return RegisterWithArrangement { r: V0 + (rd_31 as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if (size_10 == 1) and (q_9 == 1) {
                return RegisterWithArrangement { r: V0 + (rd_31 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else if (size_10 == 2) and (q_9 == 0) {
                return RegisterWithArrangement { r: V0 + (rd_31 as Reg), a: ARRANGEMENT1_D, cnt: 0 }
            } else if (size_10 == 2) and (q_9 == 1) {
                return RegisterWithArrangement { r: V0 + (rd_31 as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_SIZE_Q4_H10_8_H11_2_S20_4_S21 => {
            let rd_32 = x & ((1 << 5) - 1)
            let size_11 = (x >> 22) & 3
            let q_10 = (x >> 30) & 1
            if (size_11 == 1) and (q_10 == 0) {
                return RegisterWithArrangement { r: V0 + (rd_32 as Reg), a: ARRANGEMENT4_H, cnt: 0 }
            } else if (size_11 == 1) and (q_10 == 1) {
                return RegisterWithArrangement { r: V0 + (rd_32 as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if (size_11 == 2) and (q_10 == 0) {
                return RegisterWithArrangement { r: V0 + (rd_32 as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if (size_11 == 2) and (q_10 == 1) {
                return RegisterWithArrangement { r: V0 + (rd_32 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_SIZE_Q8_B00_16_B01 => {
            let rd_33 = x & ((1 << 5) - 1)
            let size_12 = (x >> 22) & 3
            let q_11 = (x >> 30) & 1
            if (size_12 == 0) and (q_11 == 0) {
                return RegisterWithArrangement { r: V0 + (rd_33 as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else if (size_12 == 0) and (q_11 == 1) {
                return RegisterWithArrangement { r: V0 + (rd_33 as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_SIZE_Q8_B00_16_B01_4_H10_8_H11 => {
            let rd_34 = x & ((1 << 5) - 1)
            let size_13 = (x >> 22) & 3
            let q_12 = (x >> 30) & 1
            if (size_13 == 0) and (q_12 == 0) {
                return RegisterWithArrangement { r: V0 + (rd_34 as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else if (size_13 == 0) and (q_12 == 1) {
                return RegisterWithArrangement { r: V0 + (rd_34 as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            } else if (size_13 == 1) and (q_12 == 0) {
                return RegisterWithArrangement { r: V0 + (rd_34 as Reg), a: ARRANGEMENT4_H, cnt: 0 }
            } else if (size_13 == 1) and (q_12 == 1) {
                return RegisterWithArrangement { r: V0 + (rd_34 as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_SIZE_Q8_B00_16_B01_4_H10_8_H11_2_S20_4_S21 => {
            let rd_35 = x & ((1 << 5) - 1)
            let size_14 = (x >> 22) & 3
            let q_13 = (x >> 30) & 1
            if (size_14 == 0) and (q_13 == 0) {
                return RegisterWithArrangement { r: V0 + (rd_35 as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else if (size_14 == 0) and (q_13 == 1) {
                return RegisterWithArrangement { r: V0 + (rd_35 as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            } else if (size_14 == 1) and (q_13 == 0) {
                return RegisterWithArrangement { r: V0 + (rd_35 as Reg), a: ARRANGEMENT4_H, cnt: 0 }
            } else if (size_14 == 1) and (q_13 == 1) {
                return RegisterWithArrangement { r: V0 + (rd_35 as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if (size_14 == 2) and (q_13 == 0) {
                return RegisterWithArrangement { r: V0 + (rd_35 as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if (size_14 == 2) and (q_13 == 1) {
                return RegisterWithArrangement { r: V0 + (rd_35 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_SIZE_Q8_B00_16_B01_4_H10_8_H11_2_S20_4_S21_2_D31 => {
            let rd_36 = x & ((1 << 5) - 1)
            let size_15 = (x >> 22) & 3
            let q_14 = (x >> 30) & 1
            if (size_15 == 0) and (q_14 == 0) {
                return RegisterWithArrangement { r: V0 + (rd_36 as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else if (size_15 == 0) and (q_14 == 1) {
                return RegisterWithArrangement { r: V0 + (rd_36 as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            } else if (size_15 == 1) and (q_14 == 0) {
                return RegisterWithArrangement { r: V0 + (rd_36 as Reg), a: ARRANGEMENT4_H, cnt: 0 }
            } else if (size_15 == 1) and (q_14 == 1) {
                return RegisterWithArrangement { r: V0 + (rd_36 as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if (size_15 == 2) and (q_14 == 0) {
                return RegisterWithArrangement { r: V0 + (rd_36 as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if (size_15 == 2) and (q_14 == 1) {
                return RegisterWithArrangement { r: V0 + (rd_36 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else if (size_15 == 3) and (q_14 == 1) {
                return RegisterWithArrangement { r: V0 + (rd_36 as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_SZ_4_S0_2_D1 => {
            let rd_37 = x & ((1 << 5) - 1)
            let sz_4 = (x >> 22) & 1
            if sz_4 == 0 {
                return RegisterWithArrangement { r: V0 + (rd_37 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else {
                return RegisterWithArrangement { r: V0 + (rd_37 as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
        }
        ARG_VD_ARRANGEMENT_SZ_Q2_S00_4_S01 => {
            let rd_38 = x & ((1 << 5) - 1)
            let sz_5 = (x >> 22) & 1
            let q_15 = (x >> 30) & 1
            if (sz_5 == 0) and (q_15 == 0) {
                return RegisterWithArrangement { r: V0 + (rd_38 as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if (sz_5 == 0) and (q_15 == 1) {
                return RegisterWithArrangement { r: V0 + (rd_38 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_SZ_Q2_S00_4_S01_2_D11 => {
            let rd_39 = x & ((1 << 5) - 1)
            let sz_6 = (x >> 22) & 1
            let q_16 = (x >> 30) & 1
            if (sz_6 == 0) and (q_16 == 0) {
                return RegisterWithArrangement { r: V0 + (rd_39 as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if (sz_6 == 0) and (q_16 == 1) {
                return RegisterWithArrangement { r: V0 + (rd_39 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else if (sz_6 == 1) and (q_16 == 1) {
                return RegisterWithArrangement { r: V0 + (rd_39 as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_SZ_Q2_S10_4_S11 => {
            let rd_40 = x & ((1 << 5) - 1)
            let sz_7 = (x >> 22) & 1
            let q_17 = (x >> 30) & 1
            if (sz_7 == 1) and (q_17 == 0) {
                return RegisterWithArrangement { r: V0 + (rd_40 as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if (sz_7 == 1) and (q_17 == 1) {
                return RegisterWithArrangement { r: V0 + (rd_40 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            }
            return nil
        }
        ARG_VD_ARRANGEMENT_SZ_Q4_H00_8_H01_2_S10_4_S11 => {
            let rd_41 = x & ((1 << 5) - 1)
            let sz_8 = (x >> 22) & 1
            let q_18 = (x >> 30) & 1
            if (sz_8 == 0) and (q_18 == 0) {
                return RegisterWithArrangement { r: V0 + (rd_41 as Reg), a: ARRANGEMENT4_H, cnt: 0 }
            } else if (sz_8 == 0) and (q_18 == 1) {
                return RegisterWithArrangement { r: V0 + (rd_41 as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if (sz_8 == 1) and (q_18 == 0) {
                return RegisterWithArrangement { r: V0 + (rd_41 as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else {
                return RegisterWithArrangement { r: V0 + (rd_41 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            }
        }
        ARG_VM_22_1_S0_D1 => {
            let sz_9 = (x >> 22) & 1
            let rm = (x >> 16) & ((1 << 5) - 1)
            if sz_9 == 0 {
                return S0 + (rm as Reg)
            } else {
                return D0 + (rm as Reg)
            }
        }
        ARG_VM_22_2_B0_H1_S2_D3 => {
            let size_16 = (x >> 22) & ((1 << 2) - 1)
            let rm_1 = (x >> 16) & ((1 << 5) - 1)
            if size_16 == 0 {
                return B0 + (rm_1 as Reg)
            } else if size_16 == 1 {
                return H0 + (rm_1 as Reg)
            } else if size_16 == 2 {
                return S0 + (rm_1 as Reg)
            } else {
                return D0 + (rm_1 as Reg)
            }
        }
        ARG_VM_22_2_D3 => {
            let size_17 = (x >> 22) & ((1 << 2) - 1)
            let rm_2 = (x >> 16) & ((1 << 5) - 1)
            if size_17 == 3 {
                return D0 + (rm_2 as Reg)
            } else {
                return nil
            }
        }
        ARG_VM_22_2_H1_S2 => {
            let size_18 = (x >> 22) & ((1 << 2) - 1)
            let rm_3 = (x >> 16) & ((1 << 5) - 1)
            if size_18 == 1 {
                return H0 + (rm_3 as Reg)
            } else if size_18 == 2 {
                return S0 + (rm_3 as Reg)
            } else {
                return nil
            }
        }
        ARG_VM_ARRANGEMENT_4_S => {
            let rm_4 = (x >> 16) & ((1 << 5) - 1)
            return RegisterWithArrangement { r: V0 + (rm_4 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
        }
        ARG_VM_ARRANGEMENT_Q8_B0_16_B1 => {
            let rm_5 = (x >> 16) & ((1 << 5) - 1)
            let q_19 = (x >> 30) & 1
            if q_19 == 0 {
                return RegisterWithArrangement { r: V0 + (rm_5 as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else {
                return RegisterWithArrangement { r: V0 + (rm_5 as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            }
        }
        ARG_VM_ARRANGEMENT_SIZE_8_H0_4_S1_2_D2 => {
            let rm_6 = (x >> 16) & ((1 << 5) - 1)
            let size_19 = (x >> 22) & 3
            if size_19 == 0 {
                return RegisterWithArrangement { r: V0 + (rm_6 as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if size_19 == 1 {
                return RegisterWithArrangement { r: V0 + (rm_6 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else if size_19 == 2 {
                return RegisterWithArrangement { r: V0 + (rm_6 as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VM_ARRANGEMENT_SIZE_H1_S2_INDEX_SIZE_L_H_M_HLM1_HL2_1 => {
            let mutable a_1: Arrangement = 0
            let mutable index_2: uint32 = 0
            let mutable vm: uint32 = 0
            let rm_7 = (x >> 16) & ((1 << 4) - 1)
            let size_20 = (x >> 22) & 3
            let h = (x >> 11) & 1
            let l = (x >> 21) & 1
            let m = (x >> 20) & 1
            if size_20 == 1 {
                a_1 = ARRANGEMENT_H
                index_2 = (h << 2) | (l << 1) | m
                vm = rm_7
            } else if size_20 == 2 {
                a_1 = ARRANGEMENT_S
                index_2 = (h << 1) | l
                vm = (m << 4) | rm_7
            } else {
                return nil
            }
            return RegisterWithArrangementAndIndex { r: V0 + (vm as Reg), a: a_1, index: (index_2 as uint8), cnt: 0 }
        }
        ARG_VM_ARRANGEMENT_SIZE_Q4_H10_8_H11_2_S20_4_S21 => {
            let rm_8 = (x >> 16) & ((1 << 5) - 1)
            let size_21 = (x >> 22) & 3
            let q_20 = (x >> 30) & 1
            if (size_21 == 1) and (q_20 == 0) {
                return RegisterWithArrangement { r: V0 + (rm_8 as Reg), a: ARRANGEMENT4_H, cnt: 0 }
            } else if (size_21 == 1) and (q_20 == 1) {
                return RegisterWithArrangement { r: V0 + (rm_8 as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if (size_21 == 2) and (q_20 == 0) {
                return RegisterWithArrangement { r: V0 + (rm_8 as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if (size_21 == 2) and (q_20 == 1) {
                return RegisterWithArrangement { r: V0 + (rm_8 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            }
            return nil
        }
        ARG_VM_ARRANGEMENT_SIZE_Q8_B00_16_B01 => {
            let rm_9 = (x >> 16) & ((1 << 5) - 1)
            let size_22 = (x >> 22) & 3
            let q_21 = (x >> 30) & 1
            if (size_22 == 0) and (q_21 == 0) {
                return RegisterWithArrangement { r: V0 + (rm_9 as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else if (size_22 == 0) and (q_21 == 1) {
                return RegisterWithArrangement { r: V0 + (rm_9 as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            }
            return nil
        }
        ARG_VM_ARRANGEMENT_SIZE_Q8_B00_16_B01_1_D30_2_D31 => {
            let rm_10 = (x >> 16) & ((1 << 5) - 1)
            let size_23 = (x >> 22) & 3
            let q_22 = (x >> 30) & 1
            if (size_23 == 0) and (q_22 == 0) {
                return RegisterWithArrangement { r: V0 + (rm_10 as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else if (size_23 == 0) and (q_22 == 1) {
                return RegisterWithArrangement { r: V0 + (rm_10 as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            } else if (size_23 == 3) and (q_22 == 0) {
                return RegisterWithArrangement { r: V0 + (rm_10 as Reg), a: ARRANGEMENT1_D, cnt: 0 }
            } else if (size_23 == 3) and (q_22 == 1) {
                return RegisterWithArrangement { r: V0 + (rm_10 as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VM_ARRANGEMENT_SIZE_Q8_B00_16_B01_4_H10_8_H11_2_S20_4_S21 => {
            let rm_11 = (x >> 16) & ((1 << 5) - 1)
            let size_24 = (x >> 22) & 3
            let q_23 = (x >> 30) & 1
            if (size_24 == 0) and (q_23 == 0) {
                return RegisterWithArrangement { r: V0 + (rm_11 as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else if (size_24 == 0) and (q_23 == 1) {
                return RegisterWithArrangement { r: V0 + (rm_11 as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            } else if (size_24 == 1) and (q_23 == 0) {
                return RegisterWithArrangement { r: V0 + (rm_11 as Reg), a: ARRANGEMENT4_H, cnt: 0 }
            } else if (size_24 == 1) and (q_23 == 1) {
                return RegisterWithArrangement { r: V0 + (rm_11 as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if (size_24 == 2) and (q_23 == 0) {
                return RegisterWithArrangement { r: V0 + (rm_11 as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if (size_24 == 2) and (q_23 == 1) {
                return RegisterWithArrangement { r: V0 + (rm_11 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            }
            return nil
        }
        ARG_VM_ARRANGEMENT_SIZE_Q8_B00_16_B01_4_H10_8_H11_2_S20_4_S21_2_D31 => {
            let rm_12 = (x >> 16) & ((1 << 5) - 1)
            let size_25 = (x >> 22) & 3
            let q_24 = (x >> 30) & 1
            if (size_25 == 0) and (q_24 == 0) {
                return RegisterWithArrangement { r: V0 + (rm_12 as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else if (size_25 == 0) and (q_24 == 1) {
                return RegisterWithArrangement { r: V0 + (rm_12 as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            } else if (size_25 == 1) and (q_24 == 0) {
                return RegisterWithArrangement { r: V0 + (rm_12 as Reg), a: ARRANGEMENT4_H, cnt: 0 }
            } else if (size_25 == 1) and (q_24 == 1) {
                return RegisterWithArrangement { r: V0 + (rm_12 as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if (size_25 == 2) and (q_24 == 0) {
                return RegisterWithArrangement { r: V0 + (rm_12 as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if (size_25 == 2) and (q_24 == 1) {
                return RegisterWithArrangement { r: V0 + (rm_12 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else if (size_25 == 3) and (q_24 == 1) {
                return RegisterWithArrangement { r: V0 + (rm_12 as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VM_ARRANGEMENT_SZ_Q2_S00_4_S01_2_D11 => {
            let rm_13 = (x >> 16) & ((1 << 5) - 1)
            let sz_10 = (x >> 22) & 1
            let q_25 = (x >> 30) & 1
            if (sz_10 == 0) and (q_25 == 0) {
                return RegisterWithArrangement { r: V0 + (rm_13 as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if (sz_10 == 0) and (q_25 == 1) {
                return RegisterWithArrangement { r: V0 + (rm_13 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else if (sz_10 == 1) and (q_25 == 1) {
                return RegisterWithArrangement { r: V0 + (rm_13 as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VM_ARRANGEMENT_SZ_S0_D1_INDEX_SZ_L_H_HL00_H10_1 => {
            let mutable a_2: Arrangement = 0
            let mutable index_3: uint32 = 0
            let rm_14 = (x >> 16) & ((1 << 5) - 1)
            let sz_11 = (x >> 22) & 1
            let h_1 = (x >> 11) & 1
            let l_1 = (x >> 21) & 1
            if sz_11 == 0 {
                a_2 = ARRANGEMENT_S
                index_3 = (h_1 << 1) | l_1
            } else if (sz_11 == 1) and (l_1 == 0) {
                a_2 = ARRANGEMENT_D
                index_3 = h_1
            } else {
                return nil
            }
            return RegisterWithArrangementAndIndex { r: V0 + (rm_14 as Reg), a: a_2, index: (index_3 as uint8), cnt: 0 }
        }
        ARG_VN_19_4_B1_H2_S4_D8 => {
            let immh_18 = (x >> 19) & ((1 << 4) - 1)
            let rn_14 = (x >> 5) & ((1 << 5) - 1)
            if immh_18 == 1 {
                return B0 + (rn_14 as Reg)
            } else if (immh_18 >> 1) == 1 {
                return H0 + (rn_14 as Reg)
            } else if (immh_18 >> 2) == 1 {
                return S0 + (rn_14 as Reg)
            } else if (immh_18 >> 3) == 1 {
                return D0 + (rn_14 as Reg)
            } else {
                return nil
            }
        }
        ARG_VN_19_4_D8 => {
            let immh_19 = (x >> 19) & ((1 << 4) - 1)
            let rn_15 = (x >> 5) & ((1 << 5) - 1)
            if (immh_19 >> 3) == 1 {
                return D0 + (rn_15 as Reg)
            } else {
                return nil
            }
        }
        ARG_VN_19_4_H1_S2_D4 => {
            let immh_20 = (x >> 19) & ((1 << 4) - 1)
            let rn_16 = (x >> 5) & ((1 << 5) - 1)
            if immh_20 == 1 {
                return H0 + (rn_16 as Reg)
            } else if (immh_20 >> 1) == 1 {
                return S0 + (rn_16 as Reg)
            } else if (immh_20 >> 2) == 1 {
                return D0 + (rn_16 as Reg)
            } else {
                return nil
            }
        }
        ARG_VN_19_4_S4_D8 => {
            let immh_21 = (x >> 19) & ((1 << 4) - 1)
            let rn_17 = (x >> 5) & ((1 << 5) - 1)
            if (immh_21 >> 2) == 1 {
                return S0 + (rn_17 as Reg)
            } else if (immh_21 >> 3) == 1 {
                return D0 + (rn_17 as Reg)
            } else {
                return nil
            }
        }
        ARG_VN_1_ARRANGEMENT_16_B => {
            let rn_18 = (x >> 5) & ((1 << 5) - 1)
            return RegisterWithArrangement { r: V0 + (rn_18 as Reg), a: ARRANGEMENT16_B, cnt: 1 }
        }
        ARG_VN_22_1_D1 => {
            let sz_12 = (x >> 22) & 1
            let rn_19 = (x >> 5) & ((1 << 5) - 1)
            if sz_12 == 1 {
                return D0 + (rn_19 as Reg)
            }
            return nil
        }
        ARG_VN_22_1_S0_D1 => {
            let sz_13 = (x >> 22) & 1
            let rn_20 = (x >> 5) & ((1 << 5) - 1)
            if sz_13 == 0 {
                return S0 + (rn_20 as Reg)
            } else {
                return D0 + (rn_20 as Reg)
            }
        }
        ARG_VN_22_2_B0_H1_S2_D3 => {
            let size_26 = (x >> 22) & ((1 << 2) - 1)
            let rn_21 = (x >> 5) & ((1 << 5) - 1)
            if size_26 == 0 {
                return B0 + (rn_21 as Reg)
            } else if size_26 == 1 {
                return H0 + (rn_21 as Reg)
            } else if size_26 == 2 {
                return S0 + (rn_21 as Reg)
            } else {
                return D0 + (rn_21 as Reg)
            }
        }
        ARG_VN_22_2_D3 => {
            let size_27 = (x >> 22) & ((1 << 2) - 1)
            let rn_22 = (x >> 5) & ((1 << 5) - 1)
            if size_27 == 3 {
                return D0 + (rn_22 as Reg)
            } else {
                return nil
            }
        }
        ARG_VN_22_2_H0_S1_D2 => {
            let size_28 = (x >> 22) & ((1 << 2) - 1)
            let rn_23 = (x >> 5) & ((1 << 5) - 1)
            if size_28 == 0 {
                return H0 + (rn_23 as Reg)
            } else if size_28 == 1 {
                return S0 + (rn_23 as Reg)
            } else if size_28 == 2 {
                return D0 + (rn_23 as Reg)
            } else {
                return nil
            }
        }
        ARG_VN_22_2_H1_S2 => {
            let size_29 = (x >> 22) & ((1 << 2) - 1)
            let rn_24 = (x >> 5) & ((1 << 5) - 1)
            if size_29 == 1 {
                return H0 + (rn_24 as Reg)
            } else if size_29 == 2 {
                return S0 + (rn_24 as Reg)
            } else {
                return nil
            }
        }
        ARG_VN_2_ARRANGEMENT_16_B => {
            let rn_25 = (x >> 5) & ((1 << 5) - 1)
            return RegisterWithArrangement { r: V0 + (rn_25 as Reg), a: ARRANGEMENT16_B, cnt: 2 }
        }
        ARG_VN_3_ARRANGEMENT_16_B => {
            let rn_26 = (x >> 5) & ((1 << 5) - 1)
            return RegisterWithArrangement { r: V0 + (rn_26 as Reg), a: ARRANGEMENT16_B, cnt: 3 }
        }
        ARG_VN_4_ARRANGEMENT_16_B => {
            let rn_27 = (x >> 5) & ((1 << 5) - 1)
            return RegisterWithArrangement { r: V0 + (rn_27 as Reg), a: ARRANGEMENT16_B, cnt: 4 }
        }
        ARG_VN_ARRANGEMENT_16_B => {
            let rn_28 = (x >> 5) & ((1 << 5) - 1)
            return RegisterWithArrangement { r: V0 + (rn_28 as Reg), a: ARRANGEMENT16_B, cnt: 0 }
        }
        ARG_VN_ARRANGEMENT_4_S => {
            let rn_29 = (x >> 5) & ((1 << 5) - 1)
            return RegisterWithArrangement { r: V0 + (rn_29 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
        }
        ARG_VN_ARRANGEMENT_D_INDEX_1 => {
            let rn_30 = (x >> 5) & ((1 << 5) - 1)
            return RegisterWithArrangementAndIndex { r: V0 + (rn_30 as Reg), a: ARRANGEMENT_D, index: 1, cnt: 0 }
        }
        ARG_VN_ARRANGEMENT_D_INDEX_IMM5_1 => {
            let rn_31 = (x >> 5) & ((1 << 5) - 1)
            let mutable index_4 = (x >> 20) & 1
            return RegisterWithArrangementAndIndex { r: V0 + (rn_31 as Reg), a: ARRANGEMENT_D, index: (index_4 as uint8), cnt: 0 }
        }
        ARG_VN_ARRANGEMENT_IMM5_B1_H2_INDEX_IMM5_IMM5LT41GT_1_IMM5LT42GT_2_1 => {
            let mutable a_3: Arrangement = 0
            let mutable index_5: uint32 = 0
            let rn_32 = (x >> 5) & ((1 << 5) - 1)
            let imm5_5 = (x >> 16) & ((1 << 5) - 1)
            if (imm5_5 & 1) == 1 {
                a_3 = ARRANGEMENT_B
                index_5 = imm5_5 >> 1
            } else if (imm5_5 & 2) == 2 {
                a_3 = ARRANGEMENT_H
                index_5 = imm5_5 >> 2
            } else {
                return nil
            }
            return RegisterWithArrangementAndIndex { r: V0 + (rn_32 as Reg), a: a_3, index: (index_5 as uint8), cnt: 0 }
        }
        ARG_VN_ARRANGEMENT_IMM5_B1_H2_S4_D8_INDEX_IMM5_IMM4_IMM4LT30GT_1_IMM4LT31GT_2_IMM4LT32GT_4_IMM4LT3GT_8_1 => {
            let mutable a_4: Arrangement = 0
            let mutable index_6: uint32 = 0
            let rn_33 = (x >> 5) & ((1 << 5) - 1)
            let imm5_6 = (x >> 16) & ((1 << 5) - 1)
            let imm4_1 = (x >> 11) & ((1 << 4) - 1)
            if (imm5_6 & 1) == 1 {
                a_4 = ARRANGEMENT_B
                index_6 = imm4_1
            } else if (imm5_6 & 2) == 2 {
                a_4 = ARRANGEMENT_H
                index_6 = imm4_1 >> 1
            } else if (imm5_6 & 4) == 4 {
                a_4 = ARRANGEMENT_S
                index_6 = imm4_1 >> 2
            } else if (imm5_6 & 8) == 8 {
                a_4 = ARRANGEMENT_D
                index_6 = imm4_1 >> 3
            } else {
                return nil
            }
            return RegisterWithArrangementAndIndex { r: V0 + (rn_33 as Reg), a: a_4, index: (index_6 as uint8), cnt: 0 }
        }
        ARG_VN_ARRANGEMENT_IMM5_B1_H2_S4_D8_INDEX_IMM5_IMM5LT41GT_1_IMM5LT42GT_2_IMM5LT43GT_4_IMM5LT4GT_8_1 => {
            let mutable a_5: Arrangement = 0
            let mutable index_7: uint32 = 0
            let rn_34 = (x >> 5) & ((1 << 5) - 1)
            let imm5_7 = (x >> 16) & ((1 << 5) - 1)
            if (imm5_7 & 1) == 1 {
                a_5 = ARRANGEMENT_B
                index_7 = imm5_7 >> 1
            } else if (imm5_7 & 2) == 2 {
                a_5 = ARRANGEMENT_H
                index_7 = imm5_7 >> 2
            } else if (imm5_7 & 4) == 4 {
                a_5 = ARRANGEMENT_S
                index_7 = imm5_7 >> 3
            } else if (imm5_7 & 8) == 8 {
                a_5 = ARRANGEMENT_D
                index_7 = imm5_7 >> 4
            } else {
                return nil
            }
            return RegisterWithArrangementAndIndex { r: V0 + (rn_34 as Reg), a: a_5, index: (index_7 as uint8), cnt: 0 }
        }
        ARG_VN_ARRANGEMENT_IMM5_B1_H2_S4_INDEX_IMM5_IMM5LT41GT_1_IMM5LT42GT_2_IMM5LT43GT_4_1 => {
            let mutable a_6: Arrangement = 0
            let mutable index_8: uint32 = 0
            let rn_35 = (x >> 5) & ((1 << 5) - 1)
            let imm5_8 = (x >> 16) & ((1 << 5) - 1)
            if (imm5_8 & 1) == 1 {
                a_6 = ARRANGEMENT_B
                index_8 = imm5_8 >> 1
            } else if (imm5_8 & 2) == 2 {
                a_6 = ARRANGEMENT_H
                index_8 = imm5_8 >> 2
            } else if (imm5_8 & 4) == 4 {
                a_6 = ARRANGEMENT_S
                index_8 = imm5_8 >> 3
            } else {
                return nil
            }
            return RegisterWithArrangementAndIndex { r: V0 + (rn_35 as Reg), a: a_6, index: (index_8 as uint8), cnt: 0 }
        }
        ARG_VN_ARRANGEMENT_IMM5_D8_INDEX_IMM5_1 => {
            let mutable a_7: Arrangement = 0
            let mutable index_9: uint32 = 0
            let rn_36 = (x >> 5) & ((1 << 5) - 1)
            let imm5_9 = (x >> 16) & ((1 << 5) - 1)
            if (imm5_9 & 15) == 8 {
                a_7 = ARRANGEMENT_D
                index_9 = imm5_9 >> 4
            } else {
                return nil
            }
            return RegisterWithArrangementAndIndex { r: V0 + (rn_36 as Reg), a: a_7, index: (index_9 as uint8), cnt: 0 }
        }
        ARG_VN_ARRANGEMENT_IMMH_Q_SEE_ADVANCED_SIM_DMODIFIEDIMMEDIATE_00_2_S40_4_S41_2_D81 => {
            let rn_37 = (x >> 5) & ((1 << 5) - 1)
            let immh_22 = (x >> 19) & ((1 << 4) - 1)
            let q_26 = (x >> 30) & 1
            if (immh_22 >> 2) == 1 {
                if q_26 == 0 {
                    return RegisterWithArrangement { r: V0 + (rn_37 as Reg), a: ARRANGEMENT2_S, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rn_37 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
                }
            } else if (immh_22 >> 3) == 1 {
                if q_26 == 1 {
                    return RegisterWithArrangement { r: V0 + (rn_37 as Reg), a: ARRANGEMENT2_D, cnt: 0 }
                }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_IMMH_Q_SEE_ADVANCED_SIM_DMODIFIEDIMMEDIATE_00_8_B10_16_B11_4_H20_8_H21_2_S40_4_S41 => {
            let rn_38 = (x >> 5) & ((1 << 5) - 1)
            let immh_23 = (x >> 19) & ((1 << 4) - 1)
            let q_27 = (x >> 30) & 1
            if immh_23 == 1 {
                if q_27 == 0 {
                    return RegisterWithArrangement { r: V0 + (rn_38 as Reg), a: ARRANGEMENT8_B, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rn_38 as Reg), a: ARRANGEMENT16_B, cnt: 0 }
                }
            } else if (immh_23 >> 1) == 1 {
                if q_27 == 0 {
                    return RegisterWithArrangement { r: V0 + (rn_38 as Reg), a: ARRANGEMENT4_H, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rn_38 as Reg), a: ARRANGEMENT8_H, cnt: 0 }
                }
            } else if (immh_23 >> 2) == 1 {
                if q_27 == 0 {
                    return RegisterWithArrangement { r: V0 + (rn_38 as Reg), a: ARRANGEMENT2_S, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rn_38 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
                }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_IMMH_Q_SEE_ADVANCED_SIM_DMODIFIEDIMMEDIATE_00_8_B10_16_B11_4_H20_8_H21_2_S40_4_S41_2_D81 => {
            let rn_39 = (x >> 5) & ((1 << 5) - 1)
            let immh_24 = (x >> 19) & ((1 << 4) - 1)
            let q_28 = (x >> 30) & 1
            if immh_24 == 1 {
                if q_28 == 0 {
                    return RegisterWithArrangement { r: V0 + (rn_39 as Reg), a: ARRANGEMENT8_B, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rn_39 as Reg), a: ARRANGEMENT16_B, cnt: 0 }
                }
            } else if (immh_24 >> 1) == 1 {
                if q_28 == 0 {
                    return RegisterWithArrangement { r: V0 + (rn_39 as Reg), a: ARRANGEMENT4_H, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rn_39 as Reg), a: ARRANGEMENT8_H, cnt: 0 }
                }
            } else if (immh_24 >> 2) == 1 {
                if q_28 == 0 {
                    return RegisterWithArrangement { r: V0 + (rn_39 as Reg), a: ARRANGEMENT2_S, cnt: 0 }
                } else {
                    return RegisterWithArrangement { r: V0 + (rn_39 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
                }
            } else if (immh_24 >> 3) == 1 {
                if q_28 == 1 {
                    return RegisterWithArrangement { r: V0 + (rn_39 as Reg), a: ARRANGEMENT2_D, cnt: 0 }
                }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_IMMH_SEE_ADVANCED_SIM_DMODIFIEDIMMEDIATE_0_8_H1_4_S2_2_D4 => {
            let rn_40 = (x >> 5) & ((1 << 5) - 1)
            let immh_25 = (x >> 19) & ((1 << 4) - 1)
            if immh_25 == 1 {
                return RegisterWithArrangement { r: V0 + (rn_40 as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if (immh_25 >> 1) == 1 {
                return RegisterWithArrangement { r: V0 + (rn_40 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else if (immh_25 >> 2) == 1 {
                return RegisterWithArrangement { r: V0 + (rn_40 as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_Q8_B0_16_B1 => {
            let rn_41 = (x >> 5) & ((1 << 5) - 1)
            let q_29 = (x >> 30) & 1
            if q_29 == 0 {
                return RegisterWithArrangement { r: V0 + (rn_41 as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else {
                return RegisterWithArrangement { r: V0 + (rn_41 as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            }
        }
        ARG_VN_ARRANGEMENT_Q_SZ_2_S00_4_S10_2_D11 => {
            let rn_42 = (x >> 5) & ((1 << 5) - 1)
            let q_30 = (x >> 30) & 1
            let sz_14 = (x >> 22) & 1
            if (sz_14 == 0) and (q_30 == 0) {
                return RegisterWithArrangement { r: V0 + (rn_42 as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if (sz_14 == 0) and (q_30 == 1) {
                return RegisterWithArrangement { r: V0 + (rn_42 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else if (sz_14 == 1) and (q_30 == 1) {
                return RegisterWithArrangement { r: V0 + (rn_42 as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_Q_SZ_4_S10 => {
            let rn_43 = (x >> 5) & ((1 << 5) - 1)
            let q_31 = (x >> 30) & 1
            let sz_15 = (x >> 22) & 1
            if (sz_15 == 0) and (q_31 == 1) {
                return RegisterWithArrangement { r: V0 + (rn_43 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_S_INDEX_IMM5_IMM5LT41GT_1_IMM5LT42GT_2_IMM5LT43GT_4_1 => {
            let mutable index_10: uint32 = 0
            let rn_44 = (x >> 5) & ((1 << 5) - 1)
            let imm5_10 = (x >> 16) & ((1 << 5) - 1)
            index_10 = imm5_10 >> 3
            return RegisterWithArrangementAndIndex { r: V0 + (rn_44 as Reg), a: ARRANGEMENT_S, index: (index_10 as uint8), cnt: 0 }
        }
        ARG_VN_ARRANGEMENT_SIZE_2_D3 => {
            let rn_45 = (x >> 5) & ((1 << 5) - 1)
            let size_30 = (x >> 22) & 3
            if size_30 == 3 {
                return RegisterWithArrangement { r: V0 + (rn_45 as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_SIZE_8_H0_4_S1_2_D2 => {
            let rn_46 = (x >> 5) & ((1 << 5) - 1)
            let size_31 = (x >> 22) & 3
            if size_31 == 0 {
                return RegisterWithArrangement { r: V0 + (rn_46 as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if size_31 == 1 {
                return RegisterWithArrangement { r: V0 + (rn_46 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else if size_31 == 2 {
                return RegisterWithArrangement { r: V0 + (rn_46 as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_SIZE_Q4_H10_8_H11_2_S20_4_S21 => {
            let rn_47 = (x >> 5) & ((1 << 5) - 1)
            let size_32 = (x >> 22) & 3
            let q_32 = (x >> 30) & 1
            if (size_32 == 1) and (q_32 == 0) {
                return RegisterWithArrangement { r: V0 + (rn_47 as Reg), a: ARRANGEMENT4_H, cnt: 0 }
            } else if (size_32 == 1) and (q_32 == 1) {
                return RegisterWithArrangement { r: V0 + (rn_47 as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if (size_32 == 2) and (q_32 == 0) {
                return RegisterWithArrangement { r: V0 + (rn_47 as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if (size_32 == 2) and (q_32 == 1) {
                return RegisterWithArrangement { r: V0 + (rn_47 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_SIZE_Q8_B00_16_B01 => {
            let rn_48 = (x >> 5) & ((1 << 5) - 1)
            let size_33 = (x >> 22) & 3
            let q_33 = (x >> 30) & 1
            if (size_33 == 0) and (q_33 == 0) {
                return RegisterWithArrangement { r: V0 + (rn_48 as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else if (size_33 == 0) and (q_33 == 1) {
                return RegisterWithArrangement { r: V0 + (rn_48 as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_SIZE_Q8_B00_16_B01_1_D30_2_D31 => {
            let rn_49 = (x >> 5) & ((1 << 5) - 1)
            let size_34 = (x >> 22) & 3
            let q_34 = (x >> 30) & 1
            if (size_34 == 0) and (q_34 == 0) {
                return RegisterWithArrangement { r: V0 + (rn_49 as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else if (size_34 == 0) and (q_34 == 1) {
                return RegisterWithArrangement { r: V0 + (rn_49 as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            } else if (size_34 == 3) and (q_34 == 0) {
                return RegisterWithArrangement { r: V0 + (rn_49 as Reg), a: ARRANGEMENT1_D, cnt: 0 }
            } else if (size_34 == 3) and (q_34 == 1) {
                return RegisterWithArrangement { r: V0 + (rn_49 as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_SIZE_Q8_B00_16_B01_4_H10_8_H11 => {
            let rn_50 = (x >> 5) & ((1 << 5) - 1)
            let size_35 = (x >> 22) & 3
            let q_35 = (x >> 30) & 1
            if (size_35 == 0) and (q_35 == 0) {
                return RegisterWithArrangement { r: V0 + (rn_50 as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else if (size_35 == 0) and (q_35 == 1) {
                return RegisterWithArrangement { r: V0 + (rn_50 as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            } else if (size_35 == 1) and (q_35 == 0) {
                return RegisterWithArrangement { r: V0 + (rn_50 as Reg), a: ARRANGEMENT4_H, cnt: 0 }
            } else if (size_35 == 1) and (q_35 == 1) {
                return RegisterWithArrangement { r: V0 + (rn_50 as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_SIZE_Q8_B00_16_B01_4_H10_8_H11_2_S20_4_S21 => {
            let rn_51 = (x >> 5) & ((1 << 5) - 1)
            let size_36 = (x >> 22) & 3
            let q_36 = (x >> 30) & 1
            if (size_36 == 0) and (q_36 == 0) {
                return RegisterWithArrangement { r: V0 + (rn_51 as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else if (size_36 == 0) and (q_36 == 1) {
                return RegisterWithArrangement { r: V0 + (rn_51 as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            } else if (size_36 == 1) and (q_36 == 0) {
                return RegisterWithArrangement { r: V0 + (rn_51 as Reg), a: ARRANGEMENT4_H, cnt: 0 }
            } else if (size_36 == 1) and (q_36 == 1) {
                return RegisterWithArrangement { r: V0 + (rn_51 as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if (size_36 == 2) and (q_36 == 0) {
                return RegisterWithArrangement { r: V0 + (rn_51 as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if (size_36 == 2) and (q_36 == 1) {
                return RegisterWithArrangement { r: V0 + (rn_51 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_SIZE_Q8_B00_16_B01_4_H10_8_H11_2_S20_4_S21_2_D31 => {
            let rn_52 = (x >> 5) & ((1 << 5) - 1)
            let size_37 = (x >> 22) & 3
            let q_37 = (x >> 30) & 1
            if (size_37 == 0) and (q_37 == 0) {
                return RegisterWithArrangement { r: V0 + (rn_52 as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else if (size_37 == 0) and (q_37 == 1) {
                return RegisterWithArrangement { r: V0 + (rn_52 as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            } else if (size_37 == 1) and (q_37 == 0) {
                return RegisterWithArrangement { r: V0 + (rn_52 as Reg), a: ARRANGEMENT4_H, cnt: 0 }
            } else if (size_37 == 1) and (q_37 == 1) {
                return RegisterWithArrangement { r: V0 + (rn_52 as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if (size_37 == 2) and (q_37 == 0) {
                return RegisterWithArrangement { r: V0 + (rn_52 as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if (size_37 == 2) and (q_37 == 1) {
                return RegisterWithArrangement { r: V0 + (rn_52 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else if (size_37 == 3) and (q_37 == 1) {
                return RegisterWithArrangement { r: V0 + (rn_52 as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_SIZE_Q8_B00_16_B01_4_H10_8_H11_4_S21 => {
            let rn_53 = (x >> 5) & ((1 << 5) - 1)
            let size_38 = (x >> 22) & 3
            let q_38 = (x >> 30) & 1
            if (size_38 == 0) and (q_38 == 0) {
                return RegisterWithArrangement { r: V0 + (rn_53 as Reg), a: ARRANGEMENT8_B, cnt: 0 }
            } else if (size_38 == 0) and (q_38 == 1) {
                return RegisterWithArrangement { r: V0 + (rn_53 as Reg), a: ARRANGEMENT16_B, cnt: 0 }
            } else if (size_38 == 1) and (q_38 == 0) {
                return RegisterWithArrangement { r: V0 + (rn_53 as Reg), a: ARRANGEMENT4_H, cnt: 0 }
            } else if (size_38 == 1) and (q_38 == 1) {
                return RegisterWithArrangement { r: V0 + (rn_53 as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if (size_38 == 2) and (q_38 == 1) {
                return RegisterWithArrangement { r: V0 + (rn_53 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_SZ_2_D1 => {
            let rn_54 = (x >> 5) & ((1 << 5) - 1)
            let sz_16 = (x >> 22) & 1
            if sz_16 == 1 {
                return RegisterWithArrangement { r: V0 + (rn_54 as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_SZ_2_S0_2_D1 => {
            let rn_55 = (x >> 5) & ((1 << 5) - 1)
            let sz_17 = (x >> 22) & 1
            if sz_17 == 0 {
                return RegisterWithArrangement { r: V0 + (rn_55 as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else {
                return RegisterWithArrangement { r: V0 + (rn_55 as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
        }
        ARG_VN_ARRANGEMENT_SZ_4_S0_2_D1 => {
            let rn_56 = (x >> 5) & ((1 << 5) - 1)
            let sz_18 = (x >> 22) & 1
            if sz_18 == 0 {
                return RegisterWithArrangement { r: V0 + (rn_56 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else {
                return RegisterWithArrangement { r: V0 + (rn_56 as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
        }
        ARG_VN_ARRANGEMENT_SZ_Q2_S00_4_S01 => {
            let rn_57 = (x >> 5) & ((1 << 5) - 1)
            let sz_19 = (x >> 22) & 1
            let q_39 = (x >> 30) & 1
            if (sz_19 == 0) and (q_39 == 0) {
                return RegisterWithArrangement { r: V0 + (rn_57 as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if (sz_19 == 0) and (q_39 == 1) {
                return RegisterWithArrangement { r: V0 + (rn_57 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_SZ_Q2_S00_4_S01_2_D11 => {
            let rn_58 = (x >> 5) & ((1 << 5) - 1)
            let sz_20 = (x >> 22) & 1
            let q_40 = (x >> 30) & 1
            if (sz_20 == 0) and (q_40 == 0) {
                return RegisterWithArrangement { r: V0 + (rn_58 as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else if (sz_20 == 0) and (q_40 == 1) {
                return RegisterWithArrangement { r: V0 + (rn_58 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            } else if (sz_20 == 1) and (q_40 == 1) {
                return RegisterWithArrangement { r: V0 + (rn_58 as Reg), a: ARRANGEMENT2_D, cnt: 0 }
            }
            return nil
        }
        ARG_VN_ARRANGEMENT_SZ_Q4_H00_8_H01_2_S10_4_S11 => {
            let rn_59 = (x >> 5) & ((1 << 5) - 1)
            let sz_21 = (x >> 22) & 1
            let q_41 = (x >> 30) & 1
            if (sz_21 == 0) and (q_41 == 0) {
                return RegisterWithArrangement { r: V0 + (rn_59 as Reg), a: ARRANGEMENT4_H, cnt: 0 }
            } else if (sz_21 == 0) and (q_41 == 1) {
                return RegisterWithArrangement { r: V0 + (rn_59 as Reg), a: ARRANGEMENT8_H, cnt: 0 }
            } else if (sz_21 == 1) and (q_41 == 0) {
                return RegisterWithArrangement { r: V0 + (rn_59 as Reg), a: ARRANGEMENT2_S, cnt: 0 }
            } else {
                return RegisterWithArrangement { r: V0 + (rn_59 as Reg), a: ARRANGEMENT4_S, cnt: 0 }
            }
        }
        ARG_VT_1_ARRANGEMENT_B_INDEX_Q_S_SIZE_1 => {
            let rt_2 = x & ((1 << 5) - 1)
            let q_42 = (x >> 30) & 1
            let s_2 = (x >> 12) & 1
            let size_39 = (x >> 10) & 3
            let mutable index_11 = (q_42 << 3) | (s_2 << 2) | (size_39)
            return RegisterWithArrangementAndIndex { r: V0 + (rt_2 as Reg), a: ARRANGEMENT_B, index: (index_11 as uint8), cnt: 1 }
        }
        ARG_VT_1_ARRANGEMENT_D_INDEX_Q1 => {
            let rt_3 = x & ((1 << 5) - 1)
            let mutable index_12 = (x >> 30) & 1
            return RegisterWithArrangementAndIndex { r: V0 + (rt_3 as Reg), a: ARRANGEMENT_D, index: (index_12 as uint8), cnt: 1 }
        }
        ARG_VT_1_ARRANGEMENT_H_INDEX_Q_S_SIZE_1 => {
            let rt_4 = x & ((1 << 5) - 1)
            let q_43 = (x >> 30) & 1
            let s_3 = (x >> 12) & 1
            let size_40 = (x >> 11) & 1
            let mutable index_13 = (q_43 << 2) | (s_3 << 1) | (size_40)
            return RegisterWithArrangementAndIndex { r: V0 + (rt_4 as Reg), a: ARRANGEMENT_H, index: (index_13 as uint8), cnt: 1 }
        }
        ARG_VT_1_ARRANGEMENT_S_INDEX_Q_S1 => {
            let rt_5 = x & ((1 << 5) - 1)
            let q_44 = (x >> 30) & 1
            let s_4 = (x >> 12) & 1
            let mutable index_14 = (q_44 << 1) | s_4
            return RegisterWithArrangementAndIndex { r: V0 + (rt_5 as Reg), a: ARRANGEMENT_S, index: (index_14 as uint8), cnt: 1 }
        }
        ARG_VT_1_ARRANGEMENT_SIZE_Q8_B00_16_B01_4_H10_8_H11_2_S20_4_S21_1_D30_2_D31 => {
            let rt_6 = x & ((1 << 5) - 1)
            let q_45 = (x >> 30) & 1
            let size_41 = (x >> 10) & 3
            if (size_41 == 0) and (q_45 == 0) {
                return RegisterWithArrangement { r: V0 + (rt_6 as Reg), a: ARRANGEMENT8_B, cnt: 1 }
            } else if (size_41 == 0) and (q_45 == 1) {
                return RegisterWithArrangement { r: V0 + (rt_6 as Reg), a: ARRANGEMENT16_B, cnt: 1 }
            } else if (size_41 == 1) and (q_45 == 0) {
                return RegisterWithArrangement { r: V0 + (rt_6 as Reg), a: ARRANGEMENT4_H, cnt: 1 }
            } else if (size_41 == 1) and (q_45 == 1) {
                return RegisterWithArrangement { r: V0 + (rt_6 as Reg), a: ARRANGEMENT8_H, cnt: 1 }
            } else if (size_41 == 2) and (q_45 == 0) {
                return RegisterWithArrangement { r: V0 + (rt_6 as Reg), a: ARRANGEMENT2_S, cnt: 1 }
            } else if (size_41 == 2) and (q_45 == 1) {
                return RegisterWithArrangement { r: V0 + (rt_6 as Reg), a: ARRANGEMENT4_S, cnt: 1 }
            } else if (size_41 == 3) and (q_45 == 0) {
                return RegisterWithArrangement { r: V0 + (rt_6 as Reg), a: ARRANGEMENT1_D, cnt: 1 }
            } else {
                return RegisterWithArrangement { r: V0 + (rt_6 as Reg), a: ARRANGEMENT2_D, cnt: 1 }
            }
        }
        ARG_VT_2_ARRANGEMENT_B_INDEX_Q_S_SIZE_1 => {
            let rt_7 = x & ((1 << 5) - 1)
            let q_46 = (x >> 30) & 1
            let s_5 = (x >> 12) & 1
            let size_42 = (x >> 10) & 3
            let mutable index_15 = (q_46 << 3) | (s_5 << 2) | (size_42)
            return RegisterWithArrangementAndIndex { r: V0 + (rt_7 as Reg), a: ARRANGEMENT_B, index: (index_15 as uint8), cnt: 2 }
        }
        ARG_VT_2_ARRANGEMENT_D_INDEX_Q1 => {
            let rt_8 = x & ((1 << 5) - 1)
            let mutable index_16 = (x >> 30) & 1
            return RegisterWithArrangementAndIndex { r: V0 + (rt_8 as Reg), a: ARRANGEMENT_D, index: (index_16 as uint8), cnt: 2 }
        }
        ARG_VT_2_ARRANGEMENT_H_INDEX_Q_S_SIZE_1 => {
            let rt_9 = x & ((1 << 5) - 1)
            let q_47 = (x >> 30) & 1
            let s_6 = (x >> 12) & 1
            let size_43 = (x >> 11) & 1
            let mutable index_17 = (q_47 << 2) | (s_6 << 1) | (size_43)
            return RegisterWithArrangementAndIndex { r: V0 + (rt_9 as Reg), a: ARRANGEMENT_H, index: (index_17 as uint8), cnt: 2 }
        }
        ARG_VT_2_ARRANGEMENT_S_INDEX_Q_S1 => {
            let rt_10 = x & ((1 << 5) - 1)
            let q_48 = (x >> 30) & 1
            let s_7 = (x >> 12) & 1
            let mutable index_18 = (q_48 << 1) | s_7
            return RegisterWithArrangementAndIndex { r: V0 + (rt_10 as Reg), a: ARRANGEMENT_S, index: (index_18 as uint8), cnt: 2 }
        }
        ARG_VT_2_ARRANGEMENT_SIZE_Q8_B00_16_B01_4_H10_8_H11_2_S20_4_S21_1_D30_2_D31 => {
            let rt_11 = x & ((1 << 5) - 1)
            let q_49 = (x >> 30) & 1
            let size_44 = (x >> 10) & 3
            if (size_44 == 0) and (q_49 == 0) {
                return RegisterWithArrangement { r: V0 + (rt_11 as Reg), a: ARRANGEMENT8_B, cnt: 2 }
            } else if (size_44 == 0) and (q_49 == 1) {
                return RegisterWithArrangement { r: V0 + (rt_11 as Reg), a: ARRANGEMENT16_B, cnt: 2 }
            } else if (size_44 == 1) and (q_49 == 0) {
                return RegisterWithArrangement { r: V0 + (rt_11 as Reg), a: ARRANGEMENT4_H, cnt: 2 }
            } else if (size_44 == 1) and (q_49 == 1) {
                return RegisterWithArrangement { r: V0 + (rt_11 as Reg), a: ARRANGEMENT8_H, cnt: 2 }
            } else if (size_44 == 2) and (q_49 == 0) {
                return RegisterWithArrangement { r: V0 + (rt_11 as Reg), a: ARRANGEMENT2_S, cnt: 2 }
            } else if (size_44 == 2) and (q_49 == 1) {
                return RegisterWithArrangement { r: V0 + (rt_11 as Reg), a: ARRANGEMENT4_S, cnt: 2 }
            } else if (size_44 == 3) and (q_49 == 0) {
                return RegisterWithArrangement { r: V0 + (rt_11 as Reg), a: ARRANGEMENT1_D, cnt: 2 }
            } else {
                return RegisterWithArrangement { r: V0 + (rt_11 as Reg), a: ARRANGEMENT2_D, cnt: 2 }
            }
        }
        ARG_VT_2_ARRANGEMENT_SIZE_Q8_B00_16_B01_4_H10_8_H11_2_S20_4_S21_2_D31 => {
            let rt_12 = x & ((1 << 5) - 1)
            let q_50 = (x >> 30) & 1
            let size_45 = (x >> 10) & 3
            if (size_45 == 0) and (q_50 == 0) {
                return RegisterWithArrangement { r: V0 + (rt_12 as Reg), a: ARRANGEMENT8_B, cnt: 2 }
            } else if (size_45 == 0) and (q_50 == 1) {
                return RegisterWithArrangement { r: V0 + (rt_12 as Reg), a: ARRANGEMENT16_B, cnt: 2 }
            } else if (size_45 == 1) and (q_50 == 0) {
                return RegisterWithArrangement { r: V0 + (rt_12 as Reg), a: ARRANGEMENT4_H, cnt: 2 }
            } else if (size_45 == 1) and (q_50 == 1) {
                return RegisterWithArrangement { r: V0 + (rt_12 as Reg), a: ARRANGEMENT8_H, cnt: 2 }
            } else if (size_45 == 2) and (q_50 == 0) {
                return RegisterWithArrangement { r: V0 + (rt_12 as Reg), a: ARRANGEMENT2_S, cnt: 2 }
            } else if (size_45 == 2) and (q_50 == 1) {
                return RegisterWithArrangement { r: V0 + (rt_12 as Reg), a: ARRANGEMENT4_S, cnt: 2 }
            } else if (size_45 == 3) and (q_50 == 1) {
                return RegisterWithArrangement { r: V0 + (rt_12 as Reg), a: ARRANGEMENT2_D, cnt: 2 }
            }
            return nil
        }
        ARG_VT_3_ARRANGEMENT_B_INDEX_Q_S_SIZE_1 => {
            let rt_13 = x & ((1 << 5) - 1)
            let q_51 = (x >> 30) & 1
            let s_8 = (x >> 12) & 1
            let size_46 = (x >> 10) & 3
            let mutable index_19 = (q_51 << 3) | (s_8 << 2) | (size_46)
            return RegisterWithArrangementAndIndex { r: V0 + (rt_13 as Reg), a: ARRANGEMENT_B, index: (index_19 as uint8), cnt: 3 }
        }
        ARG_VT_3_ARRANGEMENT_D_INDEX_Q1 => {
            let rt_14 = x & ((1 << 5) - 1)
            let mutable index_20 = (x >> 30) & 1
            return RegisterWithArrangementAndIndex { r: V0 + (rt_14 as Reg), a: ARRANGEMENT_D, index: (index_20 as uint8), cnt: 3 }
        }
        ARG_VT_3_ARRANGEMENT_H_INDEX_Q_S_SIZE_1 => {
            let rt_15 = x & ((1 << 5) - 1)
            let q_52 = (x >> 30) & 1
            let s_9 = (x >> 12) & 1
            let size_47 = (x >> 11) & 1
            let mutable index_21 = (q_52 << 2) | (s_9 << 1) | (size_47)
            return RegisterWithArrangementAndIndex { r: V0 + (rt_15 as Reg), a: ARRANGEMENT_H, index: (index_21 as uint8), cnt: 3 }
        }
        ARG_VT_3_ARRANGEMENT_S_INDEX_Q_S1 => {
            let rt_16 = x & ((1 << 5) - 1)
            let q_53 = (x >> 30) & 1
            let s_10 = (x >> 12) & 1
            let mutable index_22 = (q_53 << 1) | s_10
            return RegisterWithArrangementAndIndex { r: V0 + (rt_16 as Reg), a: ARRANGEMENT_S, index: (index_22 as uint8), cnt: 3 }
        }
        ARG_VT_3_ARRANGEMENT_SIZE_Q8_B00_16_B01_4_H10_8_H11_2_S20_4_S21_1_D30_2_D31 => {
            let rt_17 = x & ((1 << 5) - 1)
            let q_54 = (x >> 30) & 1
            let size_48 = (x >> 10) & 3
            if (size_48 == 0) and (q_54 == 0) {
                return RegisterWithArrangement { r: V0 + (rt_17 as Reg), a: ARRANGEMENT8_B, cnt: 3 }
            } else if (size_48 == 0) and (q_54 == 1) {
                return RegisterWithArrangement { r: V0 + (rt_17 as Reg), a: ARRANGEMENT16_B, cnt: 3 }
            } else if (size_48 == 1) and (q_54 == 0) {
                return RegisterWithArrangement { r: V0 + (rt_17 as Reg), a: ARRANGEMENT4_H, cnt: 3 }
            } else if (size_48 == 1) and (q_54 == 1) {
                return RegisterWithArrangement { r: V0 + (rt_17 as Reg), a: ARRANGEMENT8_H, cnt: 3 }
            } else if (size_48 == 2) and (q_54 == 0) {
                return RegisterWithArrangement { r: V0 + (rt_17 as Reg), a: ARRANGEMENT2_S, cnt: 3 }
            } else if (size_48 == 2) and (q_54 == 1) {
                return RegisterWithArrangement { r: V0 + (rt_17 as Reg), a: ARRANGEMENT4_S, cnt: 3 }
            } else if (size_48 == 3) and (q_54 == 0) {
                return RegisterWithArrangement { r: V0 + (rt_17 as Reg), a: ARRANGEMENT1_D, cnt: 3 }
            } else {
                return RegisterWithArrangement { r: V0 + (rt_17 as Reg), a: ARRANGEMENT2_D, cnt: 3 }
            }
        }
        ARG_VT_3_ARRANGEMENT_SIZE_Q8_B00_16_B01_4_H10_8_H11_2_S20_4_S21_2_D31 => {
            let rt_18 = x & ((1 << 5) - 1)
            let q_55 = (x >> 30) & 1
            let size_49 = (x >> 10) & 3
            if (size_49 == 0) and (q_55 == 0) {
                return RegisterWithArrangement { r: V0 + (rt_18 as Reg), a: ARRANGEMENT8_B, cnt: 3 }
            } else if (size_49 == 0) and (q_55 == 1) {
                return RegisterWithArrangement { r: V0 + (rt_18 as Reg), a: ARRANGEMENT16_B, cnt: 3 }
            } else if (size_49 == 1) and (q_55 == 0) {
                return RegisterWithArrangement { r: V0 + (rt_18 as Reg), a: ARRANGEMENT4_H, cnt: 3 }
            } else if (size_49 == 1) and (q_55 == 1) {
                return RegisterWithArrangement { r: V0 + (rt_18 as Reg), a: ARRANGEMENT8_H, cnt: 3 }
            } else if (size_49 == 2) and (q_55 == 0) {
                return RegisterWithArrangement { r: V0 + (rt_18 as Reg), a: ARRANGEMENT2_S, cnt: 3 }
            } else if (size_49 == 2) and (q_55 == 1) {
                return RegisterWithArrangement { r: V0 + (rt_18 as Reg), a: ARRANGEMENT4_S, cnt: 3 }
            } else if (size_49 == 3) and (q_55 == 1) {
                return RegisterWithArrangement { r: V0 + (rt_18 as Reg), a: ARRANGEMENT2_D, cnt: 3 }
            }
            return nil
        }
        ARG_VT_4_ARRANGEMENT_B_INDEX_Q_S_SIZE_1 => {
            let rt_19 = x & ((1 << 5) - 1)
            let q_56 = (x >> 30) & 1
            let s_11 = (x >> 12) & 1
            let size_50 = (x >> 10) & 3
            let mutable index_23 = (q_56 << 3) | (s_11 << 2) | (size_50)
            return RegisterWithArrangementAndIndex { r: V0 + (rt_19 as Reg), a: ARRANGEMENT_B, index: (index_23 as uint8), cnt: 4 }
        }
        ARG_VT_4_ARRANGEMENT_D_INDEX_Q1 => {
            let rt_20 = x & ((1 << 5) - 1)
            let mutable index_24 = (x >> 30) & 1
            return RegisterWithArrangementAndIndex { r: V0 + (rt_20 as Reg), a: ARRANGEMENT_D, index: (index_24 as uint8), cnt: 4 }
        }
        ARG_VT_4_ARRANGEMENT_H_INDEX_Q_S_SIZE_1 => {
            let rt_21 = x & ((1 << 5) - 1)
            let q_57 = (x >> 30) & 1
            let s_12 = (x >> 12) & 1
            let size_51 = (x >> 11) & 1
            let mutable index_25 = (q_57 << 2) | (s_12 << 1) | (size_51)
            return RegisterWithArrangementAndIndex { r: V0 + (rt_21 as Reg), a: ARRANGEMENT_H, index: (index_25 as uint8), cnt: 4 }
        }
        ARG_VT_4_ARRANGEMENT_S_INDEX_Q_S1 => {
            let rt_22 = x & ((1 << 5) - 1)
            let q_58 = (x >> 30) & 1
            let s_13 = (x >> 12) & 1
            let mutable index_26 = (q_58 << 1) | s_13
            return RegisterWithArrangementAndIndex { r: V0 + (rt_22 as Reg), a: ARRANGEMENT_S, index: (index_26 as uint8), cnt: 4 }
        }
        ARG_VT_4_ARRANGEMENT_SIZE_Q8_B00_16_B01_4_H10_8_H11_2_S20_4_S21_1_D30_2_D31 => {
            let rt_23 = x & ((1 << 5) - 1)
            let q_59 = (x >> 30) & 1
            let size_52 = (x >> 10) & 3
            if (size_52 == 0) and (q_59 == 0) {
                return RegisterWithArrangement { r: V0 + (rt_23 as Reg), a: ARRANGEMENT8_B, cnt: 4 }
            } else if (size_52 == 0) and (q_59 == 1) {
                return RegisterWithArrangement { r: V0 + (rt_23 as Reg), a: ARRANGEMENT16_B, cnt: 4 }
            } else if (size_52 == 1) and (q_59 == 0) {
                return RegisterWithArrangement { r: V0 + (rt_23 as Reg), a: ARRANGEMENT4_H, cnt: 4 }
            } else if (size_52 == 1) and (q_59 == 1) {
                return RegisterWithArrangement { r: V0 + (rt_23 as Reg), a: ARRANGEMENT8_H, cnt: 4 }
            } else if (size_52 == 2) and (q_59 == 0) {
                return RegisterWithArrangement { r: V0 + (rt_23 as Reg), a: ARRANGEMENT2_S, cnt: 4 }
            } else if (size_52 == 2) and (q_59 == 1) {
                return RegisterWithArrangement { r: V0 + (rt_23 as Reg), a: ARRANGEMENT4_S, cnt: 4 }
            } else if (size_52 == 3) and (q_59 == 0) {
                return RegisterWithArrangement { r: V0 + (rt_23 as Reg), a: ARRANGEMENT1_D, cnt: 4 }
            } else {
                return RegisterWithArrangement { r: V0 + (rt_23 as Reg), a: ARRANGEMENT2_D, cnt: 4 }
            }
        }
        ARG_VT_4_ARRANGEMENT_SIZE_Q8_B00_16_B01_4_H10_8_H11_2_S20_4_S21_2_D31 => {
            let rt_24 = x & ((1 << 5) - 1)
            let q_60 = (x >> 30) & 1
            let size_53 = (x >> 10) & 3
            if (size_53 == 0) and (q_60 == 0) {
                return RegisterWithArrangement { r: V0 + (rt_24 as Reg), a: ARRANGEMENT8_B, cnt: 4 }
            } else if (size_53 == 0) and (q_60 == 1) {
                return RegisterWithArrangement { r: V0 + (rt_24 as Reg), a: ARRANGEMENT16_B, cnt: 4 }
            } else if (size_53 == 1) and (q_60 == 0) {
                return RegisterWithArrangement { r: V0 + (rt_24 as Reg), a: ARRANGEMENT4_H, cnt: 4 }
            } else if (size_53 == 1) and (q_60 == 1) {
                return RegisterWithArrangement { r: V0 + (rt_24 as Reg), a: ARRANGEMENT8_H, cnt: 4 }
            } else if (size_53 == 2) and (q_60 == 0) {
                return RegisterWithArrangement { r: V0 + (rt_24 as Reg), a: ARRANGEMENT2_S, cnt: 4 }
            } else if (size_53 == 2) and (q_60 == 1) {
                return RegisterWithArrangement { r: V0 + (rt_24 as Reg), a: ARRANGEMENT4_S, cnt: 4 }
            } else if (size_53 == 3) and (q_60 == 1) {
                return RegisterWithArrangement { r: V0 + (rt_24 as Reg), a: ARRANGEMENT2_D, cnt: 4 }
            }
            return nil
        }
        ARG_XNS_MEM_EXTEND_M_UXTW2_LSL3_SXTW6_SXTX7_0_0_4_1 => {
            return handle_mem_extend(x, 4, false)
        }
        ARG_XNS_MEM_OFFSET => {
            let rn_60 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            return MemImmediate { base: rn_60, mode: ADDR_OFFSET, imm: 0 }
        }
        ARG_XNS_MEM_OPTIONAL_IMM12_16_UNSIGNED => {
            let rn_61 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm12_5 = (x >> 10) & ((1 << 12) - 1)
            return MemImmediate { base: rn_61, mode: ADDR_OFFSET, imm: ((imm12_5 << 4) as int32) }
        }
        ARG_XNS_MEM_OPTIONAL_IMM7_16_SIGNED => {
            let rn_62 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm7_6 = (x >> 15) & ((1 << 7) - 1)
            return MemImmediate { base: rn_62, mode: ADDR_OFFSET, imm: ((((imm7_6 << 4) as int32)) << 21) >> 21 }
        }
        ARG_XNS_MEM_POST_FIXEDIMM_1 => {
            let rn_63 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            return MemImmediate { base: rn_63, mode: ADDR_POST_INDEX, imm: 1 }
        }
        ARG_XNS_MEM_POST_FIXEDIMM_12 => {
            let rn_64 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            return MemImmediate { base: rn_64, mode: ADDR_POST_INDEX, imm: 12 }
        }
        ARG_XNS_MEM_POST_FIXEDIMM_16 => {
            let rn_65 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            return MemImmediate { base: rn_65, mode: ADDR_POST_INDEX, imm: 16 }
        }
        ARG_XNS_MEM_POST_FIXEDIMM_2 => {
            let rn_66 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            return MemImmediate { base: rn_66, mode: ADDR_POST_INDEX, imm: 2 }
        }
        ARG_XNS_MEM_POST_FIXEDIMM_24 => {
            let rn_67 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            return MemImmediate { base: rn_67, mode: ADDR_POST_INDEX, imm: 24 }
        }
        ARG_XNS_MEM_POST_FIXEDIMM_3 => {
            let rn_68 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            return MemImmediate { base: rn_68, mode: ADDR_POST_INDEX, imm: 3 }
        }
        ARG_XNS_MEM_POST_FIXEDIMM_32 => {
            let rn_69 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            return MemImmediate { base: rn_69, mode: ADDR_POST_INDEX, imm: 32 }
        }
        ARG_XNS_MEM_POST_FIXEDIMM_4 => {
            let rn_70 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            return MemImmediate { base: rn_70, mode: ADDR_POST_INDEX, imm: 4 }
        }
        ARG_XNS_MEM_POST_FIXEDIMM_6 => {
            let rn_71 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            return MemImmediate { base: rn_71, mode: ADDR_POST_INDEX, imm: 6 }
        }
        ARG_XNS_MEM_POST_FIXEDIMM_8 => {
            let rn_72 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            return MemImmediate { base: rn_72, mode: ADDR_POST_INDEX, imm: 8 }
        }
        ARG_XNS_MEM_POST_IMM7_16_SIGNED => {
            let rn_73 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm7_7 = (x >> 15) & ((1 << 7) - 1)
            return MemImmediate { base: rn_73, mode: ADDR_POST_INDEX, imm: ((((imm7_7 << 4) as int32)) << 21) >> 21 }
        }
        ARG_XNS_MEM_POST_Q16_0_32_1 => {
            let rn_74 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let q_61 = (x >> 30) & 1
            return MemImmediate { base: rn_74, mode: ADDR_POST_INDEX, imm: (((q_61 + 1) * 16) as int32) }
        }
        ARG_XNS_MEM_POST_Q24_0_48_1 => {
            let rn_75 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let q_62 = (x >> 30) & 1
            return MemImmediate { base: rn_75, mode: ADDR_POST_INDEX, imm: (((q_62 + 1) * 24) as int32) }
        }
        ARG_XNS_MEM_POST_Q32_0_64_1 => {
            let rn_76 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let q_63 = (x >> 30) & 1
            return MemImmediate { base: rn_76, mode: ADDR_POST_INDEX, imm: (((q_63 + 1) * 32) as int32) }
        }
        ARG_XNS_MEM_POST_Q8_0_16_1 => {
            let rn_77 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let q_64 = (x >> 30) & 1
            return MemImmediate { base: rn_77, mode: ADDR_POST_INDEX, imm: (((q_64 + 1) * 8) as int32) }
        }
        ARG_XNS_MEM_POST_SIZE_1_0_2_1_4_2_8_3 => {
            let rn_78 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let size_54 = (x >> 10) & 3
            return MemImmediate { base: rn_78, mode: ADDR_POST_INDEX, imm: ((1 << size_54) as int32) }
        }
        ARG_XNS_MEM_POST_SIZE_2_0_4_1_8_2_16_3 => {
            let rn_79 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let size_55 = (x >> 10) & 3
            return MemImmediate { base: rn_79, mode: ADDR_POST_INDEX, imm: ((2 << size_55) as int32) }
        }
        ARG_XNS_MEM_POST_SIZE_3_0_6_1_12_2_24_3 => {
            let rn_80 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let size_56 = (x >> 10) & 3
            return MemImmediate { base: rn_80, mode: ADDR_POST_INDEX, imm: ((3 << size_56) as int32) }
        }
        ARG_XNS_MEM_POST_SIZE_4_0_8_1_16_2_32_3 => {
            let rn_81 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let size_57 = (x >> 10) & 3
            return MemImmediate { base: rn_81, mode: ADDR_POST_INDEX, imm: ((4 << size_57) as int32) }
        }
        ARG_XNS_MEM_POST_XM => {
            let rn_82 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let rm_15 = (x >> 16) & ((1 << 5) - 1)
            return MemImmediate { base: rn_82, mode: ADDR_POST_REG, imm: (rm_15 as int32) }
        }
        ARG_XNS_MEM_WB_IMM7_16_SIGNED => {
            let rn_83 = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
            let imm7_8 = (x >> 15) & ((1 << 7) - 1)
            return MemImmediate { base: rn_83, mode: ADDR_PRE_INDEX, imm: ((((imm7_8 << 4) as int32)) << 21) >> 21 }
        }
    }
}

function handle_extended_register(x: uint32, has_width: boolean) -> Arg {
    let s = (x >> 29) & 1
    let rm = (x >> 16) & ((1 << 5) - 1)
    let option = (x >> 13) & ((1 << 3) - 1)
    let imm3 = (x >> 10) & ((1 << 3) - 1)
    let rn = (x >> 5) & ((1 << 5) - 1)
    let rd = x & ((1 << 5) - 1)
    let is_32bit = not has_width
    let mutable rea: RegExtshiftAmount = RegExtshiftAmount {}
    if has_width {
        if (option & 0x3) != 0x3 {
            rea.reg = W0 + (rm as Reg)
        } else {
            rea.reg = X0 + (rm as Reg)
        }
    } else {
        rea.reg = W0 + (rm as Reg)
    }
    when option is {
        0 => {
            rea.ext_shift = UXTB_1
        }
        1 => {
            rea.ext_shift = UXTH_1
        }
        2 => {
            if is_32bit and ((rn == 31) or ((s == 0) and (rd == 31))) {
                if imm3 != 0 {
                    rea.ext_shift = LSL_1
                } else {
                    rea.ext_shift = (0 as ExtShift)
                }
            } else {
                rea.ext_shift = UXTW
            }
        }
        3 => {
            if not is_32bit and ((rn == 31) or ((s == 0) and (rd == 31))) {
                if imm3 != 0 {
                    rea.ext_shift = LSL_1
                } else {
                    rea.ext_shift = (0 as ExtShift)
                }
            } else {
                rea.ext_shift = UXTX
            }
        }
        4 => {
            rea.ext_shift = SXTB_1
        }
        5 => {
            rea.ext_shift = SXTH_1
        }
        6 => {
            rea.ext_shift = SXTW_1
        }
        7 => {
            rea.ext_shift = SXTX
        }
    }
    rea.show_zero = false
    rea.amount = (imm3 as uint8)
    return rea
}

function handle_immediate_shifted_register(x: uint32, max_1: uint8, is_w: boolean, has_ror: boolean) -> Arg {
    let mutable rsa: RegExtshiftAmount = RegExtshiftAmount {}
    if is_w {
        rsa.reg = W0 + (((x >> 16) & ((1 << 5) - 1)) as Reg)
    } else {
        rsa.reg = X0 + (((x >> 16) & ((1 << 5) - 1)) as Reg)
    }
    when (x >> 22) & 0x3 is {
        0 => {
            rsa.ext_shift = LSL_1
        }
        1 => {
            rsa.ext_shift = LSR_1
        }
        2 => {
            rsa.ext_shift = ASR_1
        }
        3 => {
            if has_ror {
                rsa.ext_shift = ROR_1
            } else {
                return nil
            }
        }
    }
    rsa.show_zero = true
    rsa.amount = (((x >> 10) & ((1 << 6) - 1)) as uint8)
    if (rsa.amount == 0) and (rsa.ext_shift == LSL_1) {
        rsa.ext_shift = (0 as ExtShift)
    } else if rsa.amount > max_1 {
        return nil
    }
    return rsa
}

function handle_mem_extend(x: uint32, mult: uint8, absent: boolean) -> Arg {
    let mutable extend: ExtShift = 0
    let mutable rm: Reg = 0
    let option = (x >> 13) & ((1 << 3) - 1)
    let rn = (X0 as RegSP) + (((x >> 5) & ((1 << 5) - 1)) as RegSP)
    if (option & 1) != 0 {
        rm = (X0 as Reg) + (((x >> 16) & ((1 << 5) - 1)) as Reg)
    } else {
        rm = (W0 as Reg) + (((x >> 16) & ((1 << 5) - 1)) as Reg)
    }
    when option is {
        _ => {
            return nil
        }
        2 => {
            extend = UXTW
        }
        3 => {
            extend = LSL_1
        }
        6 => {
            extend = SXTW_1
        }
        7 => {
            extend = SXTX
        }
    }
    let amount = ((((x >> 12) & 1) as uint8)) * mult
    return MemExtend { base: rn, index: rm, extend: extend, amount: amount, shift_must_be_zero: absent }
}

function handle_bitmasks(x: uint32, datasize: uint8) -> Arg {
    let mutable length: uint8 = 0
    let mutable levels: uint8 = 0
    let mutable esize: uint8 = 0
    let mutable i: uint8 = 0
    let mutable welem: uint64 = 0
    let mutable wmask: uint64 = 0
    let n = (x >> 22) & 1
    let imms = (((x >> 10) & ((1 << 6) - 1)) as uint8)
    let immr = (((x >> 16) & ((1 << 6) - 1)) as uint8)
    if n != 0 {
        length = 6
    } else if (imms & 32) == 0 {
        length = 5
    } else if (imms & 16) == 0 {
        length = 4
    } else if (imms & 8) == 0 {
        length = 3
    } else if (imms & 4) == 0 {
        length = 2
    } else if (imms & 2) == 0 {
        length = 1
    } else {
        return nil
    }
    levels = (1 << length) - 1
    let s = imms & levels
    let r = immr & levels
    esize = 1 << length
    if esize > datasize {
        return nil
    }
    welem = (1 << (s + 1)) - 1
    let mutable ror = (welem >> r) | (welem << (esize - r))
    ror &= ((1 << esize) - 1)
    wmask = 0
    {
        i = 0
        while i < datasize {
            wmask = (wmask << esize) | ror
            i += esize
        }
    }
    return Imm64 { imm: wmask, decimal: false }
}
