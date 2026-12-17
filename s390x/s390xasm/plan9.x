// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module s390xasm

import fmt
import strconv
import strings

let vector_size = ({integer: string}) { 0: "B", 1: "H", 2: "F", 3: "G", 4: "Q" }

let vector_cs = ({integer: string}) { 0: "BS", 1: "HS", 2: "FS", 3: "GS" }

// GoSyntax returns the Go assembler syntax for the instruction.
// The syntax was originally defined by Plan 9.
// The inst relates to single instruction.
// The pc is the program counter of the instruction, used for
// expanding PC-relative addresses into absolute ones.
// The symname function queries the symbol table for the program
// being disassembled. Given a target address it returns the name
// and base address of the symbol containing the target, if any;
// otherwise it returns "", 0.
export function go_syntax(inst: Inst, pc: uint64, mutable symname: (uint64) -> (string, uint64)) -> string {
    if symname == nil {
        symname = function(_: uint64) -> (string, uint64) {
            return ("", 0)
        }
    }
    let mutable args: [string] = nil
    let op_string = inst.op.string()
    let mutable op = strings::to_upper(op_string)
    {
        let mutable i = 0
        while i < inst.args.length() {
            if inst.args[i] == nil {
                break
            }
            when inst.args[i] is {
                Disp12 | Disp20 => {
                    let mutable temp: [string] = nil
                    when inst.args[i + 1] is {
                        Index => {
                            {
                                let mutable j = 0
                                while j < 3 {
                                    temp = temp.appending(plan9_arg(&inst, pc, symname, inst.args[i + j]))
                                    j += 1
                                }
                            }
                            args = args.appending(mem_operandx(temp))
                            i = i + 2
                        }
                        Base => {
                            {
                                let mutable j_1 = 0
                                while j_1 < 2 {
                                    temp = temp.appending(plan9_arg(&inst, pc, symname, inst.args[i + j_1]))
                                    j_1 += 1
                                }
                            }
                            args = args.appending(mem_operand(temp))
                            i = i + 1
                        }
                        VReg => {
                            {
                                let mutable j_2 = 0
                                while j_2 < 3 {
                                    temp = temp.appending(plan9_arg(&inst, pc, symname, inst.args[i + j_2]))
                                    j_2 += 1
                                }
                            }
                            args = args.appending(mem_operandv(temp))
                            i = i + 2
                        }
                        Len => {
                            {
                                let mutable j_3 = 0
                                while j_3 < 3 {
                                    temp = temp.appending(plan9_arg(&inst, pc, symname, inst.args[i + j_3]))
                                    j_3 += 1
                                }
                            }
                            let (ar1, ar2) = mem_operandl(temp)
                            args = args.appending_all([ar1, ar2])
                            i = i + 2
                        }
                        _ => {
                            {
                                let mutable j_4 = 0
                                while j_4 < 3 {
                                    temp = temp.appending(plan9_arg(&inst, pc, symname, inst.args[i + j_4]))
                                    j_4 += 1
                                }
                            }
                            args = args.appending(mem_operandx(temp))
                            i = i + 2
                        }
                    }
                }
                _ => {
                    args = args.appending(plan9_arg(&inst, pc, symname, inst.args[i]))
                }
            }
            i += 1
        }
    }
    if strings::has_prefix(op, "V") or strings::contains(op, "WFC") or strings::contains(op, "WFK") {
        args = args[..<args.length() - 1]
    }
    when inst.op is {
        _ => {
            when args.length() is {
                0 => {
                    return op
                }
                1 => {
                    return fmt::sprintf("%s %s", op, args[0])
                }
                2 => {
                    if reverse_operand_order(inst.op) {
                        (args[0], args[1]) = (args[1], args[0])
                    }
                }
                3 => {
                    if reverse_operand_order(inst.op) {
                        (args[0], args[2]) = (args[2], args[0])
                    } else if reverse_all_operands(inst.op) {
                        (args[0], args[1], args[2]) = (args[1], args[2], args[0])
                    }
                }
                4 => {
                    if reverse_operand_order(inst.op) {
                        (args[0], args[3]) = (args[3], args[0])
                    } else if reverse_all_operands(inst.op) {
                        (args[0], args[1], args[2], args[3]) = (args[1], args[2], args[3], args[0])
                    }
                }
            }
        }
        LCGR | LCGFR => {
            when inst.op is {
                LCGR => {
                    op = "NEG"
                }
                LCGFR => {
                    op = "NEGW"
                }
            }
            if args[0] == args[1] {
                args = args[..<1]
            } else {
                (args[0], args[1]) = (args[1], args[0])
            }
        }
        LD | LE | LG | LGF | LLGF | LGH | LLGH | LGB | LLGC | LDY | LEY | LRVG | LRV | LRVH => {
            (args[0], args[1]) = (args[1], args[0])
            when inst.op is {
                LG => {
                    op = "MOVD"
                }
                LGF => {
                    op = "MOVW"
                }
                LLGF => {
                    op = "MOVWZ"
                }
                LGH => {
                    op = "MOVH"
                }
                LLGH => {
                    op = "MOVHZ"
                }
                LGB => {
                    op = "MOVB"
                }
                LLGC => {
                    op = "MOVBZ"
                }
                LDY | LD => {
                    op = "FMOVD"
                }
                LEY | LE => {
                    op = "FMOVS"
                }
                LRVG => {
                    op = "MOVDBR"
                }
                LRV => {
                    op = "MOVWBR"
                }
                LRVH => {
                    op = "MOVHBR"
                }
            }
        }
        LA | LAY | LARL => {
            (args[0], args[1]) = (args[1], args[0])
            op = "MOVD"
        }
        LAA | LAAG | LAAL | LAALG | LAN | LANG | LAX | LAXG | LAO | LAOG => {
            (args[0], args[1]) = (args[1], args[0])
        }
        LM | LMY | LMG => {
            when inst.op is {
                LM | LMY => {
                    op = "LMY"
                }
            }
            (args[0], args[1], args[2]) = (args[2], args[0], args[1])
        }
        STM | STMY | STMG => {
            when inst.op is {
                STM | STMY => {
                    op = "STMY"
                }
            }
        }
        ST | STY | STG | STHY | STCY | STRVG | STRV => {
            when inst.op is {
                ST | STY => {
                    op = "MOVW"
                }
                STHY => {
                    op = "MOVH"
                }
                STCY => {
                    op = "MOVB"
                }
                STG => {
                    op = "MOVD"
                }
                STRVG => {
                    op = "MOVDBR"
                }
                STRV => {
                    op = "MOVWBR"
                }
            }
        }
        LGR | LGFR | LGHR | LGBR | LLGFR | LLGHR | LLGCR | LRVGR | LRVR | LDR => {
            when inst.op is {
                LGR => {
                    op = "MOVD"
                }
                LGFR => {
                    op = "MOVW"
                }
                LGHR => {
                    op = "MOVH"
                }
                LGBR => {
                    op = "MOVB"
                }
                LLGFR => {
                    op = "MOVWZ"
                }
                LLGHR => {
                    op = "MOVHZ"
                }
                LLGCR => {
                    op = "MOVBZ"
                }
                LRVGR => {
                    op = "MOVDBR"
                }
                LRVR => {
                    op = "MOVWBR"
                }
                LDR => {
                    op = "FMOVD"
                }
            }
            (args[0], args[1]) = (args[1], args[0])
        }
        LZDR => {
            op = "FMOVD"
            return op + " " + "$0" + ", " + args[0]
        }
        LZER => {
            op = "FMOVS"
            return op + " " + "$0" + ", " + args[0]
        }
        STD | STDY | STE | STEY => {
            when inst.op is {
                STD | STDY => {
                    op = "FMOVD"
                }
                STE | STEY => {
                    op = "FMOVS"
                }
            }
        }
        LGHI | LLILH | LLIHL | LLIHH | LGFI | LLILF | LLIHF => {
            when inst.op is {
                LGFI => {
                    op = "MOVW"
                }
                LGHI => {
                    let (num, mutable err) = strconv::parse_int(args[1][1..], 10, 16)
                    if err != nil {
                        return fmt::sprintf("plan9Arg: error in converting ParseInt:%s", err)
                    }
                    if num == ((num as int8) as int64) {
                        op = "MOVB"
                    } else {
                        op = "MOVH"
                    }
                }
                _ => {
                    op = "MOVD"
                }
            }
            (args[0], args[1]) = (args[1], args[0])
        }
        ARK | AGRK | ALGRK => {
            when inst.op is {
                ARK => {
                    op = "ADDW"
                }
                AGRK => {
                    op = "ADD"
                }
                ALGRK => {
                    op = "ADDC"
                }
            }
            if args[0] == args[1] {
                (args[0], args[1]) = (args[2], args[0])
                args = args[..<2]
            } else {
                (args[0], args[2]) = (args[2], args[0])
            }
        }
        AGHIK | AHIK | ALGHSIK => {
            let (num_1, mutable err_1) = strconv::parse_int(args[2][1..], 10, 32)
            if err_1 != nil {
                return fmt::sprintf("plan9Arg: error in converting ParseInt:%s", err_1)
            }
            when inst.op is {
                AGHIK => {
                    if num_1 < 0 {
                        op = "SUB"
                        args[2] = args[2][..<1] + args[2][2..]
                    } else {
                        op = "ADD"
                    }
                }
                AHIK => {
                    op = "ADDW"
                }
                ALGHSIK => {
                    if num_1 < 0 {
                        op = "SUBC"
                        args[2] = args[2][..<1] + args[2][2..]
                    } else {
                        op = "ADDC"
                    }
                }
            }
            (args[0], args[2]) = (args[2], args[0])
        }
        AGHI | AHI | AGFI | AFI | AR | ALCGR => {
            let (num_2, mutable err_2) = strconv::parse_int(args[1][1..], 10, 32)
            if err_2 != nil {
                return fmt::sprintf("plan9Arg: error in converting ParseInt:%s", err_2)
            }
            when inst.op is {
                AGHI | AGFI => {
                    if num_2 < 0 {
                        op = "SUB"
                        args[1] = args[1][..<1] + args[1][2..]
                    } else {
                        op = "ADD"
                    }
                }
                AHI | AFI | AR => {
                    op = "ADDW"
                }
                ALCGR => {
                    op = "ADDE"
                }
            }
            (args[0], args[1]) = (args[1], args[0])
        }
        AEBR | ADBR | DDBR | DEBR | MDBR | MEEBR | SDBR | SEBR | LPDBR | LNDBR | LPDFR | LNDFR | LCDFR | LCEBR | LEDBR | LDEBR | SQDBR | SQEBR => {
            when inst.op is {
                AEBR => {
                    op = "FADDS"
                }
                ADBR => {
                    op = "FADD"
                }
                DDBR => {
                    op = "FDIV"
                }
                DEBR => {
                    op = "FDIVS"
                }
                MDBR => {
                    op = "FMUL"
                }
                MEEBR => {
                    op = "FMULS"
                }
                SDBR => {
                    op = "FSUB"
                }
                SEBR => {
                    op = "FSUBS"
                }
                LPDBR => {
                    op = "FABS"
                }
                LNDBR => {
                    op = "FNABS"
                }
                LCDFR => {
                    op = "FNEG"
                }
                LCEBR => {
                    op = "FNEGS"
                }
                SQDBR => {
                    op = "FSQRT"
                }
                SQEBR => {
                    op = "FSQRTS"
                }
            }
            (args[0], args[1]) = (args[1], args[0])
        }
        SR | SGR | SLGR | SLFI => {
            when inst.op is {
                SR | SLFI => {
                    op = "SUBW"
                }
                SGR => {
                    op = "SUB"
                }
                SLGR => {
                    op = "SUBC"
                }
            }
            (args[0], args[1]) = (args[1], args[0])
        }
        SGRK | SLGRK | SRK => {
            when inst.op is {
                SGRK => {
                    op = "SUB"
                }
                SLGRK => {
                    op = "SUBC"
                }
                SRK => {
                    op = "SUBW"
                }
            }
            if args[0] == args[1] {
                (args[0], args[1]) = (args[2], args[0])
                args = args[..<2]
            } else {
                (args[0], args[2]) = (args[2], args[0])
            }
        }
        SLBGR => {
            op = "SUBE"
            (args[0], args[1]) = (args[1], args[0])
        }
        MADBR => {
            op = "FMADD"
            (args[0], args[1], args[2]) = (args[1], args[2], args[0])
        }
        VFM => {
            op = "WFMDB"
            (args[0], args[1], args[2]) = (args[1], args[2], args[0])
            args = args[0..<3]
        }
        VFS => {
            op = "WFSDB"
            (args[0], args[2]) = (args[2], args[0])
            args = args[0..<3]
        }
        MSGFR | MHI | MSFI | MSGFI => {
            when inst.op is {
                MSGFR | MHI | MSFI => {
                    op = "MULLW"
                }
                MSGFI => {
                    op = "MULLD"
                }
            }
            (args[0], args[1]) = (args[1], args[0])
        }
        NGR | NR | NILL | NILF | NILH | OGR | OR | OILL | OILF | OILH | XGR | XR | XILF => {
            op = bitwise_op(inst.op)
            (args[0], args[1]) = (args[1], args[0])
            when inst.op is {
                NILL => {
                    if (assert_as<Sign16>(inst.args[1]) as integer) < 0 {
                        op = "ANDW"
                    }
                }
                NILF => {
                    if (assert_as<Sign32>(inst.args[1]) as integer) < 0 {
                        op = "AND"
                    }
                }
                OILF => {
                    if (assert_as<Sign32>(inst.args[1]) as integer) < 0 {
                        op = "ORW"
                    }
                }
                XILF => {
                    if (assert_as<Sign32>(inst.args[1]) as integer) < 0 {
                        op = "XORW"
                    }
                }
            }
        }
        NGRK | NRK | OGRK | ORK | XGRK | XRK => {
            op = bitwise_op(inst.op)
            (args[0], args[1], args[2]) = (args[1], args[2], args[0])
        }
        SLLG | SRLG | SLLK | SRLK | RLL | RLLG | SRAK | SRAG => {
            when inst.op is {
                SLLG => {
                    op = "SLD"
                }
                SRLG => {
                    op = "SRD"
                }
                SLLK => {
                    op = "SLW"
                }
                SRLK => {
                    op = "SRW"
                }
                SRAK => {
                    op = "SRAW"
                }
                SRAG => {
                    op = "SRAD"
                }
            }
            (args[0], args[2]) = (args[2], args[0])
        }
        TRAP2 | SVC => {
            op = "SYSALL"
        }
        CR | CLR | CGR | CLGR | KDBR | CDBR | CEBR | CGHI | CHI | CGFI | CLGFI | CFI | CLFI => {
            when inst.op is {
                CGHI | CGFI | CGR => {
                    op = "CMP"
                }
                CHI | CFI | CR => {
                    op = "CMPW"
                }
                CLGFI | CLGR => {
                    op = "CMPU"
                }
                CLFI | CLR => {
                    op = "CMPWU"
                }
                CDBR => {
                    op = "FCMPU"
                }
                KDBR => {
                    op = "FCMPO"
                }
            }
        }
        CEFBRA | CDFBRA | CEGBRA | CDGBRA | CELFBR | CDLFBR | CELGBR | CDLGBR | CFEBRA | CFDBRA | CGEBRA | CGDBRA | CLFEBR | CLFDBR | CLGEBR | CLGDBR => {
            (args[0], args[1]) = (args[2], args[0])
            args = args[..<2]
        }
        CGRJ | CGIJ => {
            let (mask, mutable err_3) = strconv::atoi(args[2][1..])
            if err_3 != nil {
                return fmt::sprintf("GoSyntax: error in converting Atoi:%s", err_3)
            }
            let mutable check: boolean = false
            when mask & 0xf is {
                2 => {
                    op = "CMPBGT"
                    check = true
                }
                4 => {
                    op = "CMPBLT"
                    check = true
                }
                6 => {
                    op = "CMPBNE"
                    check = true
                }
                8 => {
                    op = "CMPBEQ"
                    check = true
                }
                10 => {
                    op = "CMPBGE"
                    check = true
                }
                12 => {
                    op = "CMPBLE"
                    check = true
                }
            }
            if check {
                args[2] = args[3]
                args = args[..<3]
            }
        }
        CLGRJ | CLGIJ => {
            let (mask_1, mutable err_4) = strconv::atoi(args[2][1..])
            if err_4 != nil {
                return fmt::sprintf("GoSyntax: error in converting Atoi:%s", err_4)
            }
            let mutable check_1: boolean = false
            when mask_1 & 0xf is {
                2 => {
                    op = "CMPUBGT"
                    check_1 = true
                }
                4 => {
                    op = "CMPUBLT"
                    check_1 = true
                }
                7 => {
                    op = "CMPUBNE"
                    check_1 = true
                }
                8 => {
                    op = "CMPUBEQ"
                    check_1 = true
                }
                10 => {
                    op = "CMPUBGE"
                    check_1 = true
                }
                12 => {
                    op = "CMPUBLE"
                    check_1 = true
                }
            }
            if check_1 {
                args[2] = args[3]
                args = args[..<3]
            }
        }
        CLRJ | CRJ | CIJ | CLIJ => {
            (args[0], args[1], args[2]) = (args[2], args[0], args[1])
        }
        BRC | BRCL => {
            let (mask_2, mutable err_5) = strconv::atoi(args[0][1..])
            if err_5 != nil {
                return fmt::sprintf("GoSyntax: error in converting Atoi:%s", err_5)
            }
            let (op_str, mutable check_2) = branch_relative_op(mask_2, inst.op)
            if op_str != "" {
                op = op_str
            }
            if check_2 {
                args[0] = args[1]
                args = args[..<1]
            }
        }
        BCR => {
            let (mask_3, mutable err_6) = strconv::atoi(args[0][1..])
            if err_6 != nil {
                return fmt::sprintf("GoSyntax: error in converting Atoi:%s", err_6)
            }
            let op_str_1 = branch_on_condition_op(mask_3, inst.op)
            if op_str_1 != "" {
                op = op_str_1
            }
            if (op == "SYNC") or (op == "NOPH") {
                return op
            }
            if op == "RET" {
                args = args[..<0]
                return op
            }
        }
        LOCGR => {
            let (mask_4, mutable err_7) = strconv::atoi(args[2][1..])
            if err_7 != nil {
                return fmt::sprintf("GoSyntax: error in converting Atoi:%s", err_7)
            }
            let mutable check_3: boolean = false
            when mask_4 & 0xf is {
                2 => {
                    op = "MOVDGT"
                    check_3 = true
                }
                4 => {
                    op = "MOVDLT"
                    check_3 = true
                }
                7 => {
                    op = "MOVDNE"
                    check_3 = true
                }
                8 => {
                    op = "MOVDEQ"
                    check_3 = true
                }
                10 => {
                    op = "MOVDGE"
                    check_3 = true
                }
                12 => {
                    op = "MOVDLE"
                    check_3 = true
                }
            }
            if check_3 {
                (args[0], args[1]) = (args[1], args[0])
                args = args[..<2]
            } else {
                (args[0], args[2]) = (args[2], args[0])
            }
        }
        BRASL => {
            op = "CALL"
            args[0] = args[1]
            args = args[..<1]
        }
        X | XY | XG => {
            when inst.op is {
                X | XY => {
                    op = "XORW"
                }
                XG => {
                    op = "XOR"
                }
            }
        }
        N | NY | NG | O | OY | OG | XC | NC | OC | MVC | MVCIN | CLC => {
            when inst.op is {
                N | NY => {
                    op = "ANDW"
                }
                NG => {
                    op = "AND"
                }
                O | OY => {
                    op = "ORW"
                }
                OG => {
                    op = "OR"
                }
            }
            (args[0], args[1]) = (args[1], args[0])
        }
        S | SY | SLBG | SLG | SG => {
            when inst.op is {
                S | SY => {
                    op = "SUBW"
                }
                SLBG => {
                    op = "SUBE"
                }
                SLG => {
                    op = "SUBC"
                }
                SG => {
                    op = "SUB"
                }
            }
            (args[0], args[1]) = (args[1], args[0])
        }
        MSG | MSY | MS => {
            when inst.op is {
                MSG => {
                    op = "MULLD"
                }
                MSY | MS => {
                    op = "MULLW"
                }
            }
        }
        A | AY | ALCG | ALG | AG => {
            when inst.op is {
                A | AY => {
                    op = "ADDW"
                }
                ALCG => {
                    op = "ADDE"
                }
                ALG => {
                    op = "ADDC"
                }
                AG => {
                    op = "ADD"
                }
            }
            (args[0], args[1]) = (args[1], args[0])
        }
        RISBG | RISBGN | RISBHG | RISBLG | RNSBG | RXSBG | ROSBG => {
            when inst.op is {
                RNSBG | RXSBG | ROSBG => {
                    let (num_3, mutable err_8) = strconv::atoi(args[2][1..])
                    if err_8 != nil {
                        return fmt::sprintf("GoSyntax: error in converting Atoi:%s", err_8)
                    }
                    if ((num_3 >> 7) & 0x1) != 0 {
                        op = op + "T"
                    }
                }
                RISBG | RISBGN | RISBHG | RISBLG => {
                    let (num_4, mutable err_9) = strconv::atoi(args[3][1..])
                    if err_9 != nil {
                        return fmt::sprintf("GoSyntax: error in converting Atoi:%s", err_9)
                    }
                    if ((num_4 >> 7) & 0x1) != 0 {
                        op = op + "Z"
                    }
                }
            }
            if args.length() == 5 {
                (args[0], args[1], args[2], args[3], args[4]) = (args[2], args[3], args[4], args[1], args[0])
            } else {
                (args[0], args[1], args[2], args[3]) = (args[2], args[3], args[1], args[0])
            }
        }
        VEC | VECL | VCLZ | VCTZ | VREPI | VPOPCT => {
            let (mask_5, mutable err_10) = strconv::atoi(args[2][1..])
            if err_10 != nil {
                return fmt::sprintf("GoSyntax: error in converting Atoi for %q:%s", op, err_10)
            }
            let val = mask_5 & 0x7
            if (val >= 0) and (val < 4) {
                op = op + vector_size[val]
                args = args[..<2]
            } else {
                return fmt::sprintf("specification exception is recognized for %q with mask value: %v \n", op, mask_5)
            }
            when inst.op is {
                VCLZ | VCTZ | VREPI | VPOPCT => {
                    (args[0], args[1]) = (args[1], args[0])
                }
                _ => {
                }
            }
        }
        VA | VS | VACC | VAVG | VAVGL | VMX | VMXL | VMN | VMNL | VGFM | VGM | VREP | VERLLV | VESLV | VSCBI | VSUM | VSUMG | VSUMQ | VMH | VMLH | VML | VME | VMLE | VMO | VMLO => {
            let (mask_6, mutable err_11) = strconv::atoi(args[3][1..])
            if err_11 != nil {
                return fmt::sprintf("GoSyntax: error in converting Atoi:%s", err_11)
            }
            let val_1 = mask_6 & 0x7
            when inst.op is {
                VA | VS | VACC | VSCBI => {
                    if (val_1 >= 0) and (val_1 < 5) {
                        if args[0] == args[2] {
                            (args[0], args[1]) = (args[1], args[0])
                            args = args[..<2]
                        } else if inst.op == VS {
                            if args[0] == args[1] {
                                args[0] = args[2]
                                args = args[..<2]
                            } else {
                                (args[0], args[2]) = (args[2], args[0])
                                args = args[..<3]
                            }
                        } else {
                            (args[0], args[1], args[2]) = (args[1], args[2], args[0])
                            args = args[..<3]
                        }
                        op = op + vector_size[val_1]
                    } else {
                        return fmt::sprintf("specification exception is recognized for %q with mask value: %v \n", op, mask_6)
                    }
                }
                VAVG | VAVGL | VMX | VMXL | VMN | VMNL | VGFM | VGM => {
                    if (val_1 >= 0) and (val_1 < 4) {
                        op = op + vector_size[val_1]
                        (args[0], args[1], args[2]) = (args[1], args[2], args[0])
                        args = args[..<3]
                    } else {
                        return fmt::sprintf("specification exception is recognized for %q with mask value: %v \n", op, mask_6)
                    }
                }
                VREP | VERLLV | VESLV => {
                    if (val_1 >= 0) and (val_1 < 4) {
                        op = op + vector_size[val_1]
                        (args[0], args[2]) = (args[2], args[0])
                        args = args[..<3]
                    } else {
                        return fmt::sprintf("specification exception is recognized for %q with mask value: %v \n", op, mask_6)
                    }
                }
                VSUM | VSUMG | VSUMQ => {
                    let mutable off: integer = 0
                    when inst.op is {
                        VSUM => {
                            off = 0
                        }
                        VSUMG => {
                            off = 1
                        }
                        VSUMQ => {
                            off = 2
                        }
                    }
                    if (val_1 > (-1 + off)) and (val_1 < (2 + off)) {
                        op = op + vector_size[val_1]
                    } else {
                        return fmt::sprintf("specification exception is recognized for %q with mask value: %v \n", op, mask_6)
                    }
                    args = args[..<3]
                }
                VML | VMH | VMLH | VME | VMLE | VMO | VMLO => {
                    if (val_1 >= 0) and (val_1 < 3) {
                        op = op + vector_size[val_1]
                    }
                    if (op == "VML") and (val_1 == 2) {
                        op = op + "W"
                    }
                    if args[0] == args[2] {
                        (args[0], args[1]) = (args[1], args[0])
                        args = args[..<2]
                    } else {
                        (args[0], args[1], args[2]) = (args[1], args[2], args[0])
                        args = args[..<3]
                    }
                }
            }
        }
        VGFMA | VERIM | VMAH | VMALH => {
            let (mask_7, mutable err_12) = strconv::atoi(args[4][1..])
            if err_12 != nil {
                return fmt::sprintf("GoSyntax: error in converting Atoi:%s", err_12)
            }
            let val_2 = mask_7 & 0x7
            args = args[..<4]
            let mutable off_1: integer = 0
            when inst.op is {
                VMAH | VMALH => {
                    off_1 = -1
                }
            }
            if (val_2 >= 0) and (val_2 < (4 + off_1)) {
                op = op + vector_size[val_2]
            } else {
                return fmt::sprintf("specification exception is recognized for %q with mask value: %v \n", op, mask_7)
            }
            when inst.op is {
                VGFMA | VMAH | VMALH => {
                    (args[0], args[1], args[2], args[3]) = (args[1], args[2], args[3], args[0])
                }
                _ => {
                    (args[0], args[3]) = (args[3], args[0])
                }
            }
        }
        VSTRC | VFAE | VFEE | VFENE => {
            let mutable off_2: uint8 = 0
            when inst.op is {
                VSTRC => {
                    off_2 = (1 as uint8)
                }
                _ => {
                    off_2 = (0 as uint8)
                }
            }
            let (m1, mutable err_13) = strconv::atoi(args[3 + off_2][1..])
            if err_13 != nil {
                return fmt::sprintf("GoSyntax: error in converting Atoi:%s", err_13)
            }
            let (m2, _tmp) = strconv::atoi(args[4 + off_2][1..])
            err_13 = _tmp
            if err_13 != nil {
                return fmt::sprintf("GoSyntax: error in converting Atoi:%s", err_13)
            }
            let index = m1 & 0x3
            if (index < 0) or (index > 2) {
                return fmt::sprintf("specification exception is recognized for %q with mask values: %v, %v \n", op, m1, m2)
            }
            when m2 is {
                0 => {
                    op = op + vector_size[index]
                }
                1 => {
                    op = op + vector_cs[index]
                }
                2 => {
                    op = op + "Z" + vector_size[index]
                }
                3 => {
                    op = op + "Z" + vector_cs[index]
                }
                _ => {
                    return fmt::sprintf("specification exception is recognized for %q with mask values: %v, %v \n", op, m1, m2)
                }
            }
            when inst.op is {
                VSTRC => {
                    (args[0], args[1], args[2], args[3]) = (args[1], args[2], args[3], args[0])
                }
                _ => {
                    (args[0], args[1], args[2]) = (args[1], args[2], args[0])
                }
            }
            args = args[..<3 + off_2]
        }
        VCEQ | VCH | VCHL => {
            let (m4, mutable err_14) = strconv::atoi(args[3][1..])
            if err_14 != nil {
                return fmt::sprintf("GoSyntax: %q error in converting Atoi:%s", op, err_14)
            }
            let (m5, _tmp_1) = strconv::atoi(args[4][1..])
            err_14 = _tmp_1
            if err_14 != nil {
                return fmt::sprintf("GoSyntax: %q error in converting Atoi:%s", op, err_14)
            }
            let val_3 = (m4 & 0x7)
            if m5 == 0 {
                if (val_3 >= 0) and (val_3 < 4) {
                    op = op + vector_size[val_3]
                    (args[0], args[1], args[2]) = (args[1], args[2], args[0])
                    args = args[..<3]
                } else {
                    return fmt::sprintf("specification exception is recognized for %q with mask(m4) value: %v \n", op, m4)
                }
            } else if m5 == 1 {
                if (val_3 >= 0) and (val_3 < 4) {
                    op = op + vector_cs[val_3]
                    (args[0], args[1], args[2]) = (args[1], args[2], args[0])
                    args = args[..<3]
                } else {
                    return fmt::sprintf("specification exception is recognized for %q with mask(m4) value: %v \n", op, m4)
                }
            } else {
                return fmt::sprintf("specification exception is recognized for %q with mask(m5) value: %v \n", op, m5)
            }
        }
        VFMA | VFMS | VMSL => {
            let (m5_1, mutable err_15) = strconv::atoi(args[4][1..])
            if err_15 != nil {
                return fmt::sprintf("GoSyntax: %q error in converting Atoi:%s", op, err_15)
            }
            let (m6, _tmp_2) = strconv::atoi(args[5][1..])
            err_15 = _tmp_2
            if err_15 != nil {
                return fmt::sprintf("GoSyntax: %q error in converting Atoi:%s", op, err_15)
            }
            when inst.op is {
                VMSL => {
                    if (m5_1 == 3) and (m6 == 8) {
                        op = op + "EG"
                    } else if (m5_1 == 3) and (m6 == 4) {
                        op = op + "OG"
                    } else if (m5_1 == 3) and (m6 == 12) {
                        op = op + "EOG"
                    } else if m5_1 == 3 {
                        op = op + "G"
                    }
                }
                _ => {
                    if (m5_1 == 0) and (m6 == 3) {
                        op = op + "DB"
                    } else if (m5_1 == 8) and (m6 == 3) {
                        op = "W" + op[1..] + "DB"
                    } else {
                        return fmt::sprintf("specification exception is recognized for %q with m5: %v m6: %v \n", op, m5_1, m6)
                    }
                }
            }
            (args[0], args[1], args[2], args[3]) = (args[1], args[2], args[3], args[0])
            args = args[..<4]
        }
        VFCE | VFCH | VFCHE => {
            let (m4_1, mutable err_16) = strconv::atoi(args[3][1..])
            if err_16 != nil {
                return fmt::sprintf("GoSyntax: %q error in converting Atoi:%s", op, err_16)
            }
            let (m5_2, _tmp_3) = strconv::atoi(args[4][1..])
            err_16 = _tmp_3
            if err_16 != nil {
                return fmt::sprintf("GoSyntax: %q error in converting Atoi:%s", op, err_16)
            }
            let (m6_1, _tmp_4) = strconv::atoi(args[5][1..])
            err_16 = _tmp_4
            if err_16 != nil {
                return fmt::sprintf("GoSyntax: %q error in converting Atoi:%s", op, err_16)
            }
            if m5_2 == 0 {
                if (m4_1 == 3) and (m6_1 == 0) {
                    op = op + "DB"
                } else if (m4_1 == 3) and (m6_1 == 1) {
                    op = op + "DBS"
                } else {
                    return fmt::sprintf("specification exception is recognized for %q with m4: %v, m6: %v \n", op, m4_1, m6_1)
                }
            } else if m5_2 == 8 {
                if (m4_1 == 3) and (m6_1 == 0) {
                    op = "W" + op[1..] + "DB"
                } else if (m4_1 == 3) and (m6_1 == 1) {
                    op = "W" + op[1..] + "DBS"
                } else {
                    return fmt::sprintf("specification exception is recognized for %q with m4: %v, m6: %v \n", op, m4_1, m6_1)
                }
            } else {
                return fmt::sprintf("specification exception is recognized for %q with m5: %v \n", op, m5_2)
            }
            (args[0], args[1], args[2]) = (args[1], args[2], args[0])
            args = args[..<3]
        }
        VFTCI => {
            let (m4_2, mutable err_17) = strconv::atoi(args[3][1..])
            if err_17 != nil {
                return fmt::sprintf("GoSyntax: %q error in converting Atoi:%s", op, err_17)
            }
            let (m5_3, _tmp_5) = strconv::atoi(args[4][1..])
            err_17 = _tmp_5
            if err_17 != nil {
                return fmt::sprintf("GoSyntax: %q error in converting Atoi:%s", op, err_17)
            }
            let val_4 = (m4_2 & 0x7)
            if m5_3 == 0 {
                when val_4 is {
                    2 => {
                        op = op + "SB"
                    }
                    3 => {
                        op = op + "DB"
                    }
                    _ => {
                        return fmt::sprintf("specification exception is recognized for %q with mask(m4) value: %v \n", op, m4_2)
                    }
                }
            } else if m5_3 == 8 {
                when val_4 is {
                    2 => {
                        op = "W" + op[1..] + "SB"
                    }
                    3 => {
                        op = "W" + op[1..] + "DB"
                    }
                    4 => {
                        op = "W" + op[1..] + "XB"
                    }
                    _ => {
                        return fmt::sprintf("specification exception is recognized for %q with mask(m4) value: %v \n", op, m4_2)
                    }
                }
            } else {
                return fmt::sprintf("specification exception is recognized for %q with mask(m5) value: %v \n", op, m5_3)
            }
            (args[0], args[2]) = (args[2], args[0])
            args = args[..<3]
        }
        VAC | VACCC => {
            let (mask_8, mutable err_18) = strconv::atoi(args[4][1..])
            if err_18 != nil {
                return fmt::sprintf("GoSyntax: error in converting Atoi:%s", err_18)
            }
            if (mask_8 & 0x04) == 0 {
                return fmt::sprintf("specification exception is recognized for %q with mask value: %v \n", op, mask_8)
            }
            op = op + "Q"
            (args[0], args[1], args[2], args[3]) = (args[1], args[2], args[3], args[0])
            args = args[..<4]
        }
        VL | VLREP => {
            when inst.op is {
                VL => {
                    (args[0], args[1]) = (args[1], args[0])
                }
                VLREP => {
                    (args[0], args[1]) = (args[1], args[0])
                    let (mask_9, mutable err_19) = strconv::atoi(args[2][1..])
                    if err_19 != nil {
                        return fmt::sprintf("GoSyntax: error in converting Atoi:%s", err_19)
                    }
                    if (mask_9 >= 0) and (mask_9 < 4) {
                        op = op + vector_size[mask_9]
                    }
                }
            }
            args = args[..<2]
        }
        VST | VSTEB | VSTEH | VSTEF | VSTEG | VLEB | VLEH | VLEF | VLEG => {
            let (m, mutable err_20) = strconv::atoi(args[2][1..])
            if err_20 != nil {
                return fmt::sprintf("GoSyntax: error in converting Atoi:%s", err_20)
            }
            when inst.op is {
                VST => {
                    if (m == 0) or ((m > 2) and (m < 5)) {
                        args = args[..<2]
                    } else {
                        return fmt::sprintf("specification exception is recognized for %q with mask value: %v \n", op, m)
                    }
                }
                VLEB | VLEH | VLEF | VLEG => {
                    (args[0], args[2]) = (args[2], args[0])
                }
                _ => {
                    (args[0], args[1], args[2]) = (args[2], args[0], args[1])
                }
            }
        }
        VSTM | VSTL | VESL | VESRA | VLM | VERLL | VLVG => {
            when inst.op is {
                VSTM | VLM => {
                    let (m_1, mutable err_21) = strconv::atoi(args[3][1..])
                    if err_21 != nil {
                        return fmt::sprintf("GoSyntax: error in converting Atoi:%s", err_21)
                    }
                    if not ((m_1 == 0) or ((m_1 > 2) and (m_1 < 5))) {
                        return fmt::sprintf("specification exception is recognized for %q with mask value: %v \n", op, m_1)
                    }
                    if inst.op == VLM {
                        (args[0], args[1], args[2]) = (args[2], args[0], args[1])
                    }
                    args = args[..<3]
                }
                VESL | VESRA | VERLL | VLVG => {
                    let (m_2, mutable err_22) = strconv::atoi(args[3][1..])
                    if err_22 != nil {
                        return fmt::sprintf("GoSyntax: error in converting Atoi:%s", err_22)
                    }
                    if (m_2 >= 0) and (m_2 < 4) {
                        op = op + vector_size[m_2]
                    } else {
                        return fmt::sprintf("specification exception is recognized for %q with mask value: %v \n", op, m_2)
                    }
                    when inst.op is {
                        VLVG => {
                            (args[0], args[2]) = (args[2], args[0])
                            args = args[..<3]
                        }
                        _ => {
                            if args[0] == args[1] {
                                args[0] = args[2]
                                args = args[..<2]
                                break
                            }
                            (args[0], args[2]) = (args[2], args[0])
                            args = args[..<3]
                        }
                    }
                }
                VSTL => {
                    (args[0], args[1]) = (args[1], args[0])
                    args = args[..<3]
                }
            }
        }
        VGBM => {
            let (val_5, mutable err_23) = strconv::atoi(args[1][1..])
            if err_23 != nil {
                return fmt::sprintf("GoSyntax: error in converting Atoi:%s", err_23)
            }
            if val_5 == 0 {
                op = "VZERO"
                args = args[..<1]
            } else if val_5 == 0xffff {
                op = "VONE"
                args = args[..<1]
            } else {
                (args[0], args[1]) = (args[1], args[0])
                args = args[..<2]
            }
        }
        VN | VNC | VO | VX | VNO => {
            if args[0] == args[2] {
                args = args[..<2]
                (args[0], args[1]) = (args[1], args[0])
            } else {
                (args[0], args[1], args[2]) = (args[1], args[2], args[0])
            }
            if op == "VNO" {
                op = op + "T"
            }
        }
        VGEG | VGEF | VSCEG | VSCEF => {
            (args[0], args[2]) = (args[2], args[0])
        }
    }
    if args != nil {
        op += " " + strings::join(args, ", ")
    }
    return op
}

// This function returns corresponding extended mnemonic for the given
// branch on relative mnemonic.
function branch_relative_op(mask: integer, opconst: Op) -> (string, boolean) {
    let mutable op: string = ""
    _ = op
    let mutable check: boolean = false
    _ = check
    when mask & 0xf is {
        1 => {
            op = "BVS"
            check = true
        }
        2 => {
            op = "BGT"
            check = true
        }
        4 => {
            op = "BLT"
            check = true
        }
        5 => {
            op = "BLTU"
            check = true
        }
        7 => {
            op = "BNE"
            check = true
        }
        8 => {
            op = "BEQ"
            check = true
        }
        10 => {
            op = "BGE"
            check = true
        }
        12 => {
            op = "BLE"
            check = true
        }
        13 => {
            op = "BLEU"
            check = true
        }
        15 => {
            op = "BR"
            check = true
        }
    }
    return (op, check)
}

// This function returns corresponding extended mnemonic for the given
// brach on condition mnemonic.
function branch_on_condition_op(mask: integer, opconst: Op) -> string {
    let mutable op: string = ""
    _ = op
    when mask & 0xf is {
        0 => {
            op = "NOPH"
        }
        14 => {
            op = "SYNC"
        }
        15 => {
            op = "RET"
        }
    }
    return op
}

// This function returns corresponding plan9 mnemonic for the native bitwise mnemonic.
function bitwise_op(op: Op) -> string {
    let mutable ret: string = ""
    when op is {
        NGR | NGRK | NILL => {
            ret = "AND"
        }
        NR | NRK | NILH | NILF => {
            ret = "ANDW"
        }
        OGR | OGRK | OILF => {
            ret = "OR"
        }
        OR | ORK | OILH | OILL => {
            ret = "ORW"
        }
        XGR | XGRK | XILF => {
            ret = "XOR"
        }
        XR | XRK => {
            ret = "XORW"
        }
    }
    return ret
}

// This function parses memory operand of type D(B)
function mem_operand(mutable args: [string]) -> string {
    if (args[0] != "") and (args[1] != "") {
        args[0] = fmt::sprintf("%s(%s)", args[0], args[1])
    } else if args[0] != "" {
        args[0] = fmt::sprintf("$%s", args[0])
    } else if args[1] != "" {
        args[0] = fmt::sprintf("(%s)", args[1])
    } else {
        args[0] = ""
    }
    return args[0]
}

// This function parses memory operand of type D(X,B)
function mem_operandx(mutable args: [string]) -> string {
    if (args[1] != "") and (args[2] != "") {
        args[1] = fmt::sprintf("(%s)(%s*1)", args[2], args[1])
    } else if args[1] != "" {
        args[1] = fmt::sprintf("(%s)", args[1])
    } else if args[2] != "" {
        args[1] = fmt::sprintf("(%s)", args[2])
    } else if args[0] != "" {
        args[1] = ""
    }
    if (args[0] != "") and (args[1] != "") {
        args[0] = fmt::sprintf("%s%s", args[0], args[1])
    } else if args[0] != "" {
        args[0] = fmt::sprintf("$%s", args[0])
    } else if args[1] != "" {
        args[0] = fmt::sprintf("%s", args[1])
    } else {
        args[0] = ""
    }
    return args[0]
}

// This function parses memory operand of type D(V,B)
function mem_operandv(mutable args: [string]) -> string {
    if (args[1] != "") and (args[2] != "") {
        args[1] = fmt::sprintf("(%s)(%s*1)", args[2], args[1])
    } else if args[1] != "" {
        args[1] = fmt::sprintf("(%s*1)", args[1])
    } else if args[2] != "" {
        args[1] = fmt::sprintf("(%s)", args[2])
    } else if args[0] != "" {
        args[1] = ""
    }
    if (args[0] != "") and (args[1] != "") {
        args[0] = fmt::sprintf("%s%s", args[0], args[1])
    } else if args[0] != "" {
        args[0] = fmt::sprintf("$%s", args[0])
    } else if args[1] != "" {
        args[0] = fmt::sprintf("%s", args[1])
    } else {
        args[0] = ""
    }
    return args[0]
}

// This function parses memory operand of type D(L,B)
function mem_operandl(mutable args: [string]) -> (string, string) {
    if (args[0] != "") and (args[2] != "") {
        args[0] = fmt::sprintf("%s(%s)", args[0], args[2])
    } else if args[2] != "" {
        args[0] = fmt::sprintf("(%s)", args[2])
    } else {
        args[0] = fmt::sprintf("%s", args[0])
    }
    return (args[0], args[1])
}

// plan9Arg formats arg (which is the argIndex's arg in inst) according to Plan 9 rules.
// NOTE: because Plan9Syntax is the only caller of this func, and it receives a copy
// of inst, it's ok to modify inst.Args here.
function plan9_arg(inst: &Inst, pc: uint64, symname: (uint64) -> (string, uint64), arg: Arg) -> string {
    when arg is {
        Reg => {
            if arg == R13 {
                return "g"
            }
            return strings::to_upper(arg.string(pc)[1..])
        }
        Base => {
            if arg == R13 {
                return "g"
            }
            let s = arg.string(pc)
            if s != "" {
                return strings::to_upper(s[1..<s.length() - 1])
            }
            return "R0"
        }
        Index => {
            if arg == R13 {
                return "g"
            }
            let s_1 = arg.string(pc)
            if s_1 != "" {
                return strings::to_upper(s_1[1..])
            }
            return ""
        }
        VReg => {
            return strings::to_upper(arg.string(pc)[1..])
        }
        Disp20 | Disp12 => {
            let numstr = arg.string(pc)
            let (mutable num, err) = strconv::atoi(numstr[..<numstr.length()])
            if err != nil {
                return fmt::sprintf("plan9Arg: error in converting Atoi:%s", err)
            }
            if num == 0 {
                return ""
            } else {
                return strconv::itoa(num)
            }
        }
        RegIm12 | RegIm16 | RegIm24 | RegIm32 => {
            let (addr, err_1) = strconv::parse_uint(arg.string(pc)[2..], 16, 64)
            if err_1 != nil {
                return fmt::sprintf("plan9Arg: error in converting ParseUint:%s", err_1)
            }
            let mutable off = ((addr - pc) as integer)
            let (s_2, base) = symname(addr)
            if (s_2 != "") and (addr == base) {
                return fmt::sprintf("%s(SB)", s_2)
            }
            off = off / inst.len
            return fmt::sprintf("%v(PC)", off)
        }
        Imm | Sign8 | Sign16 | Sign32 => {
            let mutable num_imm = arg.string(pc)
            when arg is {
                Sign32 | Sign16 | Imm => {
                    let (mutable num_1, err_2) = strconv::parse_int(num_imm, 10, 64)
                    if err_2 != nil {
                        return fmt::sprintf("plan9Arg: error in converting ParseInt:%s", err_2)
                    }
                    when inst.op is {
                        LLIHF => {
                            num_1 = num_1 << 32
                        }
                        LLILH => {
                            num_1 = num_1 << 16
                        }
                        NILH => {
                            num_1 = (num_1 << 16) | (0xFFFF as int64)
                        }
                        OILH => {
                            num_1 = num_1 << 16
                        }
                    }
                    num_imm = fmt::sprintf("%d", num_1)
                }
            }
            return fmt::sprintf("$%s", num_imm)
        }
        Mask | Len => {
            let mutable num_2 = arg.string(pc)
            return fmt::sprintf("$%s", num_2)
        }
    }
    return fmt::sprintf("???(%v)", arg)
}

// It checks any 2 args of given instructions to swap or not
function reverse_operand_order(op: Op) -> boolean {
    when op is {
        LOCR | MLGR => {
            return true
        }
        LTEBR | LTDBR | LCDBR | LGDR => {
            return true
        }
        VLEIB | VLEIH | VLEIF | VLEIG | VPDI => {
            return true
        }
        VSLDB => {
            return true
        }
    }
    return false
}

// It checks whether to reverse all the args of given mnemonic or not
function reverse_all_operands(op: Op) -> boolean {
    when op is {
        VLVGP => {
            return true
        }
        VSEL | VPERM => {
            return true
        }
    }
    return false
}
