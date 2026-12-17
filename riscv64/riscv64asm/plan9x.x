// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module riscv64asm

import fmt
import io
import strconv
import strings

// GoSyntax returns the Go assembler syntax for the instruction.
// The syntax was originally defined by Plan 9.
// The pc is the program counter of the instruction, used for
// expanding PC-relative addresses into absolute ones.
// The symname function queries the symbol table for the program
// being disassembled. Given a target address it returns the name
// and base address of the symbol containing the target, if any;
// otherwise it returns "", 0.
// The reader text should read from the text segment using text addresses
// as offsets; it is used to display pc-relative loads as constant loads.
export function go_syntax(inst: Inst, pc: uint64, mutable symname: (uint64) -> (string, uint64), text: io::ReaderAt) -> string {
    if symname == nil {
        symname = function(_: uint64) -> (string, uint64) {
            return ("", 0)
        }
    }
    let mutable has_vector_arg = false
    let mutable args: [string] = nil
    for a in inst.args {
        if a == nil {
            break
        }
        args = args.appending(plan9_arg(&inst, pc, symname, a))
        {
            let (r, ok) = try_as<Reg>(a)
            if ok {
                has_vector_arg = has_vector_arg or ((r >= V0) and (r <= V31))
            }
        }
    }
    if has_vector_arg {
        return plan9_vector_op(inst, args)
    }
    let mutable op = inst.op.string()
    label 'go_syntax_switch:
    when inst.op is {
        AMOADD_D | AMOADD_D_AQ | AMOADD_D_RL | AMOADD_D_AQRL | AMOADD_W | AMOADD_W_AQ | AMOADD_W_RL | AMOADD_W_AQRL | AMOAND_D | AMOAND_D_AQ | AMOAND_D_RL | AMOAND_D_AQRL | AMOAND_W | AMOAND_W_AQ | AMOAND_W_RL | AMOAND_W_AQRL | AMOCAS_D | AMOCAS_D_AQ | AMOCAS_D_AQRL | AMOCAS_D_RL | AMOCAS_Q | AMOCAS_Q_AQ | AMOCAS_Q_AQRL | AMOCAS_Q_RL | AMOCAS_W | AMOCAS_W_AQ | AMOCAS_W_AQRL | AMOCAS_W_RL | AMOMAXU_D | AMOMAXU_D_AQ | AMOMAXU_D_RL | AMOMAXU_D_AQRL | AMOMAXU_W | AMOMAXU_W_AQ | AMOMAXU_W_RL | AMOMAXU_W_AQRL | AMOMAX_D | AMOMAX_D_AQ | AMOMAX_D_RL | AMOMAX_D_AQRL | AMOMAX_W | AMOMAX_W_AQ | AMOMAX_W_RL | AMOMAX_W_AQRL | AMOMINU_D | AMOMINU_D_AQ | AMOMINU_D_RL | AMOMINU_D_AQRL | AMOMINU_W | AMOMINU_W_AQ | AMOMINU_W_RL | AMOMINU_W_AQRL | AMOMIN_D | AMOMIN_D_AQ | AMOMIN_D_RL | AMOMIN_D_AQRL | AMOMIN_W | AMOMIN_W_AQ | AMOMIN_W_RL | AMOMIN_W_AQRL | AMOOR_D | AMOOR_D_AQ | AMOOR_D_RL | AMOOR_D_AQRL | AMOOR_W | AMOOR_W_AQ | AMOOR_W_RL | AMOOR_W_AQRL | AMOSWAP_D | AMOSWAP_D_AQ | AMOSWAP_D_RL | AMOSWAP_D_AQRL | AMOSWAP_W | AMOSWAP_W_AQ | AMOSWAP_W_RL | AMOSWAP_W_AQRL | AMOXOR_D | AMOXOR_D_AQ | AMOXOR_D_RL | AMOXOR_D_AQRL | AMOXOR_W | AMOXOR_W_AQ | AMOXOR_W_RL | AMOXOR_W_AQRL | SC_D | SC_D_AQ | SC_D_RL | SC_D_AQRL | SC_W | SC_W_AQ | SC_W_RL | SC_W_AQRL => {
            (args[2], args[1]) = (args[1], args[2])
        }
        ADDI => {
            if assert_as<Simm>(inst.args[2]).imm == 0 {
                op = "MOV"
                args = args[..<args.length() - 1]
            }
        }
        ADDIW => {
            if assert_as<Simm>(inst.args[2]).imm == 0 {
                op = "MOVW"
                args = args[..<args.length() - 1]
            }
        }
        ORI => {
            if assert_as<Reg>(inst.args[0]) == X0 {
                let mutable simm = assert_as<Simm>(inst.args[2])
                when simm.imm & 0b11111 is {
                    0 => {
                        op = "PREFETCHI"
                    }
                    1 => {
                        op = "PREFETCHR"
                    }
                    3 => {
                        op = "PREFETCHW"
                    }
                    _ => {
                        break 'go_syntax_switch
                    }
                }
                simm.imm = simm.imm & ~(0b11111 as int32)
                args[0] = plan9_arg(&inst, pc, symname, RegOffset { ofs_reg: assert_as<Reg>(inst.args[1]), ofs: simm })
                args = args[..<args.length() - 2]
            }
        }
        ANDI => {
            if assert_as<Simm>(inst.args[2]).imm == 255 {
                op = "MOVBU"
                args = args[..<args.length() - 1]
            }
        }
        BEQ => {
            if assert_as<Reg>(inst.args[1]) == X0 {
                op = "BEQZ"
                args[1] = args[2]
                args = args[..<args.length() - 1]
            }
            {
                let (mutable i, mutable j) = (0, args.length() - 1)
                while i < j {
                    (args[i], args[j]) = (args[j], args[i])
                    (i, j) = (i + 1, j - 1)
                }
            }
        }
        BGE => {
            if assert_as<Reg>(inst.args[1]) == X0 {
                op = "BGEZ"
                args[1] = args[2]
                args = args[..<args.length() - 1]
            }
            {
                let (mutable i_1, mutable j_1) = (0, args.length() - 1)
                while i_1 < j_1 {
                    (args[i_1], args[j_1]) = (args[j_1], args[i_1])
                    (i_1, j_1) = (i_1 + 1, j_1 - 1)
                }
            }
        }
        BLT => {
            if assert_as<Reg>(inst.args[1]) == X0 {
                op = "BLTZ"
                args[1] = args[2]
                args = args[..<args.length() - 1]
            }
            {
                let (mutable i_2, mutable j_2) = (0, args.length() - 1)
                while i_2 < j_2 {
                    (args[i_2], args[j_2]) = (args[j_2], args[i_2])
                    (i_2, j_2) = (i_2 + 1, j_2 - 1)
                }
            }
        }
        BNE => {
            if assert_as<Reg>(inst.args[1]) == X0 {
                op = "BNEZ"
                args[1] = args[2]
                args = args[..<args.length() - 1]
            }
            {
                let (mutable i_3, mutable j_3) = (0, args.length() - 1)
                while i_3 < j_3 {
                    (args[i_3], args[j_3]) = (args[j_3], args[i_3])
                    (i_3, j_3) = (i_3 + 1, j_3 - 1)
                }
            }
        }
        BLTU | BGEU => {
            {
                let (mutable i_4, mutable j_4) = (0, args.length() - 1)
                while i_4 < j_4 {
                    (args[i_4], args[j_4]) = (args[j_4], args[i_4])
                    (i_4, j_4) = (i_4 + 1, j_4 - 1)
                }
            }
        }
        CSRRW => {
            when assert_as<CSR>(inst.args[1]) is {
                FCSR => {
                    op = "FSCSR"
                    args[1] = args[2]
                    args = args[..<args.length() - 1]
                }
                FFLAGS => {
                    op = "FSFLAGS"
                    args[1] = args[2]
                    args = args[..<args.length() - 1]
                }
                FRM => {
                    op = "FSRM"
                    args[1] = args[2]
                    args = args[..<args.length() - 1]
                }
                CYCLE => {
                    if (assert_as<Reg>(inst.args[0]) == X0) and (assert_as<Reg>(inst.args[2]) == X0) {
                        op = "UNIMP"
                        args = nil
                    }
                }
            }
        }
        CSRRS => {
            if assert_as<Reg>(inst.args[2]) == X0 {
                when assert_as<CSR>(inst.args[1]) is {
                    FCSR => {
                        op = "FRCSR"
                        args = args[..<args.length() - 2]
                    }
                    FFLAGS => {
                        op = "FRFLAGS"
                        args = args[..<args.length() - 2]
                    }
                    FRM => {
                        op = "FRRM"
                        args = args[..<args.length() - 2]
                    }
                    CYCLE => {
                        op = "RDCYCLE"
                        args = args[..<args.length() - 2]
                    }
                    CYCLEH => {
                        op = "RDCYCLEH"
                        args = args[..<args.length() - 2]
                    }
                    INSTRET => {
                        op = "RDINSTRET"
                        args = args[..<args.length() - 2]
                    }
                    INSTRETH => {
                        op = "RDINSTRETH"
                        args = args[..<args.length() - 2]
                    }
                    TIME => {
                        op = "RDTIME"
                        args = args[..<args.length() - 2]
                    }
                    TIMEH => {
                        op = "RDTIMEH"
                        args = args[..<args.length() - 2]
                    }
                }
            }
        }
        FENCE => {
            let fm = inst.enc >> 28
            let pred = assert_as<MemOrder>(inst.args[0]).string()
            let succ = assert_as<MemOrder>(inst.args[1]).string()
            if fm == 0b1000 {
                if (pred == "rw") and (succ == "rw") {
                    return "FENCE.TSO"
                }
                return op
            }
            if (pred == "w") and (succ == "") {
                return "PAUSE"
            }
            if (fm != 0) or (pred == "") or (succ == "") or ((pred == "iorw") and (succ == "iorw")) {
                return op
            }
            (args[0], args[1]) = (args[1], args[0])
        }
        FMADD_D | FMADD_H | FMADD_Q | FMADD_S | FMSUB_D | FMSUB_H | FMSUB_Q | FMSUB_S | FNMADD_D | FNMADD_H | FNMADD_Q | FNMADD_S | FNMSUB_D | FNMSUB_H | FNMSUB_Q | FNMSUB_S => {
            (args[1], args[3]) = (args[3], args[1])
        }
        FMV_W_X => {
            if assert_as<Reg>(inst.args[1]) == X0 {
                args[1] = "$(0.0)"
            }
            {
                op = "MOVF"
            }
        }
        FMV_X_W => {
            op = "MOVF"
        }
        FMV_D_X => {
            if assert_as<Reg>(inst.args[1]) == X0 {
                args[1] = "$(0.0)"
            }
            {
                op = "MOVD"
            }
        }
        FMV_X_D => {
            op = "MOVD"
        }
        FSGNJ_S => {
            if inst.args[2] == inst.args[1] {
                op = "MOVF"
                args = args[..<args.length() - 1]
            }
        }
        FSGNJ_D => {
            if inst.args[2] == inst.args[1] {
                op = "MOVD"
                args = args[..<args.length() - 1]
            }
        }
        FSGNJX_S => {
            if inst.args[2] == inst.args[1] {
                op = "FABSS"
                args = args[..<args.length() - 1]
            }
        }
        FSGNJX_D => {
            if inst.args[2] == inst.args[1] {
                op = "FABSD"
                args = args[..<args.length() - 1]
            }
        }
        FSGNJN_S => {
            if inst.args[2] == inst.args[1] {
                op = "FNEGS"
                args = args[..<args.length() - 1]
            }
        }
        FSGNJN_D => {
            if inst.args[2] == inst.args[1] {
                op = "FNESD"
                args = args[..<args.length() - 1]
            }
        }
        LD | SD => {
            op = "MOV"
            if inst.op == SD {
                (args[0], args[1]) = (args[1], args[0])
            }
        }
        LB | SB => {
            op = "MOVB"
            if inst.op == SB {
                (args[0], args[1]) = (args[1], args[0])
            }
        }
        LH | SH => {
            op = "MOVH"
            if inst.op == SH {
                (args[0], args[1]) = (args[1], args[0])
            }
        }
        LW | SW => {
            op = "MOVW"
            if inst.op == SW {
                (args[0], args[1]) = (args[1], args[0])
            }
        }
        LBU => {
            op = "MOVBU"
        }
        LHU => {
            op = "MOVHU"
        }
        LWU => {
            op = "MOVWU"
        }
        FLW | FSW => {
            op = "MOVF"
            if inst.op == FSW {
                (args[0], args[1]) = (args[1], args[0])
            }
        }
        FLD | FSD => {
            op = "MOVD"
            if inst.op == FSD {
                (args[0], args[1]) = (args[1], args[0])
            }
        }
        SUB => {
            if assert_as<Reg>(inst.args[1]) == X0 {
                op = "NEG"
                args[1] = args[2]
                args = args[..<args.length() - 1]
            }
        }
        XORI => {
            if assert_as<Simm>(inst.args[2]).string() == "-1" {
                op = "NOT"
                args = args[..<args.length() - 1]
            }
        }
        SLTIU => {
            if assert_as<Simm>(inst.args[2]).imm == 1 {
                op = "SEQZ"
                args = args[..<args.length() - 1]
            }
        }
        SLTU => {
            if assert_as<Reg>(inst.args[1]) == X0 {
                op = "SNEZ"
                args[1] = args[2]
                args = args[..<args.length() - 1]
            }
        }
        JAL => {
            if assert_as<Reg>(inst.args[0]) == X0 {
                op = "JMP"
                args[0] = args[1]
                args = args[..<args.length() - 1]
            } else if assert_as<Reg>(inst.args[0]) == X1 {
                op = "CALL"
                args[0] = args[1]
                args = args[..<args.length() - 1]
            } else {
                (args[0], args[1]) = (args[1], args[0])
            }
        }
        JALR => {
            if assert_as<Reg>(inst.args[0]) == X0 {
                if (assert_as<RegOffset>(inst.args[1]).ofs_reg == X1) and (assert_as<RegOffset>(inst.args[1]).ofs.imm == 0) {
                    op = "RET"
                    args = nil
                    break
                }
                op = "JMP"
                args[0] = args[1]
                args = args[..<args.length() - 1]
            } else if assert_as<Reg>(inst.args[0]) == X1 {
                op = "CALL"
                args[0] = args[1]
                args = args[..<args.length() - 1]
            } else {
                (args[0], args[1]) = (args[1], args[0])
            }
        }
        VSETVLI | VSETIVLI => {
            (args[0], args[1], args[2]) = (args[2], args[0], args[1])
        }
        VSETVL => {
            (args[0], args[2]) = (args[2], args[0])
        }
    }
    {
        let (mutable i_5, mutable j_5) = (0, args.length() - 1)
        while i_5 < j_5 {
            (args[i_5], args[j_5]) = (args[j_5], args[i_5])
            (i_5, j_5) = (i_5 + 1, j_5 - 1)
        }
    }
    op = strings::replace(op, ".AQRL", "", -1)
    op = strings::replace(op, ".AQ", "", -1)
    op = strings::replace(op, ".RL", "", -1)
    op = strings::replace(op, ".", "", -1)
    if args != nil {
        op += " " + strings::join(args, ", ")
    }
    return op
}

function plan9_arg(inst: &Inst, pc: uint64, symname: (uint64) -> (string, uint64), arg: Arg) -> string {
    when arg is {
        Uimm as a => {
            return fmt::sprintf("$%d", (a.imm as uint32))
        }
        Simm as a => {
            let (imm, _) = strconv::atoi(a.string())
            if (a.width == 13) or (a.width == 21) {
                let addr = pc + (imm as uint64)
                {
                    let (s, base) = symname(addr)
                    if (s != "") and (addr == base) {
                        return fmt::sprintf("%s(SB)", s)
                    }
                }
                return fmt::sprintf("%#x", addr)
            }
            return fmt::sprintf("$%d", (imm as int32))
        }
        RegOffset as a => {
            if a.ofs.imm == 0 {
                return fmt::sprintf("(X%d)", a.ofs_reg)
            } else {
                return fmt::sprintf("%s(X%d)", a.ofs.string(), a.ofs_reg)
            }
        }
        RegPtr as a => {
            return fmt::sprintf("(X%d)", a.reg)
        }
        _ => {
            return strings::to_upper(arg.string())
        }
    }
}

function plan9_vector_op(inst: Inst, mutable args: [string]) -> string {
    let mutable op: string = ""
    let mutable raw_args = inst.args[..]
    let mutable mask: string = ""
    if (inst.enc & (1 << 25)) == 0 {
        mask = "V0"
        if not implicit_mask(inst.op) {
            args = args[1..]
            raw_args = raw_args[1..]
        }
    }
    if args.length() > 1 {
        if (inst.enc & 0x7f) == 0x7 {
            if args.length() == 3 {
                (args[0], args[1]) = (args[1], args[0])
            }
            op = pseudo_rvv_load(inst.op)
        } else if (inst.enc & 0x7f) == 0x27 {
            if args.length() == 3 {
                (args[0], args[1], args[2]) = (args[2], args[0], args[1])
            } else if args.length() == 2 {
                (args[0], args[1]) = (args[1], args[0])
            }
        } else {
            (op, args) = pseudo_rvv_arith(inst.op, raw_args, args)
            if (args.length() == 3) and not ima_or_fma(inst.op) {
                (args[0], args[1]) = (args[1], args[0])
            }
        }
    }
    if mask != "" {
        args = args[..<args.length() - 1].appending_all([mask, args[args.length() - 1]])
    }
    if op == "" {
        op = inst.op.string()
    }
    op = strings::replace(op, ".", "", -1)
    return op + " " + strings::join(args, ", ")
}
