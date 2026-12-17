// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module x86asm

import fmt
import strings

export type SymLookup = (uint64) -> (string, uint64)

// GoSyntax returns the Go assembler syntax for the instruction.
// The syntax was originally defined by Plan 9.
// The pc is the program counter of the instruction, used for expanding
// PC-relative addresses into absolute ones.
// The symname function queries the symbol table for the program
// being disassembled. Given a target address it returns the name and base
// address of the symbol containing the target, if any; otherwise it returns "", 0.
export function go_syntax(inst: Inst, pc: uint64, mutable symname: SymLookup) -> string {
    if symname == nil {
        symname = function(_: uint64) -> (string, uint64) {
            return ("", 0)
        }
    }
    let mutable args: [string] = nil
    {
        let mutable i = inst.args.length() - 1
        while i >= 0 {
            let a = inst.args[i]
            if a == nil {
                i -= 1
                continue
            }
            args = args.appending(plan9_arg(&inst, pc, symname, a))
            i -= 1
        }
    }
    let mutable rep: string = ""
    let mutable last: Prefix = 0
    for p in inst.prefix {
        if (p == 0) or p.is_rex() or p.is_vex() or p.is_evex() {
            break
        }
        when {
            ((p & 0xFF00) == PREFIX_IMPLICIT) => {
                continue
            }
            ((p & 0xFF) == PREFIX_REP) => {
                rep = "REP; "
            }
            ((p & 0xFF) == PREFIX_REPN) => {
                rep = "REPNE; "
            }
            _ => {
                last = p
            }
        }
    }
    let mutable prefix = ""
    when last & 0xFF is {
        0 | 0x66 | 0x67 => {
        }
        _ => {
            prefix += last.string() + " "
        }
    }
    let mutable op = inst.op.string()
    if inst.op == MOVD {
        op = "MOVL"
    }
    {
        let condition = plan9_cmov[inst.op]
        if condition != "" {
            let mutable s = inst.data_size
            if inst.mem_bytes != 0 {
                s = inst.mem_bytes * 8
            }
            op = "CMOV"
            when s is {
                16 => {
                    op += "W"
                }
                32 => {
                    op += "L"
                }
                64 => {
                    op += "Q"
                }
            }
            op += condition
        } else if (inst.op == VFPCLASSPD) or (inst.op == VFPCLASSPS) or (inst.op == VCVTTPD2_DQ) or (inst.op == VCVTTPD2_UDQ) or (inst.op == VCVTTPD2_QQ) or (inst.op == VCVTTPD2_UQQ) or (inst.op == VCVTPD2_DQ) or (inst.op == VCVTPD2_UDQ) or (inst.op == VCVTPD2_QQ) or (inst.op == VCVTPD2_UQQ) or (inst.op == VCVTPD2_PS) {
            let mutable vex_l = 0
            let mutable is_evex = false
            for (i_1, p_1) in inst.prefix {
                if p_1.is_evex() and ((i_1 + 3) < inst.prefix.length()) and (inst.prefix[i_1 + 3] != 0) {
                    vex_l = (((inst.prefix[i_1 + 3] & 0xFF) >> 5) as integer) & 3
                    is_evex = true
                    break
                } else if p_1.is_vex() and ((i_1 + 2) < inst.prefix.length()) {
                    if (p_1 & 0xFF) == 0xC4 {
                        vex_l = (((inst.prefix[i_1 + 2] & 0xFF) >> 2) as integer) & 1
                    } else if (p_1 & 0xFF) == 0xC5 {
                        vex_l = (((inst.prefix[i_1 + 1] & 0xFF) >> 2) as integer) & 1
                    }
                    break
                }
            }
            if not is_evex or (inst.op == VFPCLASSPD) or (inst.op == VFPCLASSPS) or (inst.op == VCVTPD2_DQ) {
                when vex_l is {
                    0 => {
                        op += "X"
                    }
                    1 => {
                        if (inst.op != VCMPPD) and (inst.op != VCMPPS) and (inst.op != VCMPPH) and (inst.op != VCMPBF16) {
                            op += "Y"
                        }
                    }
                    2 => {
                        if (inst.op != VCMPPD) and (inst.op != VCMPPS) and (inst.op != VCMPPH) and (inst.op != VCMPBF16) {
                            op += "Z"
                        }
                    }
                }
            }
        } else if (inst.op == VCVTTSD2_SI) or (inst.op == VCVTTSS2_SI) or (inst.op == VCVTSD2_SI) or (inst.op == VCVTSS2_SI) or (inst.op == VCVTSI2_SD) or (inst.op == VCVTSI2_SS) {
            let mutable is64 = false
            if ((inst.op == VCVTSI2_SD) or (inst.op == VCVTSI2_SS)) and (inst.mem_bytes == 8) {
                is64 = true
            } else {
                for a_1 in inst.args {
                    {
                        let (r, ok) = try_as<Reg>(a_1)
                        if ok and (RAX <= r) and (r <= R15) {
                            is64 = true
                            break
                        }
                    }
                }
            }
            if (inst.op == VCVTSI2_SD) or (inst.op == VCVTSI2_SS) {
                if is64 {
                    op += "Q"
                } else {
                    op += "L"
                }
            } else {
                if is64 {
                    op += "Q"
                }
            }
        } else if plan9_suffix[inst.op] {
            let mutable s_1 = inst.data_size
            if inst.mem_bytes != 0 {
                s_1 = inst.mem_bytes * 8
            } else if inst.args[1] == nil {
                {
                    let (r_1, ok_1) = try_as<Reg>(inst.args[0])
                    if ok_1 and (RAX <= r_1) and (r_1 <= R15) {
                        s_1 = 64
                    }
                }
            }
            {
                let (mutable i_2, ok_2) = plan9_byte_width_arg[inst.op]
                if ok_2 {
                    {
                        let (r_2, ok_3) = try_as<Reg>(inst.args[i_2])
                        if ok_3 and (AL <= r_2) and (r_2 <= R15_B) {
                            s_1 = 8
                        }
                    }
                }
            }
            when s_1 is {
                8 => {
                    op += "B"
                }
                16 => {
                    op += "W"
                }
                32 => {
                    op += "L"
                }
                64 => {
                    op += "Q"
                }
            }
        }
    }
    if inst.broadcast {
        op += ".BCST"
    }
    if inst.sae {
        if has_rc(inst.op) {
            when inst.rounding is {
                0 => {
                    op += ".RN_SAE"
                }
                1 => {
                    op += ".RD_SAE"
                }
                2 => {
                    op += ".RU_SAE"
                }
                3 => {
                    op += ".RZ_SAE"
                }
            }
        } else {
            op += ".SAE"
        }
    }
    if inst.zeroing {
        op += ".Z"
    }
    if inst.op == CMP {
        (args[0], args[1]) = (args[1], args[0])
    }
    if args != nil {
        op += " " + strings::join(args, ", ")
    }
    return rep + prefix + op
}

function plan9_arg(inst: &Inst, pc: uint64, symname: (uint64) -> (string, uint64), arg: Arg) -> string {
    when arg is {
        Reg as a => {
            return plan9_reg[a]
        }
        Rel as a => {
            if pc == 0 {
                break
            }
            let addr = pc + (inst.len as uint64) + (a as uint64)
            {
                let (mutable s, base) = symname(addr)
                if (s != "") and (addr == base) {
                    return fmt::sprintf("%s(SB)", s)
                }
            }
            return fmt::sprintf("%#x", addr)
        }
        Imm as a => {
            if ((inst.op == MOV) or (inst.op == PUSH)) and (inst.data_size == 32) {
                {
                    let (mutable s_1, base_1) = symname((a as uint64))
                    if s_1 != "" {
                        let mutable suffix = ""
                        if (a as uint64) != base_1 {
                            suffix = fmt::sprintf("%+d", (a as uint64) - base_1)
                        }
                        return fmt::sprintf("$%s%s(SB)", s_1, suffix)
                    }
                }
            }
            if inst.mode == 32 {
                return fmt::sprintf("$%#x", (a as uint32))
            }
            if ((a as int32) as Imm) == a {
                return fmt::sprintf("$%#x", (a as int64))
            }
            return fmt::sprintf("$%#x", (a as uint64))
        }
        Mem as a => {
            {
                let (mutable s_2, disp) = mem_arg_to_symbol(a, pc, inst.len, symname)
                if s_2 != "" {
                    let mutable suffix_1 = ""
                    if disp != 0 {
                        suffix_1 = fmt::sprintf("%+d", disp)
                    }
                    return fmt::sprintf("%s%s(SB)", s_2, suffix_1)
                }
            }
            let mutable s_3 = ""
            if a.segment != 0 {
                s_3 += fmt::sprintf("%s:", plan9_reg[a.segment])
            }
            if a.disp != 0 {
                s_3 += fmt::sprintf("%#x", a.disp)
            } else {
                s_3 += "0"
            }
            if a.base != 0 {
                s_3 += fmt::sprintf("(%s)", plan9_reg[a.base])
            }
            if (a.index != 0) and (a.scale != 0) {
                s_3 += fmt::sprintf("(%s*%d)", plan9_reg[a.index], a.scale)
            }
            return s_3
        }
    }
    return arg.string()
}

function mem_arg_to_symbol(a: Mem, pc: uint64, instr_len: integer, symname: SymLookup) -> (string, int64) {
    if (a.segment != 0) or (a.disp == 0) or (a.index != 0) or (a.scale != 0) {
        return ("", 0)
    }
    let mutable disp: uint64 = 0
    when a.base is {
        IP | EIP | RIP => {
            disp = ((a.disp + (pc as int64) + (instr_len as int64)) as uint64)
        }
        0 => {
            disp = (a.disp as uint64)
        }
        _ => {
            return ("", 0)
        }
    }
    let (s, base) = symname(disp)
    return (s, (disp as int64) - (base as int64))
}

let plan9_cmov = ({Op: string}) { CMOVA: "HI", CMOVAE: "CC", CMOVB: "CS", CMOVBE: "LS", CMOVE: "EQ", CMOVNE: "NE", CMOVG: "GT", CMOVGE: "GE", CMOVL: "LT", CMOVLE: "LE", CMOVO: "OS", CMOVNO: "OC", CMOVS: "MI", CMOVNS: "PL", CMOVP: "PS", CMOVNP: "PC" }

let plan9_suffix = ([boolean; MAX_OP + 1]) { ADC: true, ADD: true, AND: true, ANDN: true, BEXTR: true, BLSI: true, BLSMSK: true, BLSR: true, BSF: true, BSR: true, BT: true, BTC: true, BTR: true, BTS: true, BZHI: true, CMP: true, CMPXCHG: true, CVTSI2_SD: true, CVTSI2_SS: true, CVTSD2_SI: true, CVTSS2_SI: true, CVTTSD2_SI: true, CVTTSS2_SI: true, DEC: true, DIV: true, FLDENV: true, FRSTOR: true, IDIV: true, IMUL: true, IN: true, INC: true, LEA: true, MOV: true, MOVNTI: true, MUL: true, MULX: true, NEG: true, NOP: true, NOT: true, OR: true, OUT: true, PDEP: true, PEXT: true, POP: true, POPA: true, POPCNT: true, PUSH: true, PUSHA: true, RCL: true, RCR: true, ROL: true, ROR: true, RORX: true, SAR: true, SARX: true, SBB: true, SHL: true, SHLX: true, SHLD: true, SHR: true, SHRX: true, SHRD: true, SUB: true, TEST: true, XADD: true, XCHG: true, XOR: true }

// plan9ByteWidthArg lists the instructions that have a byte form and, for
// each, the index (in Intel operand order) of the operand whose register
// width selects the B suffix. Other register operands never do: the CL
// shift count of SHL/ROL/..., or the shift amount of the BMI2 SHLX/SHRX/
// SARX, which has no byte form at all. Memory operands are sized through
// MemBytes.
let plan9_byte_width_arg = ({Op: integer}) { ADC: 0, ADD: 0, AND: 0, CMP: 0, CMPXCHG: 0, DEC: 0, DIV: 0, IDIV: 0, IMUL: 0, INC: 0, MOV: 0, MUL: 0, NEG: 0, NOT: 0, OR: 0, RCL: 0, RCR: 0, ROL: 0, ROR: 0, SAR: 0, SBB: 0, SHL: 0, SHR: 0, SUB: 0, TEST: 0, XADD: 0, XCHG: 0, XOR: 0 }

let plan9_reg = ([string]) { AL: "AL", CL: "CL", BL: "BL", DL: "DL", AH: "AH", CH: "CH", BH: "BH", DH: "DH", SPB: "SP", BPB: "BP", SIB: "SI", DIB: "DI", R8_B: "R8", R9_B: "R9", R10_B: "R10", R11_B: "R11", R12_B: "R12", R13_B: "R13", R14_B: "R14", R15_B: "R15", AX: "AX", CX: "CX", BX: "BX", DX: "DX", SP: "SP", BP: "BP", SI: "SI", DI: "DI", R8_W: "R8", R9_W: "R9", R10_W: "R10", R11_W: "R11", R12_W: "R12", R13_W: "R13", R14_W: "R14", R15_W: "R15", EAX: "AX", ECX: "CX", EDX: "DX", EBX: "BX", ESP: "SP", EBP: "BP", ESI: "SI", EDI: "DI", R8_L: "R8", R9_L: "R9", R10_L: "R10", R11_L: "R11", R12_L: "R12", R13_L: "R13", R14_L: "R14", R15_L: "R15", RAX: "AX", RCX: "CX", RDX: "DX", RBX: "BX", RSP: "SP", RBP: "BP", RSI: "SI", RDI: "DI", R8: "R8", R9: "R9", R10: "R10", R11: "R11", R12: "R12", R13: "R13", R14: "R14", R15: "R15", IP: "IP", EIP: "IP", RIP: "IP", F0: "F0", F1: "F1", F2: "F2", F3: "F3", F4: "F4", F5: "F5", F6: "F6", F7: "F7", M0: "M0", M1: "M1", M2: "M2", M3: "M3", M4: "M4", M5: "M5", M6: "M6", M7: "M7", X0: "X0", X1: "X1", X2: "X2", X3: "X3", X4: "X4", X5: "X5", X6: "X6", X7: "X7", X8: "X8", X9: "X9", X10: "X10", X11: "X11", X12: "X12", X13: "X13", X14: "X14", X15: "X15", X16: "X16", X17: "X17", X18: "X18", X19: "X19", X20: "X20", X21: "X21", X22: "X22", X23: "X23", X24: "X24", X25: "X25", X26: "X26", X27: "X27", X28: "X28", X29: "X29", X30: "X30", X31: "X31", Y0: "Y0", Y1: "Y1", Y2: "Y2", Y3: "Y3", Y4: "Y4", Y5: "Y5", Y6: "Y6", Y7: "Y7", Y8: "Y8", Y9: "Y9", Y10: "Y10", Y11: "Y11", Y12: "Y12", Y13: "Y13", Y14: "Y14", Y15: "Y15", Y16: "Y16", Y17: "Y17", Y18: "Y18", Y19: "Y19", Y20: "Y20", Y21: "Y21", Y22: "Y22", Y23: "Y23", Y24: "Y24", Y25: "Y25", Y26: "Y26", Y27: "Y27", Y28: "Y28", Y29: "Y29", Y30: "Y30", Y31: "Y31", Z0: "Z0", Z1: "Z1", Z2: "Z2", Z3: "Z3", Z4: "Z4", Z5: "Z5", Z6: "Z6", Z7: "Z7", Z8: "Z8", Z9: "Z9", Z10: "Z10", Z11: "Z11", Z12: "Z12", Z13: "Z13", Z14: "Z14", Z15: "Z15", Z16: "Z16", Z17: "Z17", Z18: "Z18", Z19: "Z19", Z20: "Z20", Z21: "Z21", Z22: "Z22", Z23: "Z23", Z24: "Z24", Z25: "Z25", Z26: "Z26", Z27: "Z27", Z28: "Z28", Z29: "Z29", Z30: "Z30", Z31: "Z31", K0: "K0", K1: "K1", K2: "K2", K3: "K3", K4: "K4", K5: "K5", K6: "K6", K7: "K7", CS: "CS", SS: "SS", DS: "DS", ES: "ES", FS: "FS", GS: "GS", GDTR: "GDTR", IDTR: "IDTR", LDTR: "LDTR", MSW: "MSW", TASK: "TASK", CR0: "CR0", CR1: "CR1", CR2: "CR2", CR3: "CR3", CR4: "CR4", CR5: "CR5", CR6: "CR6", CR7: "CR7", CR8: "CR8", CR9: "CR9", CR10: "CR10", CR11: "CR11", CR12: "CR12", CR13: "CR13", CR14: "CR14", CR15: "CR15", DR0: "DR0", DR1: "DR1", DR2: "DR2", DR3: "DR3", DR4: "DR4", DR5: "DR5", DR6: "DR6", DR7: "DR7", DR8: "DR8", DR9: "DR9", DR10: "DR10", DR11: "DR11", DR12: "DR12", DR13: "DR13", DR14: "DR14", DR15: "DR15", TR0: "TR0", TR1: "TR1", TR2: "TR2", TR3: "TR3", TR4: "TR4", TR5: "TR5", TR6: "TR6", TR7: "TR7" }
