// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module x86asm

import fmt
import strings

// IntelSyntax returns the Intel assembler syntax for the instruction, as defined by Intel's XED tool.
export function intel_syntax(mutable inst: Inst, pc: uint64, mutable symname: SymLookup) -> string {
    if symname == nil {
        symname = function(_: uint64) -> (string, uint64) {
            return ("", 0)
        }
    }
    let mutable iargs: [Arg] = nil
    for a in inst.args {
        if a == nil {
            break
        }
        iargs = iargs.appending(a)
    }
    when inst.op is {
        INSB | INSD | INSW | OUTSB | OUTSD | OUTSW | LOOPNE | JCXZ | JECXZ | JRCXZ | LOOP | LOOPE | MOV | XLATB => {
            if (inst.op == MOV) and (((inst.opcode >> 16) & 0xFFFC) != 0x0F20) {
                break
            }
            for (i, p) in inst.prefix {
                if (p & 0xFF) == PREFIX_ADDR_SIZE {
                    inst.prefix[i] &= ~(PREFIX_IMPLICIT as Prefix)
                }
            }
        }
    }
    when inst.op is {
        MOV => {
            let (dst, _) = try_as<Reg>(inst.args[0])
            let (mutable src, _) = try_as<Reg>(inst.args[1])
            if (ES <= dst) and (dst <= GS) and (EAX <= src) and (src <= R15_L) {
                src -= EAX - AX
                iargs[1] = src
            }
            if (ES <= dst) and (dst <= GS) and (RAX <= src) and (src <= R15) {
                src -= RAX - AX
                iargs[1] = src
            }
            if ((inst.opcode >> 24) & ~(3 as uint32)) == 0xA0 {
                for (i_1, p_1) in inst.prefix {
                    if (p_1 & 0xFF) == PREFIX_ADDR_SIZE {
                        inst.prefix[i_1] |= PREFIX_IMPLICIT
                    }
                }
            }
        }
    }
    when inst.op is {
        AAM | AAD => {
            {
                let (imm, ok) = try_as<Imm>(iargs[0])
                if ok {
                    if inst.data_size == 32 {
                        iargs[0] = (((imm as int8) as uint32) as Imm)
                    } else if inst.data_size == 16 {
                        iargs[0] = (((imm as int8) as uint16) as Imm)
                    }
                }
            }
        }
        PUSH => {
            {
                let (imm_1, ok_1) = try_as<Imm>(iargs[0])
                if ok_1 {
                    iargs[0] = ((imm_1 as uint32) as Imm)
                }
            }
        }
    }
    for p_2 in inst.prefix {
        if (p_2 & PREFIX_IMPLICIT) != 0 {
            for (j, pj) in inst.prefix {
                if (pj & 0xFF) == (p_2 & 0xFF) {
                    inst.prefix[j] |= PREFIX_IMPLICIT
                }
            }
        }
    }
    if inst.op != 0 {
        for (i_2, p_3) in inst.prefix {
            when p_3 & ~(PREFIX_IGNORED as Prefix) is {
                PREFIX_DATA16 | PREFIX_DATA32 | PREFIX_CS | PREFIX_DS | PREFIX_ES | PREFIX_SS => {
                    inst.prefix[i_2] |= PREFIX_IMPLICIT
                }
            }
            if p_3.is_rex() {
                inst.prefix[i_2] |= PREFIX_IMPLICIT
            }
            if p_3.is_vex() {
                if p_3 == PREFIX_VEX3_BYTES {
                    inst.prefix[i_2 + 2] |= PREFIX_IMPLICIT
                }
                inst.prefix[i_2] |= PREFIX_IMPLICIT
                inst.prefix[i_2 + 1] |= PREFIX_IMPLICIT
            }
            if p_3.is_evex() {
                inst.prefix[i_2] |= PREFIX_IMPLICIT
                inst.prefix[i_2 + 1] |= PREFIX_IMPLICIT
                inst.prefix[i_2 + 2] |= PREFIX_IMPLICIT
                inst.prefix[i_2 + 3] |= PREFIX_IMPLICIT
            }
        }
    }
    if is_loop[inst.op] or (inst.op == JCXZ) or (inst.op == JECXZ) or (inst.op == JRCXZ) {
        for (i_3, p_4) in inst.prefix {
            if (p_4 == PREFIX_PT) or (p_4 == PREFIX_PN) {
                inst.prefix[i_3] |= PREFIX_IMPLICIT
            }
        }
    }
    when inst.op is {
        AAA | AAS | CBW | CDQE | CLC | CLD | CLI | CLTS | CMC | CPUID | CQO | CWD | DAA | DAS | FDECSTP | FINCSTP | FNCLEX | FNINIT | FNOP | FWAIT | HLT | ICEBP | INSB | INSD | INSW | INT | INTO | INVD | IRET | IRETQ | LAHF | LEAVE | LRET | MONITOR | MWAIT | NOP | OUTSB | OUTSD | OUTSW | PAUSE | POPA | POPF | POPFQ | PUSHA | PUSHF | PUSHFQ | RDMSR | RDPMC | RDTSC | RDTSCP | RET | RSM | SAHF | STC | STD | STI | SYSENTER | SYSEXIT | SYSRET | UD2 | WBINVD | WRMSR | XEND | XLATB | XTEST => {
            if (inst.op == NOP) and ((inst.opcode >> 24) != 0x90) {
                break
            }
            if (inst.op == RET) and ((inst.opcode >> 24) != 0xC3) {
                break
            }
            if (inst.op == INT) and ((inst.opcode >> 24) != 0xCC) {
                break
            }
            if (inst.op == LRET) and ((inst.opcode >> 24) != 0xcb) {
                break
            }
            for (i_4, p_5) in inst.prefix {
                if (p_5 & 0xFF) == PREFIX_DATA_SIZE {
                    inst.prefix[i_4] &= ~(PREFIX_IMPLICIT | PREFIX_IGNORED as Prefix)
                }
            }
        }
        0 => {
        }
    }
    when inst.op is {
        INSB | INSD | INSW | OUTSB | OUTSD | OUTSW | MONITOR | MWAIT | XLATB => {
            iargs = nil
        }
        STOSB | STOSW | STOSD | STOSQ => {
            iargs = iargs[..<1]
        }
        LODSB | LODSW | LODSD | LODSQ | SCASB | SCASW | SCASD | SCASQ => {
            iargs = iargs[1..]
        }
    }
    const HAVE_DATA16 = 1 << 0
    const HAVE_DATA32 = 1 << 1
    const HAVE_ADDR16 = 1 << 2
    const HAVE_ADDR32 = 1 << 3
    const HAVE_XACQUIRE = 1 << 4
    const HAVE_XRELEASE = 1 << 5
    const HAVE_LOCK = 1 << 6
    const HAVE_HINT_TAKEN = 1 << 7
    const HAVE_HINT_NOT_TAKEN = 1 << 8
    const HAVE_BND = 1 << 9
    let mutable prefix_bits: uint32 = 0
    let mutable prefix = ""
    for p_6 in inst.prefix {
        if p_6 == 0 {
            break
        }
        if (p_6 & 0xFF) == 0xF3 {
            prefix_bits &= ~(HAVE_BND as uint32)
        }
        if (p_6 & (PREFIX_IMPLICIT | PREFIX_IGNORED)) != 0 {
            continue
        }
        when p_6 is {
            _ => {
                prefix += strings::to_lower(p_6.string()) + " "
            }
            PREFIX_CS | PREFIX_DS | PREFIX_ES | PREFIX_FS | PREFIX_GS | PREFIX_SS => {
                if inst.op == 0 {
                    prefix += strings::to_lower(p_6.string()) + " "
                }
            }
            PREFIX_REPN => {
                prefix += "repne "
            }
            PREFIX_LOCK => {
                prefix_bits |= HAVE_LOCK
            }
            PREFIX_DATA16 | PREFIX_DATA_SIZE => {
                prefix_bits |= HAVE_DATA16
            }
            PREFIX_DATA32 => {
                prefix_bits |= HAVE_DATA32
            }
            PREFIX_ADDR_SIZE | PREFIX_ADDR16 => {
                prefix_bits |= HAVE_ADDR16
            }
            PREFIX_ADDR32 => {
                prefix_bits |= HAVE_ADDR32
            }
            PREFIX_XACQUIRE => {
                prefix_bits |= HAVE_XACQUIRE
            }
            PREFIX_XRELEASE => {
                prefix_bits |= HAVE_XRELEASE
            }
            PREFIX_PT => {
                prefix_bits |= HAVE_HINT_TAKEN
            }
            PREFIX_PN => {
                prefix_bits |= HAVE_HINT_NOT_TAKEN
            }
            PREFIX_BND => {
                prefix_bits |= HAVE_BND
            }
        }
    }
    when inst.op is {
        JMP => {
            if (inst.opcode >> 24) == 0xEB {
                prefix_bits &= ~(HAVE_BND as uint32)
            }
        }
        RET | LRET => {
            prefix_bits &= ~(HAVE_DATA16 | HAVE_DATA32 as uint32)
        }
    }
    if (prefix_bits & HAVE_XACQUIRE) != 0 {
        prefix += "xacquire "
    }
    if (prefix_bits & HAVE_XRELEASE) != 0 {
        prefix += "xrelease "
    }
    if (prefix_bits & HAVE_LOCK) != 0 {
        prefix += "lock "
    }
    if (prefix_bits & HAVE_BND) != 0 {
        prefix += "bnd "
    }
    if (prefix_bits & HAVE_HINT_TAKEN) != 0 {
        prefix += "hint-taken "
    }
    if (prefix_bits & HAVE_HINT_NOT_TAKEN) != 0 {
        prefix += "hint-not-taken "
    }
    if (prefix_bits & HAVE_ADDR16) != 0 {
        prefix += "addr16 "
    }
    if (prefix_bits & HAVE_ADDR32) != 0 {
        prefix += "addr32 "
    }
    if (prefix_bits & HAVE_DATA16) != 0 {
        prefix += "data16 "
    }
    if (prefix_bits & HAVE_DATA32) != 0 {
        prefix += "data32 "
    }
    if inst.op == 0 {
        if prefix == "" {
            return "<no instruction>"
        }
        return prefix[..<prefix.length() - 1]
    }
    let mutable args: [string] = nil
    for (i_5, a_1) in iargs {
        if a_1 == nil {
            break
        }
        let mutable arg_str = intel_arg(&inst, pc, symname, a_1)
        if i_5 == 1 {
            let (r, ok_2) = try_as<Reg>(a_1)
            if ok_2 and (K1 <= r) and (r <= K7) {
                if not strings::has_prefix(inst.op.string(), "K") {
                    let is_pf = strings::has_prefix(inst.op.string(), "VGATHERPF") or strings::has_prefix(inst.op.string(), "VSCATTERPF")
                    if is_pf {
                        args = ([string]) { fmt::sprintf("{%s}", arg_str) }.extend(args)
                    } else if args.length() > 0 {
                        args[args.length() - 1] += fmt::sprintf(" {%s}", arg_str)
                        if inst.zeroing {
                            args[args.length() - 1] += " {z}"
                        }
                    }
                    continue
                }
            } else if ok_2 and (r == K0) {
                if not strings::has_prefix(inst.op.string(), "K") {
                    let is_pf_1 = strings::has_prefix(inst.op.string(), "VGATHERPF") or strings::has_prefix(inst.op.string(), "VSCATTERPF")
                    if is_pf_1 {
                        args = ([string]) { fmt::sprintf("{%s}", arg_str) }.extend(args)
                    } else if inst.zeroing and (args.length() > 0) {
                        args[args.length() - 1] += " {z}"
                    }
                    continue
                }
            }
        }
        {
            let (_, ok_3) = try_as<Mem>(a_1)
            if ok_3 and inst.broadcast and (args.length() > 0) {
                {
                    let (dst_reg, ok_4) = try_as<Reg>(iargs[0])
                    if ok_4 {
                        let mutable v_bytes: integer = 0
                        if (X0 <= dst_reg) and (dst_reg <= X31) {
                            v_bytes = 16
                        } else if (Y0 <= dst_reg) and (dst_reg <= Y31) {
                            v_bytes = 32
                        } else if (Z0 <= dst_reg) and (dst_reg <= Z31) {
                            v_bytes = 64
                        }
                        if (v_bytes > 0) and (inst.mem_bytes > 0) {
                            arg_str += fmt::sprintf("{1to%d}", v_bytes / inst.mem_bytes)
                        }
                    }
                }
            }
        }
        args = args.appending(arg_str)
    }
    let mutable op: string = ""
    when inst.op is {
        NOP => {
            if (inst.opcode >> 24) == 0x0F {
                if inst.data_size == 16 {
                    args = args.appending("ax")
                } else {
                    args = args.appending("eax")
                }
            }
        }
        BLENDVPD | BLENDVPS | PBLENDVB => {
            args = args[..<2]
        }
        INT => {
            if (inst.opcode >> 24) == 0xCC {
                args = nil
                op = "int3"
            }
        }
        LCALL | LJMP => {
            if args.length() == 2 {
                (args[0], args[1]) = (args[1], args[0])
            }
        }
        VCMPPD | VCMPPS | VCMPSD | VCMPSS | VCMPPH | VCMPSH | VCMPBF16 => {
            {
                let mutable i_6 = inst.args.length() - 1
                while i_6 >= 0 {
                    {
                        let (imm_2, ok_5) = try_as<Imm>(inst.args[i_6])
                        if ok_5 {
                            if (0 <= imm_2) and (imm_2 < 8) {
                                args = args[..<args.length() - 1]
                                let mutable base_op = intel_op[inst.op]
                                if base_op == "" {
                                    base_op = strings::to_lower(inst.op.string())
                                }
                                op = "v" + cmpps_ops[imm_2] + base_op[4..]
                            }
                            break
                        }
                    }
                    if inst.args[i_6] != nil {
                        break
                    }
                    i_6 -= 1
                }
            }
        }
        FCHS | FABS | FTST | FLDPI | FLDL2_E | FLDLG2 | F2_XM1 | FXAM | FLD1 | FLDL2_T | FSQRT | FRNDINT | FCOS | FSIN => {
            if args.length() == 0 {
                args = args.appending("st0")
            }
        }
        FPTAN | FSINCOS | FUCOMPP | FCOMPP | FYL2_X | FPATAN | FXTRACT | FPREM1 | FPREM | FYL2_XP1 | FSCALE => {
            if args.length() == 0 {
                args = ([string]) { "st0", "st1" }
            }
        }
        FST | FSTP | FISTTP | FIST | FISTP | FBSTP => {
            if args.length() == 1 {
                args = args.appending("st0")
            }
        }
        FLD | FXCH | FCOM | FCOMP | FIADD | FIMUL | FICOM | FICOMP | FISUBR | FIDIV | FUCOM | FUCOMP | FILD | FBLD | FADD | FMUL | FSUB | FSUBR | FISUB | FDIV | FDIVR | FIDIVR => {
            if args.length() == 1 {
                args = ([string]) { "st0", args[0] }
            }
        }
        MASKMOVDQU | MASKMOVQ | XLATB | OUTSB | OUTSW | OUTSD => {
            {
                let mutable i_7 = inst.prefix.length() - 1
                label 'fix_segment:
                while i_7 >= 0 {
                    let p_7 = inst.prefix[i_7] & 0xFF
                    when p_7 is {
                        PREFIX_CS | PREFIX_ES | PREFIX_FS | PREFIX_GS | PREFIX_SS => {
                            if (inst.mode != 64) or (p_7 == PREFIX_FS) or (p_7 == PREFIX_GS) {
                                args = args.appending(strings::to_lower((inst.prefix[i_7] & 0xFF).string()))
                                break 'fix_segment
                            }
                        }
                        PREFIX_DS => {
                            if inst.mode != 64 {
                                break 'fix_segment
                            }
                        }
                    }
                    i_7 -= 1
                }
            }
        }
    }
    if inst.sae {
        if has_rc(inst.op) {
            when inst.rounding is {
                0 => {
                    args = args.appending("{rn-sae}")
                }
                1 => {
                    args = args.appending("{rd-sae}")
                }
                2 => {
                    args = args.appending("{ru-sae}")
                }
                3 => {
                    args = args.appending("{rz-sae}")
                }
            }
        } else {
            args = args.appending("{sae}")
        }
    }
    if op == "" {
        op = intel_op[inst.op]
    }
    if op == "" {
        op = strings::to_lower(inst.op.string())
    }
    if args != nil {
        op += " " + strings::join(args, ", ")
    }
    return prefix + op
}

function intel_arg(inst: &Inst, pc: uint64, symname: SymLookup, arg: Arg) -> string {
    when arg is {
        Imm as a => {
            if ((inst.op == MOV) or (inst.op == PUSH)) and (inst.data_size == 32) {
                {
                    let (s, base) = symname((a as uint64))
                    if s != "" {
                        let mutable suffix = ""
                        if (a as uint64) != base {
                            suffix = fmt::sprintf("%+d", (a as uint64) - base)
                        }
                        return fmt::sprintf("$%s%s", s, suffix)
                    }
                }
            }
            if inst.mode == 32 {
                return fmt::sprintf("%#x", (a as uint32))
            }
            if ((a as int32) as Imm) == a {
                return fmt::sprintf("%#x", (a as int64))
            }
            return fmt::sprintf("%#x", (a as uint64))
        }
        Mem as a => {
            if a.base == EIP {
                a.base = RIP
            }
            let mutable prefix = ""
            when inst.mem_bytes is {
                1 => {
                    prefix = "byte "
                }
                2 => {
                    prefix = "word "
                }
                4 => {
                    prefix = "dword "
                }
                8 => {
                    prefix = "qword "
                }
                16 => {
                    prefix = "xmmword "
                }
                32 => {
                    prefix = "ymmword "
                }
                64 => {
                    prefix = "zmmword "
                }
            }
            if is_vsib(inst.op) {
                when inst.op is {
                    VPGATHERDD | VPSCATTERDD | VPGATHERQD | VPSCATTERQD | VGATHERDPS | VSCATTERDPS | VGATHERQPS | VSCATTERQPS | VGATHERPF0_DPS | VGATHERPF1_DPS | VSCATTERPF0_DPS | VSCATTERPF1_DPS | VGATHERPF0_QPS | VGATHERPF1_QPS | VSCATTERPF0_QPS | VSCATTERPF1_QPS => {
                        prefix = "dword "
                    }
                    VPGATHERDQ | VPSCATTERDQ | VPGATHERQQ | VPSCATTERQQ | VGATHERDPD | VSCATTERDPD | VGATHERQPD | VSCATTERQPD | VGATHERPF0_DPD | VGATHERPF1_DPD | VSCATTERPF0_DPD | VSCATTERPF1_DPD | VGATHERPF0_QPD | VGATHERPF1_QPD | VSCATTERPF0_QPD | VSCATTERPF1_QPD => {
                        prefix = "qword "
                    }
                }
            }
            when inst.op is {
                INVLPG => {
                    prefix = "byte "
                }
                STOSB | MOVSB | CMPSB | LODSB | SCASB => {
                    prefix = "byte "
                }
                STOSW | MOVSW | CMPSW | LODSW | SCASW => {
                    prefix = "word "
                }
                STOSD | MOVSD | CMPSD | LODSD | SCASD => {
                    prefix = "dword "
                }
                STOSQ | MOVSQ | CMPSQ | LODSQ | SCASQ => {
                    prefix = "qword "
                }
                LAR => {
                    prefix = "word "
                }
                BOUND => {
                    if inst.mode == 32 {
                        prefix = "qword "
                    } else {
                        prefix = "dword "
                    }
                }
                PREFETCHW | PREFETCHNTA | PREFETCHT0 | PREFETCHT1 | PREFETCHT2 | CLFLUSH => {
                    prefix = "zmmword "
                }
            }
            when inst.op is {
                MOVSB | MOVSW | MOVSD | MOVSQ | CMPSB | CMPSW | CMPSD | CMPSQ | STOSB | STOSW | STOSD | STOSQ | SCASB | SCASW | SCASD | SCASQ | LODSB | LODSW | LODSD | LODSQ => {
                    when a.base is {
                        DI | EDI | RDI => {
                            if a.segment == ES {
                                a.segment = 0
                            }
                        }
                        SI | ESI | RSI => {
                            if a.segment == DS {
                                a.segment = 0
                            }
                        }
                    }
                }
                LEA => {
                    a.segment = 0
                }
                _ => {
                    when a.base is {
                        SP | ESP | RSP | BP | EBP | RBP => {
                            if a.segment == SS {
                                a.segment = 0
                            }
                        }
                        _ => {
                            if a.segment == DS {
                                a.segment = 0
                            }
                        }
                    }
                }
            }
            if (inst.mode == 64) and (a.segment != FS) and (a.segment != GS) {
                a.segment = 0
            }
            prefix += "ptr "
            {
                let (s_1, disp) = mem_arg_to_symbol(a, pc, inst.len, symname)
                if s_1 != "" {
                    let mutable suffix_1 = ""
                    if disp != 0 {
                        suffix_1 = fmt::sprintf("%+d", disp)
                    }
                    return prefix + fmt::sprintf("[%s%s]", s_1, suffix_1)
                }
            }
            if a.segment != 0 {
                prefix += strings::to_lower(a.segment.string()) + ":"
            }
            prefix += "["
            if a.base != 0 {
                prefix += intel_arg(inst, pc, symname, a.base)
            }
            if (a.scale != 0) and (a.index != 0) {
                if a.base != 0 {
                    prefix += "+"
                }
                if a.scale == 1 {
                    if (inst.addr_size == 16) or (inst.op.string() == "VMOVNTDQA") {
                        prefix += fmt::sprintf("%s*1", intel_arg(inst, pc, symname, a.index))
                    } else if (a.base == 0) and (((X0 <= a.index) and (a.index <= Z31)) or ((M0 <= a.index) and (a.index <= M7))) {
                        prefix += fmt::sprintf("1*%s", intel_arg(inst, pc, symname, a.index))
                    } else {
                        prefix += fmt::sprintf("%s", intel_arg(inst, pc, symname, a.index))
                    }
                } else {
                    prefix += fmt::sprintf("%d*%s", a.scale, intel_arg(inst, pc, symname, a.index))
                }
            }
            if a.disp != 0 {
                if (prefix[prefix.length() - 1] == '[') and ((a.disp >= 0) or (((a.disp as int32) as int64) != a.disp)) {
                    prefix += fmt::sprintf("%#x", (a.disp as uint64))
                } else {
                    prefix += fmt::sprintf("%+#x", a.disp)
                }
            }
            prefix += "]"
            return prefix
        }
        Rel as a => {
            if pc == 0 {
                return fmt::sprintf(".%+#x", (a as int64))
            } else {
                let addr = pc + (inst.len as uint64) + (a as uint64)
                {
                    let (s_2, base_1) = symname(addr)
                    if (s_2 != "") and (addr == base_1) {
                        return fmt::sprintf("%s", s_2)
                    } else {
                        let addr_1 = pc + (inst.len as uint64) + (a as uint64)
                        return fmt::sprintf("%#x", addr_1)
                    }
                }
            }
        }
        Reg as a => {
            if ((a as integer) < intel_reg.length()) and (intel_reg[a] != "") {
                return intel_reg[a]
            }
        }
    }
    return strings::to_lower(arg.string())
}

let intel_op = ({Op: string}) { JAE: "jnb", JA: "jnbe", JGE: "jnl", JNE: "jnz", JG: "jnle", JE: "jz", SETAE: "setnb", SETA: "setnbe", SETGE: "setnl", SETNE: "setnz", SETG: "setnle", SETE: "setz", CMOVAE: "cmovnb", CMOVA: "cmovnbe", CMOVGE: "cmovnl", CMOVNE: "cmovnz", CMOVG: "cmovnle", CMOVE: "cmovz", LCALL: "call far", LJMP: "jmp far", LRET: "ret far", ICEBP: "int1", MOVSD_XMM: "movsd", XLATB: "xlat" }

let intel_reg = ([string]) { F0: "st0", F1: "st1", F2: "st2", F3: "st3", F4: "st4", F5: "st5", F6: "st6", F7: "st7", M0: "mmx0", M1: "mmx1", M2: "mmx2", M3: "mmx3", M4: "mmx4", M5: "mmx5", M6: "mmx6", M7: "mmx7", X0: "xmm0", X1: "xmm1", X2: "xmm2", X3: "xmm3", X4: "xmm4", X5: "xmm5", X6: "xmm6", X7: "xmm7", X8: "xmm8", X9: "xmm9", X10: "xmm10", X11: "xmm11", X12: "xmm12", X13: "xmm13", X14: "xmm14", X15: "xmm15", X16: "xmm16", X17: "xmm17", X18: "xmm18", X19: "xmm19", X20: "xmm20", X21: "xmm21", X22: "xmm22", X23: "xmm23", X24: "xmm24", X25: "xmm25", X26: "xmm26", X27: "xmm27", X28: "xmm28", X29: "xmm29", X30: "xmm30", X31: "xmm31", Y0: "ymm0", Y1: "ymm1", Y2: "ymm2", Y3: "ymm3", Y4: "ymm4", Y5: "ymm5", Y6: "ymm6", Y7: "ymm7", Y8: "ymm8", Y9: "ymm9", Y10: "ymm10", Y11: "ymm11", Y12: "ymm12", Y13: "ymm13", Y14: "ymm14", Y15: "ymm15", Y16: "ymm16", Y17: "ymm17", Y18: "ymm18", Y19: "ymm19", Y20: "ymm20", Y21: "ymm21", Y22: "ymm22", Y23: "ymm23", Y24: "ymm24", Y25: "ymm25", Y26: "ymm26", Y27: "ymm27", Y28: "ymm28", Y29: "ymm29", Y30: "ymm30", Y31: "ymm31", Z0: "zmm0", Z1: "zmm1", Z2: "zmm2", Z3: "zmm3", Z4: "zmm4", Z5: "zmm5", Z6: "zmm6", Z7: "zmm7", Z8: "zmm8", Z9: "zmm9", Z10: "zmm10", Z11: "zmm11", Z12: "zmm12", Z13: "zmm13", Z14: "zmm14", Z15: "zmm15", Z16: "zmm16", Z17: "zmm17", Z18: "zmm18", Z19: "zmm19", Z20: "zmm20", Z21: "zmm21", Z22: "zmm22", Z23: "zmm23", Z24: "zmm24", Z25: "zmm25", Z26: "zmm26", Z27: "zmm27", Z28: "zmm28", Z29: "zmm29", Z30: "zmm30", Z31: "zmm31", K0: "k0", K1: "k1", K2: "k2", K3: "k3", K4: "k4", K5: "k5", K6: "k6", K7: "k7", SPB: "spl", BPB: "bpl", SIB: "sil", DIB: "dil", R8_L: "r8d", R9_L: "r9d", R10_L: "r10d", R11_L: "r11d", R12_L: "r12d", R13_L: "r13d", R14_L: "r14d", R15_L: "r15d" }
