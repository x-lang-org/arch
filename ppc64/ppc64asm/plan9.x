// Copyright 2015 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module ppc64asm

import fmt
import strings

// GoSyntax returns the Go assembler syntax for the instruction.
// The pc is the program counter of the first instruction, used for expanding
// PC-relative addresses into absolute ones.
// The symname function queries the symbol table for the program
// being disassembled. It returns the name and base address of the symbol
// containing the target, if any; otherwise it returns "", 0.
export function go_syntax(inst: Inst, pc: uint64, mutable symname: (uint64) -> (string, uint64)) -> string {
    if symname == nil {
        symname = function(_: uint64) -> (string, uint64) {
            return ("", 0)
        }
    }
    if (inst.op == 0) and (inst.enc == 0) {
        return "WORD $0"
    } else if inst.op == 0 {
        return "?"
    }
    let mutable args: [string] = nil
    for (i, a) in inst.args[..] {
        if a == nil {
            break
        }
        {
            let s = plan9_arg(&inst, i, pc, a, symname)
            if s != "" {
                args = args.appending(s)
            }
        }
    }
    let mutable op: string = ""
    op = plan9_op_map[inst.op]
    if op == "" {
        op = strings::to_upper(inst.op.string())
        if op[op.length() - 1] == '.' {
            op = op[..<op.length() - 1] + "CC"
        }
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
                    if (inst.op == COPY) or (inst.op == PASTECC) {
                        return op + " " + args[0] + "," + args[1]
                    }
                    return op + " " + args[1] + "," + args[0]
                }
                3 => {
                    if reverse_operand_order(inst.op) {
                        return op + " " + args[2] + "," + args[1] + "," + args[0]
                    }
                }
                4 => {
                    if reverse_middle_ops(inst.op) {
                        return op + " " + args[1] + "," + args[3] + "," + args[2] + "," + args[0]
                    }
                }
            }
            args = args.appending(args[0])
            return op + " " + strings::join(args[1..], ",")
        }
        PASTECC => {
            return op + " " + args[0] + "," + args[1] + "," + args[2]
        }
        SYNC => {
            if args[0] == "$1" {
                return "LWSYNC"
            }
            return "HWSYNC"
        }
        ISEL => {
            return "ISEL " + args[3] + "," + args[1] + "," + args[2] + "," + args[0]
        }
        STB | STBU | STH | STHU | STW | STWU | STD | STDU | STFD | STFDU | STFS | STFSU | STQ | HASHST | HASHSTP => {
            return op + " " + strings::join(args, ",")
        }
        FCMPU | FCMPO | CMPD | CMPDI | CMPLD | CMPLDI | CMPW | CMPWI | CMPLW | CMPLWI => {
            let crf = ((assert_as<CondReg>(inst.args[0]) - CR0) as integer)
            let mutable cmpstr = op + " " + args[1] + "," + args[2]
            if crf != 0 {
                cmpstr += "," + args[0]
            }
            return cmpstr
        }
        LIS => {
            return "ADDIS $0," + args[1] + "," + args[0]
        }
        STBX | STBUX | STHX | STHUX | STWX | STWUX | STDX | STDUX | STHBRX | STWBRX | STDBRX | STSWX | STFIWX => {
            return "MOV" + op[2..<op.length() - 1] + " " + args[0] + ",(" + args[2] + ")(" + args[1] + ")"
        }
        STDCXCC | STWCXCC | STHCXCC | STBCXCC => {
            return op + " " + args[0] + ",(" + args[2] + ")(" + args[1] + ")"
        }
        STXVX | STXVD2_X | STXVW4_X | STXVH8_X | STXVB16_X | STXSDX | STVX | STVXL | STVEBX | STVEHX | STVEWX | STXSIWX | STFDX | STFDUX | STFDPX | STFSX | STFSUX => {
            return op + " " + args[0] + ",(" + args[2] + ")(" + args[1] + ")"
        }
        STXV => {
            return op + " " + args[0] + "," + args[1]
        }
        STXVL | STXVLL => {
            return op + " " + args[0] + "," + args[1] + "," + args[2]
        }
        LWAX | LWAUX | LWZX | LHZX | LBZX | LDX | LHAX | LHAUX | LDARX | LWARX | LHARX | LBARX | LFDX | LFDUX | LFSX | LFSUX | LDBRX | LWBRX | LHBRX | LDUX | LWZUX | LHZUX | LBZUX => {
            if args[1] == "0" {
                return op + " (" + args[2] + ")," + args[0]
            }
            return op + " (" + args[2] + ")(" + args[1] + ")," + args[0]
        }
        LXVX | LXVD2_X | LXVW4_X | LXVH8_X | LXVB16_X | LVX | LVXL | LVSR | LVSL | LVEBX | LVEHX | LVEWX | LXSDX | LXSIWAX => {
            return op + " (" + args[2] + ")(" + args[1] + ")," + args[0]
        }
        LXV => {
            return op + " " + args[1] + "," + args[0]
        }
        LXVL | LXVLL => {
            return op + " " + args[1] + "," + args[2] + "," + args[0]
        }
        DCBT | DCBTST | DCBZ | DCBST | ICBI => {
            if (args[0] == "0") or (args[0] == "R0") {
                return op + " (" + args[1] + ")"
            }
            return op + " (" + args[1] + ")(" + args[0] + ")"
        }
        BCLR => {
            if ((assert_as<Imm>(inst.args[0]) as integer) & 20) == 20 {
                return "RET"
            }
            return op + " " + strings::join(args, ", ")
        }
        BC => {
            let bo = (assert_as<Imm>(inst.args[0]) as integer)
            let bi = ((assert_as<CondReg>(inst.args[1]) - COND0_LT) as integer)
            let bcname = cond_name[((bo & 0x8) >> 1) | (bi & 0x3)]
            if (bo & 0x17) == 4 {
                if bi >= 4 {
                    return fmt::sprintf("B%s CR%d,%s", bcname, bi >> 2, args[2])
                } else {
                    return fmt::sprintf("B%s %s", bcname, args[2])
                }
            }
            return op + " " + strings::join(args, ",")
        }
        BCCTR => {
            if ((assert_as<Imm>(inst.args[0]) as integer) & 20) == 20 {
                return "BR (CTR)"
            }
            return op + " " + strings::join(args, ", ")
        }
        BCCTRL => {
            if ((assert_as<Imm>(inst.args[0]) as integer) & 20) == 20 {
                return "BL (CTR)"
            }
            return op + " " + strings::join(args, ",")
        }
        BCA | BCL | BCLA | BCLRL | BCTAR | BCTARL => {
            return op + " " + strings::join(args, ",")
        }
    }
}

// plan9Arg formats arg (which is the argIndex's arg in inst) according to Plan 9 rules.
//
// NOTE: because Plan9Syntax is the only caller of this func, and it receives a copy
// of inst, it's ok to modify inst.Args here.
function plan9_arg(inst: &Inst, arg_index: integer, pc: uint64, arg: Arg, symname: (uint64) -> (string, uint64)) -> string {
    {
        let (_, ok) = try_as<Offset>(arg)
        if ok {
            if ((arg_index + 1) == inst.args.length()) or (inst.args[arg_index + 1] == nil) {
                panic(fmt::errorf("wrong table: offset not followed by register"))
            }
        }
    }
    when arg is {
        Reg as arg_1 => {
            if is_load_store_op(inst.op) and (arg_index == 1) and (arg_1 == R0) {
                return "0"
            }
            if arg_1 == R30 {
                return "g"
            }
            return strings::to_upper(arg_1.string())
        }
        CondReg as arg_1 => {
            if inst.op == ISEL {
                return fmt::sprintf("$%d", (arg_1 - COND0_LT))
            }
            let bit = ([string; 4]) { "LT", "GT", "EQ", "SO" }[(arg_1 - COND0_LT) % 4]
            if arg_1 <= COND0_SO {
                return bit
            } else if (arg_1 > COND0_SO) and (arg_1 <= COND7_SO) {
                return fmt::sprintf("CR%d%s", ((arg_1 - COND0_LT) as integer) / 4, bit)
            } else {
                return fmt::sprintf("CR%d", ((arg_1 - CR0) as integer))
            }
        }
        Imm as arg_1 => {
            return fmt::sprintf("$%d", arg_1)
        }
        SpReg as arg_1 => {
            when arg_1 is {
                8 => {
                    return "LR"
                }
                9 => {
                    return "CTR"
                }
            }
            return fmt::sprintf("SPR(%d)", (arg_1 as integer))
        }
        PCRel as arg_1 => {
            let addr = pc + ((arg_1 as int64) as uint64)
            let (s, base) = symname(addr)
            if (s != "") and (addr == base) {
                return fmt::sprintf("%s(SB)", s)
            }
            if (inst.op == BL) and (s != "") and ((addr - base) == 8) {
                return fmt::sprintf("%s+%d(SB)", s, addr - base)
            }
            return fmt::sprintf("%#x", addr)
        }
        Label as arg_1 => {
            return fmt::sprintf("%#x", (arg_1 as integer))
        }
        Offset as arg_1 => {
            let reg = assert_as<Reg>(inst.args[arg_index + 1])
            remove_arg(inst, arg_index + 1)
            if reg == R0 {
                return fmt::sprintf("%d(0)", (arg_1 as integer))
            }
            return fmt::sprintf("%d(R%d)", (arg_1 as integer), reg - R0)
        }
    }
    return fmt::sprintf("???(%v)", arg)
}

function reverse_middle_ops(op: Op) -> boolean {
    when op is {
        FMADD | FMADDCC | FMADDS | FMADDSCC | FMSUB | FMSUBCC | FMSUBS | FMSUBSCC | FNMADD | FNMADDCC | FNMADDS | FNMADDSCC | FNMSUB | FNMSUBCC | FNMSUBS | FNMSUBSCC | FSEL | FSELCC => {
            return true
        }
    }
    return false
}

function reverse_operand_order(op: Op) -> boolean {
    when op is {
        ADD | ADDC | ADDE | ADDCC | ADDCCC => {
            return true
        }
        MULLW | MULLWCC | MULHW | MULHWCC | MULLD | MULLDCC | MULHD | MULHDCC | MULLWO | MULLWOCC | MULHWU | MULHWUCC | MULLDO | MULLDOCC => {
            return true
        }
        DIVD | DIVDCC | DIVDU | DIVDUCC | DIVDE | DIVDECC | DIVDEU | DIVDEUCC | DIVDO | DIVDOCC | DIVDUO | DIVDUOCC => {
            return true
        }
        MODUD | MODSD | MODUW | MODSW => {
            return true
        }
        FADD | FADDS | FSUB | FSUBS | FMUL | FMULS | FDIV | FDIVS | FMADD | FMADDS | FMSUB | FMSUBS | FNMADD | FNMADDS | FNMSUB | FNMSUBS | FMULSCC => {
            return true
        }
        FADDCC | FADDSCC | FSUBCC | FMULCC | FDIVCC | FDIVSCC => {
            return true
        }
        OR | ORCC | ORC | ORCCC | AND | ANDCC | ANDC | ANDCCC | XOR | XORCC | NAND | NANDCC | EQV | EQVCC | NOR | NORCC => {
            return true
        }
        SLW | SLWCC | SLD | SLDCC | SRW | SRAW | SRWCC | SRAWCC | SRD | SRDCC | SRAD | SRADCC => {
            return true
        }
    }
    return false
}

// revCondMap maps a conditional register bit to its inverse, if possible.
let rev_cond_map = ({string: string}) { "LT": "GE", "GT": "LE", "EQ": "NE" }

// Lookup table to map BI[0:1] and BO[3] to an extended mnemonic for CR ops.
// Bits 0-1 map to a bit with a CR field, and bit 2 selects the inverted (0)
// or regular (1) extended mnemonic.
let cond_name = ([string]) { "GE", "LE", "NE", "NSO", "LT", "GT", "EQ", "SO" }

// plan9OpMap maps an Op to its Plan 9 mnemonics, if different than its GNU mnemonics.
let plan9_op_map = ({Op: string}) { LWARX: "LWAR", LDARX: "LDAR", LHARX: "LHAR", LBARX: "LBAR", LWAX: "MOVW", LHAX: "MOVH", LWAUX: "MOVWU", LHAU: "MOVHU", LHAUX: "MOVHU", LDX: "MOVD", LDUX: "MOVDU", LWZX: "MOVWZ", LWZUX: "MOVWZU", LHZX: "MOVHZ", LHZUX: "MOVHZU", LBZX: "MOVBZ", LBZUX: "MOVBZU", LDBRX: "MOVDBR", LWBRX: "MOVWBR", LHBRX: "MOVHBR", MCRF: "MOVFL", XORI: "XOR", ORI: "OR", ANDICC: "ANDCC", ANDC: "ANDN", ANDCCC: "ANDNCC", ADDEO: "ADDEV", ADDEOCC: "ADDEVCC", ADDO: "ADDV", ADDOCC: "ADDVCC", ADDMEO: "ADDMEV", ADDMEOCC: "ADDMEVCC", ADDCO: "ADDCV", ADDCOCC: "ADDCVCC", ADDZEO: "ADDZEV", ADDZEOCC: "ADDZEVCC", SUBFME: "SUBME", SUBFMECC: "SUBMECC", SUBFZE: "SUBZE", SUBFZECC: "SUBZECC", SUBFZEO: "SUBZEV", SUBFZEOCC: "SUBZEVCC", SUBF: "SUB", SUBFC: "SUBC", SUBFCC: "SUBCC", SUBFCCC: "SUBCCC", ORC: "ORN", ORCCC: "ORNCC", MULLWO: "MULLWV", MULLWOCC: "MULLWVCC", MULLDO: "MULLDV", MULLDOCC: "MULLDVCC", DIVDO: "DIVDV", DIVDOCC: "DIVDVCC", DIVDUO: "DIVDUV", DIVDUOCC: "DIVDUVCC", ADDI: "ADD", MULLI: "MULLD", SRADI: "SRAD", STBCXCC: "STBCCC", STWCXCC: "STWCCC", STDCXCC: "STDCCC", LI: "MOVD", LBZ: "MOVBZ", STB: "MOVB", LBZU: "MOVBZU", STBU: "MOVBU", LHZ: "MOVHZ", LHA: "MOVH", STH: "MOVH", LHZU: "MOVHZU", STHU: "MOVHU", LWZ: "MOVWZ", LWA: "MOVW", STW: "MOVW", LWZU: "MOVWZU", STWU: "MOVWU", LD: "MOVD", STD: "MOVD", LDU: "MOVDU", STDU: "MOVDU", LFD: "FMOVD", STFD: "FMOVD", LFS: "FMOVS", STFS: "FMOVS", LFDX: "FMOVD", STFDX: "FMOVD", LFDU: "FMOVDU", STFDU: "FMOVDU", LFDUX: "FMOVDU", STFDUX: "FMOVDU", LFSX: "FMOVS", STFSX: "FMOVS", LFSU: "FMOVSU", STFSU: "FMOVSU", LFSUX: "FMOVSU", STFSUX: "FMOVSU", CMPD: "CMP", CMPDI: "CMP", CMPW: "CMPW", CMPWI: "CMPW", CMPLD: "CMPU", CMPLDI: "CMPU", CMPLW: "CMPWU", CMPLWI: "CMPWU", MTSPR: "MOVD", MFSPR: "MOVD", B: "BR", BL: "CALL" }
