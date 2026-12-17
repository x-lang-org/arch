// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module riscv64asm

import encoding.binary
import errors

type ArgTypeList = [ArgType; 6]

// An instFormat describes the format of an instruction encoding.
struct InstFormat {
    mask: uint32,
    value: uint32,
    op: Op,
    args: ArgTypeList,
}

let err_short = errors::new("truncated instruction")
let err_unknown = errors::new("unknown instruction")

let mutable decoder_cover: [boolean]

function init() {
    decoder_cover = ([boolean])::with_length(inst_formats.length())
}

// Decode decodes the 4 bytes in src as a single instruction.
export function decode(src: [byte]) -> (Inst, Error) {
    let mutable length = src.length()
    if length < 2 {
        return (Inst {}, err_short)
    }
    let mutable x: uint32 = 0
    if (src[0] & 3) == 3 {
        if length < 4 {
            return (Inst {}, err_short)
        }
        length = 4
        x = binary::little_endian.uint32(src)
    } else {
        length = 2
        x = (binary::little_endian.uint16(src) as uint32)
    }
    label 'search:
    for (i, f) in inst_formats {
        if (x & f.mask) != f.value {
            continue
        }
        if not valid_encoding(f.op, x) {
            continue 'search
        }
        let mutable args: Args = ([Arg; 6])::zero()
        let mutable k = 0
        for aop in f.args {
            if aop == 0 {
                break
            }
            let arg = decode_arg(aop, x, i)
            if arg == nil {
                if aop == ARG_VM {
                    continue
                }
                if f.op != C_NOP {
                    continue 'search
                }
            }
            args[k] = arg
            k += 1
        }
        if length == 2 {
            args = convert_compressed_ins(&f, args)
        }
        decoder_cover[i] = true
        let inst = Inst { op: f.op, args: args, enc: x, len: length }
        return (inst, nil)
    }
    return (Inst {}, err_unknown)
}

// decodeArg decodes the arg described by aop from the instruction bits x.
// It returns nil if x cannot be decoded according to aop.
function decode_arg(aop: ArgType, x: uint32, index: integer) -> Arg {
    when aop is {
        ARG_RD => {
            return X0 + (((x >> 7) & ((1 << 5) - 1)) as Reg)
        }
        ARG_RS1 => {
            return X0 + (((x >> 15) & ((1 << 5) - 1)) as Reg)
        }
        ARG_RS2 => {
            return X0 + (((x >> 20) & ((1 << 5) - 1)) as Reg)
        }
        ARG_RS3 => {
            return X0 + (((x >> 27) & ((1 << 5) - 1)) as Reg)
        }
        ARG_FD => {
            return F0 + (((x >> 7) & ((1 << 5) - 1)) as Reg)
        }
        ARG_FS1 => {
            return F0 + (((x >> 15) & ((1 << 5) - 1)) as Reg)
        }
        ARG_FS2 => {
            return F0 + (((x >> 20) & ((1 << 5) - 1)) as Reg)
        }
        ARG_FS3 => {
            return F0 + (((x >> 27) & ((1 << 5) - 1)) as Reg)
        }
        ARG_VD => {
            return V0 + (((x >> 7) & ((1 << 5) - 1)) as Reg)
        }
        ARG_VM => {
            if (x & (1 << 25)) == 0 {
                return V0
            } else {
                return nil
            }
        }
        ARG_VS1 => {
            return V0 + (((x >> 15) & ((1 << 5) - 1)) as Reg)
        }
        ARG_VS2 => {
            return V0 + (((x >> 20) & ((1 << 5) - 1)) as Reg)
        }
        ARG_VS3 => {
            return V0 + (((x >> 7) & ((1 << 5) - 1)) as Reg)
        }
        ARG_RS1_PTR => {
            return RegPtr { reg: X0 + (((x >> 15) & ((1 << 5) - 1)) as Reg) }
        }
        ARG_RS1_MEM => {
            let mutable imm = x >> 20
            if (imm >> ((12 - 1) as uint32)) == 1 {
                imm |= 0xfffff << 12
            }
            return RegOffset { ofs_reg: X0 + (((x >> 15) & ((1 << 5) - 1)) as Reg), ofs: Simm { imm: (imm as int32), decimal: true, width: 12 } }
        }
        ARG_RS1_STORE => {
            let mutable imm_1 = ((x << 20) >> 27) | ((x >> 25) << 5)
            if (imm_1 >> ((12 - 1) as uint32)) == 1 {
                imm_1 |= 0xfffff << 12
            }
            return RegOffset { ofs_reg: X0 + (((x >> 15) & ((1 << 5) - 1)) as Reg), ofs: Simm { imm: (imm_1 as int32), decimal: true, width: 12 } }
        }
        ARG_PRED => {
            let mutable imm_2 = (x << 4) >> 28
            return ((imm_2 as uint8) as MemOrder)
        }
        ARG_SUCC => {
            let mutable imm_3 = (x << 8) >> 28
            return ((imm_3 as uint8) as MemOrder)
        }
        ARG_CSR => {
            let mutable imm_4 = x >> 20
            return (imm_4 as CSR)
        }
        ARG_ZIMM => {
            let mutable imm_5 = (x << 12) >> 27
            return Uimm { imm: imm_5, decimal: true }
        }
        ARG_SHAMT5 => {
            let mutable imm_6 = (x << 7) >> 27
            return Uimm { imm: imm_6, decimal: false }
        }
        ARG_SHAMT6 => {
            let mutable imm_7 = (x << 6) >> 26
            return Uimm { imm: imm_7, decimal: false }
        }
        ARG_IMM12 => {
            let mutable imm_8 = x >> 20
            if (imm_8 >> ((12 - 1) as uint32)) == 1 {
                imm_8 |= 0xfffff << 12
            }
            return Simm { imm: (imm_8 as int32), decimal: true, width: 12 }
        }
        ARG_IMM20 => {
            let mutable imm_9 = x >> 12
            return Uimm { imm: imm_9, decimal: false }
        }
        ARG_JIMM20 => {
            let mutable imm_10 = ((x >> 31) << 20) | (((x << 1) >> 22) << 1) | (((x << 11) >> 31) << 11) | (((x << 12) >> 24) << 12)
            if (imm_10 >> ((21 - 1) as uint32)) == 1 {
                imm_10 |= 0x7ff << 21
            }
            return Simm { imm: (imm_10 as int32), decimal: true, width: 21 }
        }
        ARG_SIMM12 => {
            let mutable imm_11 = ((x << 20) >> 27) | ((x >> 25) << 5)
            if (imm_11 >> ((12 - 1) as uint32)) == 1 {
                imm_11 |= 0xfffff << 12
            }
            return Simm { imm: (imm_11 as int32), decimal: true, width: 12 }
        }
        ARG_BIMM12 => {
            let mutable imm_12 = (((x << 20) >> 28) << 1) | (((x << 1) >> 26) << 5) | (((x << 24) >> 31) << 11) | ((x >> 31) << 12)
            if (imm_12 >> ((13 - 1) as uint32)) == 1 {
                imm_12 |= 0x7ffff << 13
            }
            return Simm { imm: (imm_12 as int32), decimal: true, width: 13 }
        }
        ARG_SIMM5 => {
            let mutable imm_13 = (x << 12) >> 27
            if (imm_13 >> ((5 - 1) as uint32)) == 1 {
                imm_13 |= 0x7ffffff << 5
            }
            return Simm { imm: (imm_13 as int32), decimal: true, width: 5 }
        }
        ARG_ZIMM5 => {
            let mutable imm_14 = (x << 12) >> 27
            return Uimm { imm: imm_14, decimal: true }
        }
        ARG_VTYPE_ZIMM10 => {
            let mutable imm_15 = (x << 2) >> 22
            return (imm_15 as VType)
        }
        ARG_VTYPE_ZIMM11 => {
            let mutable imm_16 = (x << 1) >> 21
            return (imm_16 as VType)
        }
        ARG_RD_P | ARG_RS2_P => {
            return X8 + (((x >> 2) & ((1 << 3) - 1)) as Reg)
        }
        ARG_FD_P | ARG_FS2_P => {
            return F8 + (((x >> 2) & ((1 << 3) - 1)) as Reg)
        }
        ARG_RS1_P | ARG_RD_RS1_P => {
            return X8 + (((x >> 7) & ((1 << 3) - 1)) as Reg)
        }
        ARG_RD_N0 | ARG_RS1_N0 | ARG_RD_RS1_N0 | ARG_C_RS1_N0 => {
            if (X0 + (((x >> 7) & ((1 << 5) - 1)) as Reg)) == X0 {
                return nil
            }
            return X0 + (((x >> 7) & ((1 << 5) - 1)) as Reg)
        }
        ARG_C_RS2_N0 => {
            if (X0 + (((x >> 2) & ((1 << 5) - 1)) as Reg)) == X0 {
                return nil
            }
            return X0 + (((x >> 2) & ((1 << 5) - 1)) as Reg)
        }
        ARG_C_FS2 => {
            return F0 + (((x >> 2) & ((1 << 5) - 1)) as Reg)
        }
        ARG_C_RS2 => {
            return X0 + (((x >> 2) & ((1 << 5) - 1)) as Reg)
        }
        ARG_RD_N2 => {
            if ((X0 + (((x >> 7) & ((1 << 5) - 1)) as Reg)) == X0) or ((X0 + (((x >> 7) & ((1 << 5) - 1)) as Reg)) == X2) {
                return nil
            }
            return X0 + (((x >> 7) & ((1 << 5) - 1)) as Reg)
        }
        ARG_C_IMM6 => {
            let mutable imm_17 = ((x << 25) >> 27) | (((x << 19) >> 31) << 5)
            if (imm_17 >> ((6 - 1) as uint32)) == 1 {
                imm_17 |= 0x3ffffff << 6
            }
            return Simm { imm: (imm_17 as int32), decimal: true, width: 6 }
        }
        ARG_C_NZIMM6 => {
            let mutable imm_18 = ((x << 25) >> 27) | (((x << 19) >> 31) << 5)
            if (imm_18 >> ((6 - 1) as uint32)) == 1 {
                imm_18 |= 0x3ffffff << 6
            }
            if (imm_18 as int32) == 0 {
                return nil
            }
            return Simm { imm: (imm_18 as int32), decimal: true, width: 6 }
        }
        ARG_C_NZUIMM6 => {
            let mutable imm_19 = ((x << 25) >> 27) | (((x << 19) >> 31) << 5)
            if (imm_19 as int32) == 0 {
                return nil
            }
            return Uimm { imm: imm_19, decimal: false }
        }
        ARG_C_UIMM7 => {
            let mutable imm_20 = (((x << 26) >> 31) << 6) | (((x << 25) >> 31) << 2) | (((x << 19) >> 29) << 3)
            return Uimm { imm: imm_20, decimal: false }
        }
        ARG_C_UIMM8 => {
            let mutable imm_21 = (((x << 25) >> 30) << 6) | (((x << 19) >> 29) << 3)
            return Uimm { imm: imm_21, decimal: false }
        }
        ARG_C_UIMM8SP_S => {
            let mutable imm_22 = (((x << 23) >> 30) << 6) | (((x << 19) >> 28) << 2)
            return Uimm { imm: imm_22, decimal: false }
        }
        ARG_C_UIMM8SP => {
            let mutable imm_23 = (((x << 25) >> 29) << 2) | (((x << 19) >> 31) << 5) | (((x << 28) >> 30) << 6)
            return Uimm { imm: imm_23, decimal: false }
        }
        ARG_C_UIMM9SP_S => {
            let mutable imm_24 = (((x << 22) >> 29) << 6) | (((x << 19) >> 29) << 3)
            return Uimm { imm: imm_24, decimal: false }
        }
        ARG_C_UIMM9SP => {
            let mutable imm_25 = (((x << 25) >> 30) << 3) | (((x << 19) >> 31) << 5) | (((x << 27) >> 29) << 6)
            return Uimm { imm: imm_25, decimal: false }
        }
        ARG_C_BIMM9 => {
            let mutable imm_26 = (((x << 29) >> 31) << 5) | (((x << 27) >> 30) << 1) | (((x << 25) >> 30) << 6) | (((x << 19) >> 31) << 8) | (((x << 20) >> 30) << 3)
            if (imm_26 >> ((9 - 1) as uint32)) == 1 {
                imm_26 |= 0x7fffff << 9
            }
            return Simm { imm: (imm_26 as int32), decimal: true, width: 9 }
        }
        ARG_C_NZIMM10 => {
            let mutable imm_27 = (((x << 29) >> 31) << 5) | (((x << 27) >> 30) << 7) | (((x << 26) >> 31) << 6) | (((x << 25) >> 31) << 4) | (((x << 19) >> 31) << 9)
            if (imm_27 >> ((10 - 1) as uint32)) == 1 {
                imm_27 |= 0x3fffff << 10
            }
            if (imm_27 as int32) == 0 {
                return nil
            }
            return Simm { imm: (imm_27 as int32), decimal: true, width: 10 }
        }
        ARG_C_NZUIMM10 => {
            let mutable imm_28 = (((x << 26) >> 31) << 3) | (((x << 25) >> 31) << 2) | (((x << 21) >> 28) << 6) | (((x << 19) >> 30) << 4)
            if (imm_28 as int32) == 0 {
                return nil
            }
            return Uimm { imm: imm_28, decimal: false }
        }
        ARG_C_IMM12 => {
            let mutable imm_29 = (((x << 29) >> 31) << 5) | (((x << 26) >> 29) << 1) | (((x << 25) >> 31) << 7) | (((x << 24) >> 31) << 6) | (((x << 23) >> 31) << 10) | (((x << 21) >> 30) << 8) | (((x << 20) >> 31) << 4) | (((x << 19) >> 31) << 11)
            if (imm_29 >> ((12 - 1) as uint32)) == 1 {
                imm_29 |= 0xfffff << 12
            }
            return Simm { imm: (imm_29 as int32), decimal: true, width: 12 }
        }
        ARG_C_NZIMM18 => {
            let mutable imm_30 = (((x << 25) >> 27) << 12) | (((x << 19) >> 31) << 17)
            if (imm_30 >> ((18 - 1) as uint32)) == 1 {
                imm_30 |= 0x3fff << 18
            }
            if (imm_30 as int32) == 0 {
                return nil
            }
            return Simm { imm: (imm_30 as int32), decimal: true, width: 18 }
        }
        _ => {
            return nil
        }
    }
}

// convertCompressedIns rewrites the RVC Instruction to regular Instructions
function convert_compressed_ins(mutable f: &InstFormat, args: Args) -> Args {
    let mutable newargs: Args = ([Arg; 6])::zero()
    when f.op is {
        C_ADDI4_SPN => {
            f.op = ADDI
            newargs[0] = args[0]
            newargs[1] = (X2 as Reg)
            newargs[2] = Simm { imm: (assert_as<Uimm>(args[1]).imm as int32), decimal: true, width: 12 }
        }
        C_LW => {
            f.op = LW
            newargs[0] = args[0]
            newargs[1] = RegOffset { ofs_reg: assert_as<Reg>(args[1]), ofs: Simm { imm: (assert_as<Uimm>(args[2]).imm as int32), decimal: true, width: 12 } }
        }
        C_SW => {
            f.op = SW
            newargs[0] = args[1]
            newargs[1] = RegOffset { ofs_reg: assert_as<Reg>(args[0]), ofs: Simm { imm: (assert_as<Uimm>(args[2]).imm as int32), decimal: true, width: 12 } }
        }
        C_NOP => {
            f.op = ADDI
            newargs[0] = X0
            newargs[1] = X0
            newargs[2] = Simm { imm: 0, decimal: true, width: 12 }
        }
        C_ADDI => {
            f.op = ADDI
            newargs[0] = args[0]
            newargs[1] = args[0]
            newargs[2] = Simm { imm: assert_as<Simm>(args[1]).imm, decimal: true, width: 12 }
        }
        C_LI => {
            f.op = ADDI
            newargs[0] = args[0]
            newargs[1] = (X0 as Reg)
            newargs[2] = Simm { imm: assert_as<Simm>(args[1]).imm, decimal: true, width: 12 }
        }
        C_ADDI16_SP => {
            f.op = ADDI
            newargs[0] = (X2 as Reg)
            newargs[1] = (X2 as Reg)
            newargs[2] = Simm { imm: assert_as<Simm>(args[0]).imm, decimal: true, width: 12 }
        }
        C_LUI => {
            f.op = LUI
            newargs[0] = args[0]
            newargs[1] = Uimm { imm: ((assert_as<Simm>(args[1]).imm >> 12) as uint32), decimal: false }
        }
        C_ANDI => {
            f.op = ANDI
            newargs[0] = args[0]
            newargs[1] = args[0]
            newargs[2] = Simm { imm: assert_as<Simm>(args[1]).imm, decimal: true, width: 12 }
        }
        C_SUB => {
            f.op = SUB
            newargs[0] = args[0]
            newargs[1] = args[0]
            newargs[2] = args[1]
        }
        C_XOR => {
            f.op = XOR
            newargs[0] = args[0]
            newargs[1] = args[0]
            newargs[2] = args[1]
        }
        C_OR => {
            f.op = OR
            newargs[0] = args[0]
            newargs[1] = args[0]
            newargs[2] = args[1]
        }
        C_AND => {
            f.op = AND
            newargs[0] = args[0]
            newargs[1] = args[0]
            newargs[2] = args[1]
        }
        C_J => {
            f.op = JAL
            newargs[0] = (X0 as Reg)
            newargs[1] = Simm { imm: assert_as<Simm>(args[0]).imm, decimal: true, width: 21 }
        }
        C_BEQZ => {
            f.op = BEQ
            newargs[0] = args[0]
            newargs[1] = (X0 as Reg)
            newargs[2] = Simm { imm: assert_as<Simm>(args[1]).imm, decimal: true, width: 13 }
        }
        C_BNEZ => {
            f.op = BNE
            newargs[0] = args[0]
            newargs[1] = (X0 as Reg)
            newargs[2] = Simm { imm: assert_as<Simm>(args[1]).imm, decimal: true, width: 13 }
        }
        C_LWSP => {
            f.op = LW
            newargs[0] = args[0]
            newargs[1] = RegOffset { ofs_reg: (X2 as Reg), ofs: Simm { imm: (assert_as<Uimm>(args[1]).imm as int32), decimal: true, width: 12 } }
        }
        C_JR => {
            f.op = JALR
            newargs[0] = (X0 as Reg)
            newargs[1] = RegOffset { ofs_reg: assert_as<Reg>(args[0]), ofs: Simm { imm: 0, decimal: true, width: 12 } }
        }
        C_MV => {
            f.op = ADD
            newargs[0] = args[0]
            newargs[1] = (X0 as Reg)
            newargs[2] = args[1]
        }
        C_EBREAK => {
            f.op = EBREAK
        }
        C_JALR => {
            f.op = JALR
            newargs[0] = (X1 as Reg)
            newargs[1] = RegOffset { ofs_reg: assert_as<Reg>(args[0]), ofs: Simm { imm: 0, decimal: true, width: 12 } }
        }
        C_ADD => {
            f.op = ADD
            newargs[0] = args[0]
            newargs[1] = args[0]
            newargs[2] = args[1]
        }
        C_SWSP => {
            f.op = SW
            newargs[0] = args[0]
            newargs[1] = RegOffset { ofs_reg: (X2 as Reg), ofs: Simm { imm: (assert_as<Uimm>(args[1]).imm as int32), decimal: true, width: 12 } }
        }
        C_LD => {
            f.op = LD
            newargs[0] = args[0]
            newargs[1] = RegOffset { ofs_reg: assert_as<Reg>(args[1]), ofs: Simm { imm: (assert_as<Uimm>(args[2]).imm as int32), decimal: true, width: 12 } }
        }
        C_SD => {
            f.op = SD
            newargs[0] = args[1]
            newargs[1] = RegOffset { ofs_reg: assert_as<Reg>(args[0]), ofs: Simm { imm: (assert_as<Uimm>(args[2]).imm as int32), decimal: true, width: 12 } }
        }
        C_ADDIW => {
            f.op = ADDIW
            newargs[0] = args[0]
            newargs[1] = args[0]
            newargs[2] = Simm { imm: assert_as<Simm>(args[1]).imm, decimal: true, width: 12 }
        }
        C_SRLI => {
            f.op = SRLI
            newargs[0] = args[0]
            newargs[1] = args[0]
            newargs[2] = args[1]
        }
        C_SRAI => {
            f.op = SRAI
            newargs[0] = args[0]
            newargs[1] = args[0]
            newargs[2] = args[1]
        }
        C_SUBW => {
            f.op = SUBW
            newargs[0] = args[0]
            newargs[1] = args[0]
            newargs[2] = args[1]
        }
        C_ADDW => {
            f.op = ADDW
            newargs[0] = args[0]
            newargs[1] = args[0]
            newargs[2] = args[1]
        }
        C_SLLI => {
            f.op = SLLI
            newargs[0] = args[0]
            newargs[1] = args[0]
            newargs[2] = args[1]
        }
        C_LDSP => {
            f.op = LD
            newargs[0] = args[0]
            newargs[1] = RegOffset { ofs_reg: (X2 as Reg), ofs: Simm { imm: (assert_as<Uimm>(args[1]).imm as int32), decimal: true, width: 12 } }
        }
        C_SDSP => {
            f.op = SD
            newargs[0] = args[0]
            newargs[1] = RegOffset { ofs_reg: (X2 as Reg), ofs: Simm { imm: (assert_as<Uimm>(args[1]).imm as int32), decimal: true, width: 12 } }
        }
        C_FLD => {
            f.op = FLD
            newargs[0] = args[0]
            newargs[1] = RegOffset { ofs_reg: assert_as<Reg>(args[1]), ofs: Simm { imm: (assert_as<Uimm>(args[2]).imm as int32), decimal: true, width: 12 } }
        }
        C_FSD => {
            f.op = FSD
            newargs[0] = args[1]
            newargs[1] = RegOffset { ofs_reg: assert_as<Reg>(args[0]), ofs: Simm { imm: (assert_as<Uimm>(args[2]).imm as int32), decimal: true, width: 12 } }
        }
        C_FLDSP => {
            f.op = FLD
            newargs[0] = args[0]
            newargs[1] = RegOffset { ofs_reg: (X2 as Reg), ofs: Simm { imm: (assert_as<Uimm>(args[1]).imm as int32), decimal: true, width: 12 } }
        }
        C_FSDSP => {
            f.op = FSD
            newargs[0] = args[0]
            newargs[1] = RegOffset { ofs_reg: (X2 as Reg), ofs: Simm { imm: (assert_as<Uimm>(args[1]).imm as int32), decimal: true, width: 12 } }
        }
        C_UNIMP => {
            f.op = CSRRW
            newargs[0] = (X0 as Reg)
            newargs[1] = (CYCLE as CSR)
            newargs[2] = (X0 as Reg)
        }
    }
    return newargs
}

function valid_encoding(op: Op, x: uint32) -> boolean {
    when op is {
        AMOCAS_Q | AMOCAS_Q_AQ | AMOCAS_Q_AQRL | AMOCAS_Q_RL => {
            let rd = (x >> 7) & 0x1f
            let rs2 = (x >> 20) & 0x1f
            if ((rd & 1) != 0) or ((rs2 & 1) != 0) {
                return false
            }
        }
    }
    return true
}
