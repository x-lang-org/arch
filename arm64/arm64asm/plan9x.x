// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module arm64asm

import fmt
import io
import sort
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
    if sve_is_op(inst.op) {
        return sve_go_syntax(inst)
    }
    let mutable args: [string] = nil
    for a in inst.args {
        if a == nil {
            break
        }
        args = args.appending(plan9_arg(&inst, pc, symname, a))
    }
    let mutable op = inst.op.string()
    when inst.op is {
        LDR | LDRB | LDRH | LDRSB | LDRSH | LDRSW => {
            {
                let (offset, ok) = try_as<PCRel>(inst.args[1])
                if ok {
                    let addr = pc + (offset as uint64)
                    {
                        let (_, ok_1) = try_as<Reg>(inst.args[0])
                        if not ok_1 {
                            break
                        }
                    }
                    {
                        let (s, base) = symname(addr)
                        if (s != "") and (addr == base) {
                            args[1] = fmt::sprintf("$%s(SB)", s)
                        }
                    }
                }
            }
        }
    }
    let mutable suffix = ""
    for i in 0..<inst.args.length() {
        when inst.args[i] is {
            MemImmediate as mem => {
                when mem.mode is {
                    ADDR_OFFSET => {
                    }
                    ADDR_PRE_INDEX => {
                        suffix += ".W"
                    }
                    ADDR_POST_INDEX | ADDR_POST_REG => {
                        suffix += ".P"
                    }
                }
            }
        }
    }
    when inst.op is {
        BL => {
            return "CALL " + args[0]
        }
        BLR => {
            let r = assert_as<Reg>(inst.args[0])
            let regno = (r as uint16) & 31
            return fmt::sprintf("CALL (R%d)", regno)
        }
        RET => {
            {
                let (r_1, ok_2) = try_as<Reg>(inst.args[0])
                if ok_2 and (r_1 == X30) {
                    return "RET"
                }
            }
        }
        B => {
            {
                let (cond, ok_3) = try_as<Cond>(inst.args[0])
                if ok_3 {
                    return "B" + cond.string() + " " + args[1]
                }
            }
            return "JMP" + " " + args[0]
        }
        BR => {
            let r_2 = assert_as<Reg>(inst.args[0])
            let regno_1 = (r_2 as uint16) & 31
            return fmt::sprintf("JMP (R%d)", regno_1)
        }
        MOV => {
            let mutable rno = -1
            when inst.args[0] is {
                Reg as a_1 => {
                    rno = (a_1 as integer)
                }
                RegSP as a_1 => {
                    rno = (a_1 as integer)
                }
                RegisterWithArrangementAndIndex => {
                    op = "VMOV"
                }
                RegisterWithArrangement => {
                    op = "VMOV"
                }
            }
            if (rno >= 0) and (rno <= (WZR as integer)) {
                op = "MOVW"
                {
                    let (src, ok_4) = try_as<Reg>(inst.args[1])
                    if ok_4 and (src <= WZR) {
                        op = "MOVWU"
                    }
                }
            } else if (rno >= (X0 as integer)) and (rno <= (XZR as integer)) {
                op = "MOVD"
            }
            {
                let (_, ok_5) = try_as<RegisterWithArrangementAndIndex>(inst.args[1])
                if ok_5 {
                    op = "VMOV"
                }
            }
        }
        LDR | LDUR => {
            let mutable rno_1: uint16 = 0
            {
                let (r_3, ok_6) = try_as<Reg>(inst.args[0])
                if ok_6 {
                    rno_1 = (r_3 as uint16)
                } else {
                    rno_1 = (assert_as<RegSP>(inst.args[0]) as uint16)
                }
            }
            if rno_1 <= (WZR as uint16) {
                op = "MOVWU" + suffix
            } else if (rno_1 >= (B0 as uint16)) and (rno_1 <= (B31 as uint16)) {
                op = "FMOVB" + suffix
                args[0] = fmt::sprintf("F%d", rno_1 & 31)
            } else if (rno_1 >= (H0 as uint16)) and (rno_1 <= (H31 as uint16)) {
                op = "FMOVH" + suffix
                args[0] = fmt::sprintf("F%d", rno_1 & 31)
            } else if (rno_1 >= (S0 as uint16)) and (rno_1 <= (S31 as uint16)) {
                op = "FMOVS" + suffix
                args[0] = fmt::sprintf("F%d", rno_1 & 31)
            } else if (rno_1 >= (D0 as uint16)) and (rno_1 <= (D31 as uint16)) {
                op = "FMOVD" + suffix
                args[0] = fmt::sprintf("F%d", rno_1 & 31)
            } else if (rno_1 >= (Q0 as uint16)) and (rno_1 <= (Q31 as uint16)) {
                op = "FMOVQ" + suffix
                args[0] = fmt::sprintf("F%d", rno_1 & 31)
            } else {
                op = "MOVD" + suffix
            }
        }
        LDRB => {
            op = "MOVBU" + suffix
        }
        LDRH => {
            op = "MOVHU" + suffix
        }
        LDRSW => {
            op = "MOVW" + suffix
        }
        LDRSB => {
            {
                let (r_4, ok_7) = try_as<Reg>(inst.args[0])
                if ok_7 {
                    let mutable rno_2 = (r_4 as uint16)
                    if rno_2 <= (WZR as uint16) {
                        op = "MOVBW" + suffix
                    } else {
                        op = "MOVB" + suffix
                    }
                }
            }
        }
        LDRSH => {
            {
                let (r_5, ok_8) = try_as<Reg>(inst.args[0])
                if ok_8 {
                    let mutable rno_3 = (r_5 as uint16)
                    if rno_3 <= (WZR as uint16) {
                        op = "MOVHW" + suffix
                    } else {
                        op = "MOVH" + suffix
                    }
                }
            }
        }
        STR | STUR => {
            let mutable rno_4: uint16 = 0
            {
                let (r_6, ok_9) = try_as<Reg>(inst.args[0])
                if ok_9 {
                    rno_4 = (r_6 as uint16)
                } else {
                    rno_4 = (assert_as<RegSP>(inst.args[0]) as uint16)
                }
            }
            if rno_4 <= (WZR as uint16) {
                op = "MOVW" + suffix
            } else if (rno_4 >= (B0 as uint16)) and (rno_4 <= (B31 as uint16)) {
                op = "FMOVB" + suffix
                args[0] = fmt::sprintf("F%d", rno_4 & 31)
            } else if (rno_4 >= (H0 as uint16)) and (rno_4 <= (H31 as uint16)) {
                op = "FMOVH" + suffix
                args[0] = fmt::sprintf("F%d", rno_4 & 31)
            } else if (rno_4 >= (S0 as uint16)) and (rno_4 <= (S31 as uint16)) {
                op = "FMOVS" + suffix
                args[0] = fmt::sprintf("F%d", rno_4 & 31)
            } else if (rno_4 >= (D0 as uint16)) and (rno_4 <= (D31 as uint16)) {
                op = "FMOVD" + suffix
                args[0] = fmt::sprintf("F%d", rno_4 & 31)
            } else if (rno_4 >= (Q0 as uint16)) and (rno_4 <= (Q31 as uint16)) {
                op = "FMOVQ" + suffix
                args[0] = fmt::sprintf("F%d", rno_4 & 31)
            } else {
                op = "MOVD" + suffix
            }
            (args[0], args[1]) = (args[1], args[0])
        }
        STRB | STURB => {
            op = "MOVB" + suffix
            (args[0], args[1]) = (args[1], args[0])
        }
        STRH | STURH => {
            op = "MOVH" + suffix
            (args[0], args[1]) = (args[1], args[0])
        }
        TBNZ | TBZ => {
            (args[0], args[1], args[2]) = (args[2], args[0], args[1])
        }
        MADD | MSUB | SMADDL | SMSUBL | UMADDL | UMSUBL => {
            {
                let (r_7, ok_10) = try_as<Reg>(inst.args[0])
                if ok_10 {
                    let mutable rno_5 = (r_7 as uint16)
                    if rno_5 <= (WZR as uint16) {
                        op += "W"
                    }
                }
            }
            (args[2], args[3]) = (args[3], args[2])
        }
        STLR => {
            {
                let (r_8, ok_11) = try_as<Reg>(inst.args[0])
                if ok_11 {
                    let mutable rno_6 = (r_8 as uint16)
                    if rno_6 <= (WZR as uint16) {
                        op += "W"
                    }
                }
            }
            (args[0], args[1]) = (args[1], args[0])
        }
        STLRB | STLRH => {
            (args[0], args[1]) = (args[1], args[0])
        }
        STLXR | STXR => {
            {
                let (r_9, ok_12) = try_as<Reg>(inst.args[1])
                if ok_12 {
                    let mutable rno_7 = (r_9 as uint16)
                    if rno_7 <= (WZR as uint16) {
                        op += "W"
                    }
                }
            }
            (args[1], args[2]) = (args[2], args[1])
        }
        STLXRB | STLXRH | STXRB | STXRH => {
            (args[1], args[2]) = (args[2], args[1])
        }
        BFI | BFXIL | SBFIZ | SBFX | UBFIZ | UBFX => {
            {
                let (r_10, ok_13) = try_as<Reg>(inst.args[0])
                if ok_13 {
                    let mutable rno_8 = (r_10 as uint16)
                    if rno_8 <= (WZR as uint16) {
                        op += "W"
                    }
                }
            }
            (args[1], args[2], args[3]) = (args[3], args[1], args[2])
        }
        LDAXP | LDXP => {
            {
                let (r_11, ok_14) = try_as<Reg>(inst.args[0])
                if ok_14 {
                    let mutable rno_9 = (r_11 as uint16)
                    if rno_9 <= (WZR as uint16) {
                        op += "W"
                    }
                }
            }
            args[0] = fmt::sprintf("(%s, %s)", args[0], args[1])
            args[1] = args[2]
            return op + " " + args[1] + ", " + args[0]
        }
        STP | LDP => {
            args[0] = fmt::sprintf("(%s, %s)", args[0], args[1])
            args[1] = args[2]
            let (mutable rno_10, ok_15) = try_as<Reg>(inst.args[0])
            if not ok_15 {
                rno_10 = (assert_as<RegSP>(inst.args[0]) as Reg)
            }
            if rno_10 <= WZR {
                op = op + "W"
            } else if (rno_10 >= S0) and (rno_10 <= S31) {
                op = "F" + op + "S"
            } else if (rno_10 >= D0) and (rno_10 <= D31) {
                op = "F" + op + "D"
            } else if (rno_10 >= Q0) and (rno_10 <= Q31) {
                op = "F" + op + "Q"
            }
            op = op + suffix
            if inst.op.string() == "STP" {
                return op + " " + args[0] + ", " + args[1]
            } else {
                return op + " " + args[1] + ", " + args[0]
            }
        }
        STLXP | STXP => {
            {
                let (r_12, ok_16) = try_as<Reg>(inst.args[1])
                if ok_16 {
                    let mutable rno_11 = (r_12 as uint16)
                    if rno_11 <= (WZR as uint16) {
                        op += "W"
                    }
                }
            }
            args[1] = fmt::sprintf("(%s, %s)", args[1], args[2])
            args[2] = args[3]
            return op + " " + args[1] + ", " + args[2] + ", " + args[0]
        }
        FCCMP | FCCMPE => {
            (args[0], args[1]) = (args[1], args[0])
            {
                {
                    let (_, ok_17) = try_as<Imm>(inst.args[1])
                    if ok_17 {
                        args[1] = "$(0.0)"
                    }
                }
                {
                    if strings::has_suffix(op, "MADD") or strings::has_suffix(op, "MSUB") {
                        (args[2], args[3]) = (args[3], args[2])
                    }
                    {
                        let (r_13, ok_18) = try_as<Reg>(inst.args[0])
                        if ok_18 {
                            let mutable rno_12 = (r_13 as uint16)
                            if (rno_12 >= (S0 as uint16)) and (rno_12 <= (S31 as uint16)) {
                                op = fmt::sprintf("%sS", op)
                            } else if (rno_12 >= (D0 as uint16)) and (rno_12 <= (D31 as uint16)) {
                                op = fmt::sprintf("%sD", op)
                            }
                        }
                    }
                }
            }
        }
        FCMP | FCMPE => {
            {
                let (_, ok_19) = try_as<Imm>(inst.args[1])
                if ok_19 {
                    args[1] = "$(0.0)"
                }
            }
            {
                if strings::has_suffix(op, "MADD") or strings::has_suffix(op, "MSUB") {
                    (args[2], args[3]) = (args[3], args[2])
                }
                {
                    let (r_14, ok_20) = try_as<Reg>(inst.args[0])
                    if ok_20 {
                        let mutable rno_13 = (r_14 as uint16)
                        if (rno_13 >= (S0 as uint16)) and (rno_13 <= (S31 as uint16)) {
                            op = fmt::sprintf("%sS", op)
                        } else if (rno_13 >= (D0 as uint16)) and (rno_13 <= (D31 as uint16)) {
                            op = fmt::sprintf("%sD", op)
                        }
                    }
                }
            }
        }
        FADD | FSUB | FMUL | FNMUL | FDIV | FMAX | FMIN | FMAXNM | FMINNM | FCSEL | FMADD | FMSUB | FNMADD | FNMSUB => {
            if strings::has_suffix(op, "MADD") or strings::has_suffix(op, "MSUB") {
                (args[2], args[3]) = (args[3], args[2])
            }
            {
                let (r_15, ok_21) = try_as<Reg>(inst.args[0])
                if ok_21 {
                    let mutable rno_14 = (r_15 as uint16)
                    if (rno_14 >= (S0 as uint16)) and (rno_14 <= (S31 as uint16)) {
                        op = fmt::sprintf("%sS", op)
                    } else if (rno_14 >= (D0 as uint16)) and (rno_14 <= (D31 as uint16)) {
                        op = fmt::sprintf("%sD", op)
                    }
                }
            }
        }
        FCVT => {
            {
                let mutable i_1 = 1
                while i_1 >= 0 {
                    {
                        let (r_16, ok_22) = try_as<Reg>(inst.args[i_1])
                        if ok_22 {
                            let mutable rno_15 = (r_16 as uint16)
                            if (rno_15 >= (H0 as uint16)) and (rno_15 <= (H31 as uint16)) {
                                op = fmt::sprintf("%sH", op)
                            } else if (rno_15 >= (S0 as uint16)) and (rno_15 <= (S31 as uint16)) {
                                op = fmt::sprintf("%sS", op)
                            } else if (rno_15 >= (D0 as uint16)) and (rno_15 <= (D31 as uint16)) {
                                op = fmt::sprintf("%sD", op)
                            }
                        }
                    }
                    i_1 -= 1
                }
            }
        }
        FABS | FNEG | FSQRT | FRINTN | FRINTP | FRINTM | FRINTZ | FRINTA | FRINTX | FRINTI => {
            {
                let (r_17, ok_23) = try_as<Reg>(inst.args[1])
                if ok_23 {
                    let mutable rno_16 = (r_17 as uint16)
                    if (rno_16 >= (S0 as uint16)) and (rno_16 <= (S31 as uint16)) {
                        op = fmt::sprintf("%sS", op)
                    } else if (rno_16 >= (D0 as uint16)) and (rno_16 <= (D31 as uint16)) {
                        op = fmt::sprintf("%sD", op)
                    }
                }
            }
        }
        FCVTZS | FCVTZU | SCVTF | UCVTF => {
            {
                let (_, ok_24) = try_as<Imm>(inst.args[2])
                if not ok_24 {
                    {
                        let mutable i_2 = 1
                        while i_2 >= 0 {
                            {
                                let (r_18, ok_25) = try_as<Reg>(inst.args[i_2])
                                if ok_25 {
                                    let mutable rno_17 = (r_18 as uint16)
                                    if (rno_17 >= (S0 as uint16)) and (rno_17 <= (S31 as uint16)) {
                                        op = fmt::sprintf("%sS", op)
                                    } else if (rno_17 >= (D0 as uint16)) and (rno_17 <= (D31 as uint16)) {
                                        op = fmt::sprintf("%sD", op)
                                    } else if rno_17 <= (WZR as uint16) {
                                        op += "W"
                                    }
                                }
                            }
                            i_2 -= 1
                        }
                    }
                }
            }
        }
        FMOV => {
            {
                let mutable i_3 = 0
                while i_3 <= 1 {
                    {
                        let (r_19, ok_26) = try_as<Reg>(inst.args[i_3])
                        if ok_26 {
                            let mutable rno_18 = (r_19 as uint16)
                            if (rno_18 >= (S0 as uint16)) and (rno_18 <= (S31 as uint16)) {
                                op = fmt::sprintf("%sS", op)
                                break
                            } else if (rno_18 >= (D0 as uint16)) and (rno_18 <= (D31 as uint16)) {
                                op = fmt::sprintf("%sD", op)
                                break
                            }
                        }
                    }
                    i_3 += 1
                }
            }
        }
        SYSL => {
            let op1 = (assert_as<Imm>(inst.args[1]).imm as integer)
            let cn = (assert_as<Imm_c>(inst.args[2]) as integer)
            let cm = (assert_as<Imm_c>(inst.args[3]) as integer)
            let op2 = (assert_as<Imm>(inst.args[4]).imm as integer)
            let sysregno = (((op1 << 16) | (cn << 12) | (cm << 8) | (op2 << 5)) as int32)
            args[1] = fmt::sprintf("$%d", sysregno)
            return op + " " + args[1] + ", " + args[0]
        }
        CBNZ | CBZ => {
            {
                let (r_20, ok_27) = try_as<Reg>(inst.args[0])
                if ok_27 {
                    let mutable rno_19 = (r_20 as uint16)
                    if rno_19 <= (WZR as uint16) {
                        op += "W"
                    }
                }
            }
            (args[0], args[1]) = (args[1], args[0])
        }
        ADR | ADRP => {
            let addr_1 = (assert_as<PCRel>(inst.args[1]) as int64)
            args[1] = fmt::sprintf("%d(PC)", addr_1)
        }
        MSR => {
            args[0] = inst.args[0].string()
        }
        ST1 => {
            op = fmt::sprintf("V%s", op) + suffix
            (args[0], args[1]) = (args[1], args[0])
        }
        LD1 => {
            op = fmt::sprintf("V%s", op) + suffix
        }
        UMOV => {
            op = "VMOV"
        }
        NOP => {
            op = "NOOP"
        }
        _ => {
            let index_1 = sort::search_strings(no_suffix_op_set, op)
            if not ((index_1 < no_suffix_op_set.length()) and (no_suffix_op_set[index_1] == op)) {
                let mutable rno_20 = -1
                when inst.args[0] is {
                    Reg as a_2 => {
                        rno_20 = (a_2 as integer)
                    }
                    RegSP as a_2 => {
                        rno_20 = (a_2 as integer)
                    }
                    RegisterWithArrangement => {
                        op = fmt::sprintf("V%s", op)
                    }
                }
                if (rno_20 >= (B0 as integer)) and (rno_20 <= (Q31 as integer)) and not strings::has_prefix(op, "F") {
                    op = fmt::sprintf("V%s", op)
                }
                if (rno_20 >= 0) and (rno_20 <= (WZR as integer)) {
                    op += "W"
                }
            }
            op = op + suffix
        }
    }
    {
        let (_, ok_28) = try_as<Cond>(inst.args[3])
        if ok_28 {
            {
                let (_, ok_29) = try_as<Reg>(inst.args[2])
                if ok_29 {
                    (args[1], args[2]) = (args[2], args[1])
                } else {
                    (args[0], args[2]) = (args[2], args[0])
                }
            }
        }
    }
    {
        let (mutable i_4, mutable j) = (0, args.length() - 1)
        while i_4 < j {
            (args[i_4], args[j]) = (args[j], args[i_4])
            (i_4, j) = (i_4 + 1, j - 1)
        }
    }
    if args != nil {
        op += " " + strings::join(args, ", ")
    }
    return op
}

// No need add "W" to opcode suffix.
// Opcode must be inserted in ascending order.
let no_suffix_op_set = strings::fields("\nAESD\nAESE\nAESIMC\nAESMC\nCRC32B\nCRC32CB\nCRC32CH\nCRC32CW\nCRC32CX\nCRC32H\nCRC32W\nCRC32X\nLDARB\nLDARH\nLDAXRB\nLDAXRH\nLDTRH\nLDXRB\nLDXRH\nSHA1C\nSHA1H\nSHA1M\nSHA1P\nSHA1SU0\nSHA1SU1\nSHA256H\nSHA256H2\nSHA256SU0\nSHA256SU1\n")

// floating point instructions without "F" prefix.
let f_ops_without_f_prefix = ({Op: boolean}) { LDP: true, STP: true }

function plan9_arg(inst: &Inst, pc: uint64, symname: (uint64) -> (string, uint64), arg: Arg) -> string {
    when arg is {
        Imm as a => {
            return fmt::sprintf("$%d", (a.imm as uint32))
        }
        Imm64 as a => {
            return fmt::sprintf("$%d", (a.imm as int64))
        }
        ImmShift as a => {
            if a.shift == 0 {
                return fmt::sprintf("$%d", a.imm)
            }
            return fmt::sprintf("$(%d<<%d)", a.imm, a.shift)
        }
        PCRel as a => {
            let addr = (pc as int64) + (a as int64)
            {
                let (mutable s, mutable base) = symname((addr as uint64))
                if (s != "") and ((addr as uint64) == base) {
                    return fmt::sprintf("%s(SB)", s)
                }
            }
            return fmt::sprintf("%d(PC)", a / 4)
        }
        Reg as a => {
            let regenum = (a as uint16)
            let regno = (a as uint16) & 31
            if (regenum >= (B0 as uint16)) and (regenum <= (Q31 as uint16)) {
                if strings::has_prefix(inst.op.string(), "F") or strings::has_suffix(inst.op.string(), "CVTF") or f_ops_without_f_prefix[inst.op] {
                    return fmt::sprintf("F%d", regno)
                } else {
                    return fmt::sprintf("V%d", regno)
                }
            }
            return plan9gpr(a)
        }
        RegSP as a => {
            let regno_1 = (a as uint16) & 31
            if regno_1 == 31 {
                return "RSP"
            }
            return fmt::sprintf("R%d", regno_1)
        }
        RegExtshiftAmount as a => {
            let reg = plan9gpr(a.reg)
            let mutable extshift = ""
            let mutable amount = ""
            if a.ext_shift != (0 as ExtShift) {
                when a.ext_shift is {
                    _ => {
                        extshift = "." + a.ext_shift.string()
                    }
                    LSL_1 => {
                        extshift = "<<"
                        amount = fmt::sprintf("%d", a.amount)
                        return reg + extshift + amount
                    }
                    LSR_1 => {
                        extshift = ">>"
                        amount = fmt::sprintf("%d", a.amount)
                        return reg + extshift + amount
                    }
                    ASR_1 => {
                        extshift = "->"
                        amount = fmt::sprintf("%d", a.amount)
                        return reg + extshift + amount
                    }
                    ROR_1 => {
                        extshift = "@>"
                        amount = fmt::sprintf("%d", a.amount)
                        return reg + extshift + amount
                    }
                }
                if a.amount != 0 {
                    amount = fmt::sprintf("<<%d", a.amount)
                }
            }
            return reg + extshift + amount
        }
        MemImmediate as a => {
            let mutable off = ""
            let mutable base_1 = ""
            let regno_2 = (a.base as uint16) & 31
            if regno_2 == 31 {
                base_1 = "(RSP)"
            } else {
                base_1 = fmt::sprintf("(R%d)", regno_2)
            }
            if (a.imm != 0) and (a.mode != ADDR_POST_REG) {
                off = fmt::sprintf("%d", a.imm)
            } else if a.mode == ADDR_POST_REG {
                let post_r = fmt::sprintf("(R%d)", a.imm)
                return base_1 + post_r
            }
            return off + base_1
        }
        MemExtend as a => {
            let mutable base_2 = ""
            let mutable index_1 = ""
            let regno_3 = (a.base as uint16) & 31
            if regno_3 == 31 {
                base_2 = "(RSP)"
            } else {
                base_2 = fmt::sprintf("(R%d)", regno_3)
            }
            let indexreg = plan9gpr(a.index)
            if a.extend == LSL_1 {
                if (a.amount != 0) and not a.shift_must_be_zero {
                    index_1 = fmt::sprintf("(%s<<%d)", indexreg, a.amount)
                } else if a.shift_must_be_zero and (a.amount == 1) {
                    index_1 = fmt::sprintf("(%s<<0)", indexreg)
                } else {
                    index_1 = fmt::sprintf("(%s)", indexreg)
                }
            } else {
                if (a.amount != 0) and not a.shift_must_be_zero {
                    index_1 = fmt::sprintf("(%s.%s<<%d)", indexreg, a.extend.string(), a.amount)
                } else {
                    index_1 = fmt::sprintf("(%s.%s)", indexreg, a.extend.string())
                }
            }
            return base_2 + index_1
        }
        Cond => {
            when arg.string() is {
                "CS" => {
                    return "HS"
                }
                "CC" => {
                    return "LO"
                }
            }
        }
        Imm_clrex as a => {
            return fmt::sprintf("$%d", (a as uint32))
        }
        Imm_dcps as a => {
            return fmt::sprintf("$%d", (a as uint32))
        }
        Imm_option as a => {
            return fmt::sprintf("$%d", (a as uint8))
        }
        Imm_hint as a => {
            return fmt::sprintf("$%d", (a as uint8))
        }
        Imm_fp as a => {
            let mutable s_1: int16 = 0
            let mutable pre: int16 = 0
            let mutable numerator: int16 = 0
            let mutable denominator: int16 = 0
            let mutable result: float = 0.0
            if a.s == 0 {
                s_1 = 1
            } else {
                s_1 = -1
            }
            pre = s_1 * ((16 + a.pre) as int16)
            if a.exp > 0 {
                numerator = (pre << (a.exp as uint8))
                denominator = 16
            } else {
                numerator = pre
                denominator = (16 << ((-1 * a.exp) as uint8))
            }
            result = (numerator as float) / (denominator as float)
            return strings::trim_right(fmt::sprintf("$%f", result), "0")
        }
        RegisterWithArrangement as a => {
            let mutable result_1 = a.r.string()
            let mutable arrange = a.a.string()
            let mutable c = (arrange as [character])
            when c.length() is {
                3 => {
                    (c[1], c[2]) = (c[2], c[1])
                }
                4 => {
                    (c[1], c[2], c[3]) = (c[3], c[1], c[2])
                }
            }
            arrange = (c as string)
            result_1 += arrange
            if a.cnt > 0 {
                result_1 = "[" + result_1
                {
                    let mutable i = 1
                    while i < (a.cnt as integer) {
                        let cur = V0 + (((((a.r as uint16) - (V0 as uint16)) + (i as uint16)) & 31) as Reg)
                        result_1 += ", " + cur.string() + arrange
                        i += 1
                    }
                }
                result_1 += "]"
            }
            return result_1
        }
        RegisterWithArrangementAndIndex as a => {
            let mutable result_2 = a.r.string()
            let mutable arrange_1 = a.a.string()
            result_2 += arrange_1
            if a.cnt > 1 {
                result_2 = "[" + result_2
                {
                    let mutable i_1 = 1
                    while i_1 < (a.cnt as integer) {
                        let cur_1 = V0 + (((((a.r as uint16) - (V0 as uint16)) + (i_1 as uint16)) & 31) as Reg)
                        result_2 += ", " + cur_1.string() + arrange_1
                        i_1 += 1
                    }
                }
                result_2 += "]"
            }
            return fmt::sprintf("%s[%d]", result_2, a.index)
        }
        Systemreg as a => {
            return fmt::sprintf("$%d", (((a.op0 & 1) as uint32) << 14) | (((a.op1 & 7) as uint32) << 11) | (((a.cn & 15) as uint32) << 7) | (((a.cm & 15) as uint32) << 3) | ((a.op2 as uint32) & 7))
        }
        Imm_prfop as a => {
            if strings::contains(a.string(), "#") {
                return fmt::sprintf("$%d", a)
            }
        }
        SysOp as a => {
            let mutable result_3 = a.op.string()
            if a.r != 0 {
                result_3 += ", " + plan9gpr(a.r)
            }
            return result_3
        }
    }
    return strings::to_upper(arg.string())
}

// Convert a general-purpose register to plan9 assembly format.
function plan9gpr(r: Reg) -> string {
    let regno = (r as uint16) & 31
    if regno == 31 {
        return "ZR"
    }
    return fmt::sprintf("R%d", regno)
}
