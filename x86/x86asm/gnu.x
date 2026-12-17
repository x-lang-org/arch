// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module x86asm

import fmt
import strings

// GNUSyntax returns the GNU assembler syntax for the instruction, as defined by GNU binutils.
// This general form is often called “AT&T syntax” as a reference to AT&T System V Unix.
export function gnu_syntax(mutable inst: Inst, pc: uint64, mutable symname: SymLookup) -> string {
    if symname == nil {
        symname = function(_: uint64) -> (string, uint64) {
            return ("", 0)
        }
    }
    when inst.op is {
        FDIV | FDIVR | FSUB | FSUBR | FDIVP | FDIVRP | FSUBP | FSUBRP => {
            let (_, reg1) = try_as<Reg>(inst.args[0])
            let (_, reg2) = try_as<Reg>(inst.args[1])
            if reg1 and reg2 and (((inst.opcode >> 24) == 0xDC) or ((inst.opcode >> 24) == 0xDE)) {
                when inst.op is {
                    FDIV => {
                        inst.op = FDIVR
                    }
                    FDIVR => {
                        inst.op = FDIV
                    }
                    FSUB => {
                        inst.op = FSUBR
                    }
                    FSUBR => {
                        inst.op = FSUB
                    }
                    FDIVP => {
                        inst.op = FDIVRP
                    }
                    FDIVRP => {
                        inst.op = FDIVP
                    }
                    FSUBP => {
                        inst.op = FSUBRP
                    }
                    FSUBRP => {
                        inst.op = FSUBP
                    }
                }
            }
        }
        MOVNTSD => {
            if count_prefix(&inst, 0xF3) > 0 {
                let mutable found = false
                {
                    let mutable i = inst.prefix.length() - 1
                    while i >= 0 {
                        when inst.prefix[i] & 0xFF is {
                            0xF3 => {
                                if not found {
                                    found = true
                                    inst.prefix[i] |= PREFIX_IMPLICIT
                                }
                            }
                            0xF2 => {
                                inst.prefix[i] &= ~(PREFIX_IMPLICIT as Prefix)
                            }
                        }
                        i -= 1
                    }
                }
                inst.op = MOVNTSS
            }
        }
    }
    when inst.op is {
        MONITOR => {
            inst.args[0] = EDX
            inst.args[1] = ECX
            inst.args[2] = EAX
            if inst.addr_size == 16 {
                inst.args[2] = AX
            }
        }
        MWAIT => {
            if inst.mode == 64 {
                inst.args[0] = RCX
                inst.args[1] = RAX
            } else {
                inst.args[0] = ECX
                inst.args[1] = EAX
            }
        }
    }
    when inst.op is {
        CRC32 => {
            if count_prefix(&inst, 0xF2) > 1 {
                unmark_implicit(&inst, 0xF2)
                mark_last_implicit(&inst, 0xF2)
            }
            unmark_implicit(&inst, PREFIX_DATA_SIZE)
            mark_last_implicit(&inst, PREFIX_DATA_SIZE)
        }
        CVTSI2_SD | CVTSI2_SS => {
            if not is_mem(inst.args[1]) {
                mark_last_implicit(&inst, PREFIX_DATA_SIZE)
            }
        }
        CVTSD2_SI | CVTSS2_SI | CVTTSD2_SI | CVTTSS2_SI | ENTER | FLDENV | FNSAVE | FNSTENV | FRSTOR | LGDT | LIDT | LRET | POP | PUSH | RET | SGDT | SIDT | SYSRET | XBEGIN => {
            mark_last_implicit(&inst, PREFIX_DATA_SIZE)
        }
        LOOP | LOOPE | LOOPNE | MONITOR => {
            mark_last_implicit(&inst, PREFIX_ADDR_SIZE)
        }
        MOV => {
            let (dst, _) = try_as<Reg>(inst.args[0])
            let (src, _) = try_as<Reg>(inst.args[1])
            if ((ES <= src) and (src <= GS) and is_mem(inst.args[0])) or ((ES <= dst) and (dst <= GS) and is_mem(inst.args[1])) {
                unmark_implicit(&inst, PREFIX_DATA_SIZE)
            }
        }
        MOVDQU => {
            if count_prefix(&inst, 0xF3) > 1 {
                unmark_implicit(&inst, 0xF3)
                mark_last_implicit(&inst, 0xF3)
            }
        }
        MOVQ2_DQ => {
            mark_last_implicit(&inst, PREFIX_DATA_SIZE)
        }
        SLDT | SMSW | STR | FXRSTOR | XRSTOR | XSAVE | XSAVEOPT | CMPXCHG8_B => {
            if is_mem(inst.args[0]) {
                unmark_implicit(&inst, PREFIX_DATA_SIZE)
            }
        }
        SYSEXIT => {
            unmark_implicit(&inst, PREFIX_DATA_SIZE)
        }
    }
    if is_cond_jmp[inst.op] or is_loop[inst.op] or (inst.op == JCXZ) or (inst.op == JECXZ) or (inst.op == JRCXZ) {
        if (count_prefix(&inst, PREFIX_CS) > 0) and (count_prefix(&inst, PREFIX_DS) > 0) {
            for (i_1, p) in inst.prefix {
                when p & 0xFFF is {
                    PREFIX_PN | PREFIX_PT => {
                        inst.prefix[i_1] &= 0xF0FF
                    }
                }
            }
        }
    }
    if inst.op == MOV {
        let mutable have_repn = false
        {
            let mutable i_2 = inst.prefix.length() - 1
            while i_2 >= 0 {
                when inst.prefix[i_2] & ~(PREFIX_IGNORED as Prefix) is {
                    PREFIX_REPN => {
                        have_repn = true
                    }
                    PREFIX_XRELEASE => {
                        if have_repn {
                            inst.prefix[i_2] = PREFIX_REP
                        }
                    }
                }
                i_2 -= 1
            }
        }
    }
    let mutable have_xa = false
    let mutable have_xr = false
    {
        let mutable i_3 = inst.prefix.length() - 1
        while i_3 >= 0 {
            when inst.prefix[i_3] & ~(PREFIX_IGNORED as Prefix) is {
                PREFIX_XRELEASE => {
                    if not have_xr {
                        have_xr = true
                    } else {
                        inst.prefix[i_3] = PREFIX_REP
                    }
                }
                PREFIX_XACQUIRE => {
                    if not have_xa {
                        have_xa = true
                    } else {
                        inst.prefix[i_3] = PREFIX_REPN
                    }
                }
            }
            i_3 -= 1
        }
    }
    let mutable op = strings::to_lower(inst.op.string())
    {
        let alt = gnu_op[inst.op]
        if alt != "" {
            op = alt
        }
    }
    let mutable need_suffix = true
    label 'suffix_loop:
    for (i_4, a) in inst.args {
        if a == nil {
            break
        }
        when a is {
            Reg as a_1 => {
                when inst.op is {
                    MOVSX | MOVZX => {
                        continue
                    }
                    SHL | SHR | RCL | RCR | ROL | ROR | SAR => {
                        if i_4 == 1 {
                            continue
                        }
                    }
                    CRC32 => {
                        continue
                    }
                    ANDN | BEXTR | BLSI | BLSMSK | BLSR | BZHI | MULX | PDEP | PEXT | RORX | SARX | SHLX | SHRX => {
                        continue
                    }
                    PUSH | POP => {
                        if (ES <= a_1) and (a_1 <= GS) {
                            continue
                        }
                    }
                    CVTSI2_SD | CVTSI2_SS => {
                        if (X0 <= a_1) and (a_1 <= X15) {
                            continue
                        }
                    }
                }
                if ((AL <= a_1) and (a_1 <= R15)) or ((ES <= a_1) and (a_1 <= GS)) or ((X0 <= a_1) and (a_1 <= Z31)) or ((M0 <= a_1) and (a_1 <= M7)) or ((K0 <= a_1) and (a_1 <= K7)) {
                    need_suffix = false
                    break 'suffix_loop
                }
            }
        }
    }
    if need_suffix {
        when inst.op is {
            CMPXCHG8_B | FLDCW | FNSTCW | FNSTSW | LDMXCSR | LLDT | LMSW | LTR | PCLMULQDQ | SETA | SETAE | SETB | SETBE | SETE | SETG | SETGE | SETL | SETLE | SETNE | SETNO | SETNP | SETNS | SETO | SETP | SETS | SLDT | SMSW | STMXCSR | STR | VERR | VERW | VLDMXCSR | VSTMXCSR => {
            }
            CRC32 => {
                op += byte_size_suffix(arg_bytes(&inst, inst.args[1]))
            }
            ANDN | BEXTR | BLSI | BLSMSK | BLSR | BZHI | MULX | PDEP | PEXT | RORX | SARX | SHLX | SHRX => {
                op += byte_size_suffix(inst.data_size / 8)
            }
            LGDT | LIDT | SGDT | SIDT => {
                op += byte_size_suffix(inst.data_size / 8)
            }
            MOVZX | MOVSX => {
                op = op[..<4] + byte_size_suffix(arg_bytes(&inst, inst.args[1])) + byte_size_suffix(arg_bytes(&inst, inst.args[0]))
            }
            LOOP | LOOPE | LOOPNE => {
                if inst.addr_size == 16 {
                    op += "w"
                }
            }
            CALL | ENTER | JMP | LCALL | LEAVE | LJMP | LRET | RET | SYSRET | XBEGIN => {
                if (inst.opcode >> 24) == 0xEB {
                    break
                }
                if (inst.data_size == 16) and (inst.mode != 16) {
                    mark_last_implicit(&inst, PREFIX_DATA_SIZE)
                    op += "w"
                } else if inst.mode == 64 {
                    op += "q"
                }
            }
            FRSTOR | FNSAVE | FNSTENV | FLDENV => {
                if inst.data_size == 16 {
                    op += "s"
                }
            }
            PUSH | POP => {
                if mark_last_implicit(&inst, PREFIX_DATA_SIZE) {
                    op += byte_size_suffix(inst.data_size / 8)
                } else if inst.mode == 64 {
                    op += "q"
                } else {
                    op += byte_size_suffix(inst.mem_bytes)
                }
            }
            _ => {
                if is_float(inst.op) {
                    when inst.mem_bytes is {
                        _ => {
                            if ((inst.op == FLD) or (inst.op == FSTP)) and is_mem(inst.args[0]) {
                                op += "t"
                            }
                        }
                        4 => {
                            if is_float_int(inst.op) {
                                op += "l"
                            } else {
                                op += "s"
                            }
                        }
                        8 => {
                            if is_float_int(inst.op) {
                                op += "ll"
                            } else {
                                op += "l"
                            }
                        }
                    }
                    break
                }
                op += byte_size_suffix(inst.mem_bytes)
            }
        }
    }
    let mutable is_vex_or_evex = false
    for p_1 in inst.prefix {
        if p_1.is_vex() or ((p_1 & 0xFF) == 0x62) {
            is_vex_or_evex = true
            break
        }
    }
    if is_vex_or_evex {
        let mutable has_mem = false
        for a_2 in inst.args {
            {
                let (_, ok) = try_as<Mem>(a_2)
                if ok {
                    has_mem = true
                    break
                }
            }
        }
        if has_mem {
            if (inst.op == VFPCLASSPD) or (inst.op == VFPCLASSPS) or (inst.op == VCVTTPD2_DQ) or (inst.op == VCVTTPD2_UDQ) or (inst.op == VCVTTPD2_QQ) or (inst.op == VCVTTPD2_UQQ) or (inst.op == VCVTPD2_DQ) or (inst.op == VCVTPD2_UDQ) or (inst.op == VCVTPD2_QQ) or (inst.op == VCVTPD2_UQQ) or (inst.op == VCVTPD2_PS) {
                let mutable vex_l = 0
                let mutable is_evex = false
                for (i_5, p_2) in inst.prefix {
                    if p_2.is_evex() and ((i_5 + 3) < inst.prefix.length()) and (inst.prefix[i_5 + 3] != 0) {
                        vex_l = (((inst.prefix[i_5 + 3] & 0xFF) >> 5) as integer) & 3
                        is_evex = true
                        break
                    } else if p_2.is_vex() and ((i_5 + 2) < inst.prefix.length()) {
                        if (p_2 & 0xFF) == 0xC4 {
                            vex_l = (((inst.prefix[i_5 + 2] & 0xFF) >> 2) as integer) & 1
                        } else if (p_2 & 0xFF) == 0xC5 {
                            vex_l = (((inst.prefix[i_5 + 1] & 0xFF) >> 2) as integer) & 1
                        }
                        break
                    }
                }
                if not is_evex or (inst.op == VFPCLASSPD) or (inst.op == VFPCLASSPS) or (inst.op == VCVTPD2_DQ) {
                    when vex_l is {
                        0 => {
                            op += "x"
                        }
                        1 => {
                            if (inst.op != VCMPPD) and (inst.op != VCMPPS) and (inst.op != VCMPPH) and (inst.op != VCMPBF16) {
                                op += "y"
                            }
                        }
                        2 => {
                            if (inst.op != VCMPPD) and (inst.op != VCMPPS) and (inst.op != VCMPPH) and (inst.op != VCMPBF16) {
                                op += "z"
                            }
                        }
                    }
                }
            } else if (inst.op == VCVTSI2_SD) or (inst.op == VCVTSI2_SS) {
                let mutable is64 = false
                if ((inst.op == VCVTSI2_SD) or (inst.op == VCVTSI2_SS)) and (inst.mem_bytes == 8) {
                    is64 = true
                } else {
                    for a_3 in inst.args {
                        {
                            let (r, ok_1) = try_as<Reg>(a_3)
                            if ok_1 and (RAX <= r) and (r <= R15) {
                                is64 = true
                                break
                            }
                        }
                    }
                }
                if is64 {
                    op += "q"
                } else {
                    op += "l"
                }
            }
        }
    }
    when inst.op is {
        0 => {
            if inst.prefix[0] != 0 {
                return strings::to_lower(inst.prefix[0].string())
            }
        }
        INT => {
            if (inst.opcode >> 24) == 0xCC {
                inst.args[0] = nil
                op = "int3"
            }
        }
        CMPPS | CMPPD | CMPSD_XMM | CMPSS => {
            let (imm, ok_2) = try_as<Imm>(inst.args[2])
            if ok_2 and (0 <= imm) and (imm < 8) {
                inst.args[2] = nil
                op = cmpps_ops[imm] + op[3..]
            }
        }
        VCMPPD | VCMPPS | VCMPSD | VCMPSS | VCMPPH | VCMPSH | VCMPBF16 => {
            {
                let mutable i_6 = inst.args.length() - 1
                while i_6 >= 0 {
                    {
                        let (imm_1, ok_3) = try_as<Imm>(inst.args[i_6])
                        if ok_3 {
                            if (0 <= imm_1) and (imm_1 < 8) {
                                inst.args[i_6] = nil
                                op = "v" + cmpps_ops[imm_1] + op[4..]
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
        PCLMULQDQ => {
            let (imm_2, ok_4) = try_as<Imm>(inst.args[2])
            if ok_4 and ((imm_2 & ~(0x11 as Imm)) == 0) {
                inst.args[2] = nil
                op = pclmulq_ops[((imm_2 & 0x10) >> 3) | (imm_2 & 1)]
            }
        }
        XLATB => {
            if mark_last_implicit(&inst, PREFIX_ADDR_SIZE) {
                op = "xlat"
            }
        }
    }
    let mutable used_prefixes: boolean = false
    let mutable args: [string] = nil
    for (i_7, a_4) in inst.args {
        if a_4 == nil {
            break
        }
        when inst.op is {
            MOVSB | MOVSW | MOVSD | MOVSQ | OUTSB | OUTSW | OUTSD => {
                if i_7 == 0 {
                    used_prefixes = true
                } else {
                    used_prefixes = false
                }
            }
        }
        if (a_4 == (1 as Imm)) and (((inst.opcode >> 24) & ~(1 as uint32)) == 0xD0) {
            continue
        }
        let mutable arg_str = gnu_arg(&inst, pc, symname, a_4, &used_prefixes)
        if i_7 == 1 {
            let (r_1, ok_5) = try_as<Reg>(a_4)
            if ok_5 and (K1 <= r_1) and (r_1 <= K7) {
                if not strings::has_prefix(inst.op.string(), "K") {
                    if args.length() > 0 {
                        args[0] += fmt::sprintf(" {%s}", arg_str)
                        if inst.zeroing {
                            args[0] += " {z}"
                        }
                    }
                    continue
                }
            } else if ok_5 and (r_1 == K0) {
                if not strings::has_prefix(inst.op.string(), "K") {
                    if inst.zeroing and (args.length() > 0) {
                        args[0] += "{z}"
                    }
                    continue
                }
            }
        }
        {
            let (_, ok_6) = try_as<Mem>(a_4)
            if ok_6 and inst.broadcast and (args.length() > 0) {
                {
                    let (dst_reg, ok_7) = try_as<Reg>(inst.args[0])
                    if ok_7 {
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
    if inst.sae {
        let mutable sae: string = ""
        if has_rc(inst.op) {
            when inst.rounding is {
                0 => {
                    sae = "{rn-sae}"
                }
                1 => {
                    sae = "{rd-sae}"
                }
                2 => {
                    sae = "{ru-sae}"
                }
                3 => {
                    sae = "{rz-sae}"
                }
            }
        } else {
            sae = "{sae}"
        }
        args = args.appending(sae)
    }
    when inst.op is {
        BOUND | LCALL | ENTER | LJMP => {
        }
        _ => {
            {
                let (mutable i_8, mutable j) = (0, args.length() - 1)
                while i_8 < j {
                    (args[i_8], args[j]) = (args[j], args[i_8])
                    (i_8, j) = (i_8 + 1, j - 1)
                }
            }
        }
    }
    let mutable prefix = ""
    let mutable num_addr = 0
    let mutable num_data = 0
    let mutable implicit_data = false
    for p_3 in inst.prefix {
        if ((p_3 & 0xFF) == PREFIX_DATA_SIZE) and ((p_3 & PREFIX_IMPLICIT) != 0) {
            implicit_data = true
        }
    }
    for p_4 in inst.prefix {
        if (p_4 == 0) or p_4.is_vex() or p_4.is_evex() {
            break
        }
        if (p_4 & PREFIX_IMPLICIT) != 0 {
            continue
        }
        when p_4 & ~((PREFIX_IGNORED | PREFIX_INVALID) as Prefix) is {
            _ => {
                if p_4.is_rex() {
                    if (p_4 & 0xFF) == PREFIX_REX {
                        prefix += "rex "
                    } else {
                        prefix += "rex." + p_4.string()[4..] + " "
                    }
                    break
                }
                prefix += strings::to_lower(p_4.string()) + " "
            }
            PREFIX_PN => {
                op += ",pn"
                continue
            }
            PREFIX_PT => {
                op += ",pt"
                continue
            }
            PREFIX_ADDR_SIZE | PREFIX_ADDR16 | PREFIX_ADDR32 => {
                let mutable n = 32
                if inst.mode == 32 {
                    n = 16
                }
                num_addr += 1
                if count_prefix(&inst, PREFIX_ADDR_SIZE) > num_addr {
                    n = inst.mode
                }
                prefix += fmt::sprintf("addr%d ", n)
                continue
            }
            PREFIX_DATA16 | PREFIX_DATA32 => {
                if implicit_data and (count_prefix(&inst, PREFIX_DATA_SIZE) > 1) {
                    let mutable n_1 = 16
                    if inst.mode == 16 {
                        n_1 = 32
                    }
                    num_data += 1
                    if count_prefix(&inst, PREFIX_DATA_SIZE) > num_data {
                        if inst.mode == 16 {
                            n_1 = 16
                        } else {
                            n_1 = 32
                        }
                    }
                    prefix += fmt::sprintf("data%d ", n_1)
                    continue
                }
                prefix += strings::to_lower(p_4.string()) + " "
            }
        }
    }
    let mutable text = prefix + op
    if args != nil {
        text += " "
        if ((inst.op == CALL) or (inst.op == JMP) or (inst.op == LJMP) or (inst.op == LCALL)) and (is_mem(inst.args[0]) or is_reg(inst.args[0])) {
            text += "*"
        }
        text += strings::join(args, ",")
    }
    return text
}

// gnuArg returns the GNU syntax for the argument x from the instruction inst.
// If *usedPrefixes is false and x is a Mem, then the formatting
// includes any segment prefixes and sets *usedPrefixes to true.
function gnu_arg(mutable inst: &Inst, pc: uint64, symname: SymLookup, mutable x: Arg, used_prefixes: &boolean) -> string {
    if x == nil {
        return "<nil>"
    }
    when x is {
        Reg as x_1 => {
            when inst.op is {
                CVTSI2_SS | CVTSI2_SD | CVTSS2_SI | CVTSD2_SI | CVTTSD2_SI | CVTTSS2_SI => {
                    if (inst.data_size == 16) and (EAX <= x_1) and (x_1 <= R15_L) {
                        x_1 -= EAX - AX
                    }
                }
                IN | INSB | INSW | INSD | OUT | OUTSB | OUTSW | OUTSD => {
                    if x_1 == DX {
                        return "(%dx)"
                    }
                }
            }
            return gcc_reg_name[x_1]
        }
        Mem as x_1 => {
            {
                let (s, mutable disp) = mem_arg_to_symbol(x_1, pc, inst.len, symname)
                if s != "" {
                    let mutable suffix = ""
                    if disp != 0 {
                        suffix = fmt::sprintf("%+d", disp)
                    }
                    return fmt::sprintf("%s%s", s, suffix)
                }
            }
            let mutable seg = ""
            let mutable have_cs: boolean = false
            let mutable have_ds: boolean = false
            let mutable have_es: boolean = false
            let mutable have_fs: boolean = false
            let mutable have_gs: boolean = false
            let mutable have_ss: boolean = false
            when x_1.segment is {
                CS => {
                    have_cs = true
                }
                DS => {
                    have_ds = true
                }
                ES => {
                    have_es = true
                }
                FS => {
                    have_fs = true
                }
                GS => {
                    have_gs = true
                }
                SS => {
                    have_ss = true
                }
            }
            when inst.op is {
                INSB | INSW | INSD | STOSB | STOSW | STOSD | STOSQ | SCASB | SCASW | SCASD | SCASQ => {
                }
                _ => {
                    if is_vsib(inst.op) {
                        (have_cs, have_ds, have_es, have_ss) = (false, false, false, false)
                        break
                    }
                    if *used_prefixes {
                        break
                    }
                    {
                        let mutable i = inst.prefix.length() - 1
                        while i >= 0 {
                            let p = inst.prefix[i] & ~(PREFIX_IGNORED as Prefix)
                            if p == 0 {
                                i -= 1
                                continue
                            }
                            when p is {
                                PREFIX_CS => {
                                    if not have_cs {
                                        have_cs = true
                                        inst.prefix[i] |= PREFIX_IMPLICIT
                                    }
                                }
                                PREFIX_DS => {
                                    if not have_ds {
                                        have_ds = true
                                        inst.prefix[i] |= PREFIX_IMPLICIT
                                    }
                                }
                                PREFIX_ES => {
                                    if not have_es {
                                        have_es = true
                                        inst.prefix[i] |= PREFIX_IMPLICIT
                                    }
                                }
                                PREFIX_FS => {
                                    if not have_fs {
                                        have_fs = true
                                        inst.prefix[i] |= PREFIX_IMPLICIT
                                    }
                                }
                                PREFIX_GS => {
                                    if not have_gs {
                                        have_gs = true
                                        inst.prefix[i] |= PREFIX_IMPLICIT
                                    }
                                }
                                PREFIX_SS => {
                                    if not have_ss {
                                        have_ss = true
                                        inst.prefix[i] |= PREFIX_IMPLICIT
                                    }
                                }
                            }
                            i -= 1
                        }
                    }
                    *used_prefixes = true
                }
            }
            if have_cs {
                seg += "%cs:"
            }
            if have_ds {
                seg += "%ds:"
            }
            if have_ss {
                seg += "%ss:"
            }
            if have_es {
                seg += "%es:"
            }
            if have_fs {
                seg += "%fs:"
            }
            if have_gs {
                seg += "%gs:"
            }
            let mutable disp_1 = ""
            if x_1.disp != 0 {
                disp_1 = fmt::sprintf("%#x", x_1.disp)
            }
            if (x_1.scale == 0) or ((x_1.index == 0) and (x_1.scale == 1) and ((x_1.base == ESP) or (x_1.base == RSP) or ((x_1.base == 0) and (inst.mode == 64)))) {
                if x_1.base == 0 {
                    return seg + disp_1
                }
                return fmt::sprintf("%s%s(%s)", seg, disp_1, gcc_reg_name[x_1.base])
            }
            let mutable base = gcc_reg_name[x_1.base]
            if x_1.base == 0 {
                base = ""
            }
            let mutable index_1 = gcc_reg_name[x_1.index]
            if x_1.index == 0 {
                if inst.addr_size == 64 {
                    index_1 = "%riz"
                } else {
                    index_1 = "%eiz"
                }
            }
            if (AX <= x_1.base) and (x_1.base <= DI) {
                return fmt::sprintf("%s%s(%s,%s)", seg, disp_1, base, index_1)
            }
            if x_1.scale == 1 {
                if inst.op.string() == "VMOVNTDQA" {
                    return fmt::sprintf("%s%s(%s,%s,1)", seg, disp_1, base, index_1)
                }
                return fmt::sprintf("%s%s(%s,%s)", seg, disp_1, base, index_1)
            }
            return fmt::sprintf("%s%s(%s,%s,%d)", seg, disp_1, base, index_1, x_1.scale)
        }
        Rel as x_1 => {
            if pc == 0 {
                return fmt::sprintf(".%+#x", (x_1 as int64))
            } else {
                let addr = pc + (inst.len as uint64) + (x_1 as uint64)
                {
                    let (s_1, mutable base_1) = symname(addr)
                    if (s_1 != "") and (addr == base_1) {
                        return fmt::sprintf("%s", s_1)
                    } else {
                        let addr_1 = pc + (inst.len as uint64) + (x_1 as uint64)
                        return fmt::sprintf("%#x", addr_1)
                    }
                }
            }
        }
        Imm as x_1 => {
            if ((inst.op == MOV) or (inst.op == PUSH)) and (inst.data_size == 32) {
                {
                    let (s_2, mutable base_2) = symname((x_1 as uint64))
                    if s_2 != "" {
                        let mutable suffix_1 = ""
                        if (x_1 as uint64) != base_2 {
                            suffix_1 = fmt::sprintf("%+d", (x_1 as uint64) - base_2)
                        }
                        return fmt::sprintf("$%s%s", s_2, suffix_1)
                    }
                }
            }
            if inst.mode == 32 {
                return fmt::sprintf("$%#x", (x_1 as uint32))
            }
            return fmt::sprintf("$%#x", (x_1 as int64))
        }
    }
    return x.string()
}

let gcc_reg_name = ([string]) { 0: "REG0", AL: "%al", CL: "%cl", BL: "%bl", DL: "%dl", AH: "%ah", CH: "%ch", BH: "%bh", DH: "%dh", SPB: "%spl", BPB: "%bpl", SIB: "%sil", DIB: "%dil", R8_B: "%r8b", R9_B: "%r9b", R10_B: "%r10b", R11_B: "%r11b", R12_B: "%r12b", R13_B: "%r13b", R14_B: "%r14b", R15_B: "%r15b", AX: "%ax", CX: "%cx", BX: "%bx", DX: "%dx", SP: "%sp", BP: "%bp", SI: "%si", DI: "%di", R8_W: "%r8w", R9_W: "%r9w", R10_W: "%r10w", R11_W: "%r11w", R12_W: "%r12w", R13_W: "%r13w", R14_W: "%r14w", R15_W: "%r15w", EAX: "%eax", ECX: "%ecx", EDX: "%edx", EBX: "%ebx", ESP: "%esp", EBP: "%ebp", ESI: "%esi", EDI: "%edi", R8_L: "%r8d", R9_L: "%r9d", R10_L: "%r10d", R11_L: "%r11d", R12_L: "%r12d", R13_L: "%r13d", R14_L: "%r14d", R15_L: "%r15d", RAX: "%rax", RCX: "%rcx", RDX: "%rdx", RBX: "%rbx", RSP: "%rsp", RBP: "%rbp", RSI: "%rsi", RDI: "%rdi", R8: "%r8", R9: "%r9", R10: "%r10", R11: "%r11", R12: "%r12", R13: "%r13", R14: "%r14", R15: "%r15", IP: "%ip", EIP: "%eip", RIP: "%rip", F0: "%st", F1: "%st(1)", F2: "%st(2)", F3: "%st(3)", F4: "%st(4)", F5: "%st(5)", F6: "%st(6)", F7: "%st(7)", M0: "%mm0", M1: "%mm1", M2: "%mm2", M3: "%mm3", M4: "%mm4", M5: "%mm5", M6: "%mm6", M7: "%mm7", X0: "%xmm0", X1: "%xmm1", X2: "%xmm2", X3: "%xmm3", X4: "%xmm4", X5: "%xmm5", X6: "%xmm6", X7: "%xmm7", X8: "%xmm8", X9: "%xmm9", X10: "%xmm10", X11: "%xmm11", X12: "%xmm12", X13: "%xmm13", X14: "%xmm14", X15: "%xmm15", X16: "%xmm16", X17: "%xmm17", X18: "%xmm18", X19: "%xmm19", X20: "%xmm20", X21: "%xmm21", X22: "%xmm22", X23: "%xmm23", X24: "%xmm24", X25: "%xmm25", X26: "%xmm26", X27: "%xmm27", X28: "%xmm28", X29: "%xmm29", X30: "%xmm30", X31: "%xmm31", Y0: "%ymm0", Y1: "%ymm1", Y2: "%ymm2", Y3: "%ymm3", Y4: "%ymm4", Y5: "%ymm5", Y6: "%ymm6", Y7: "%ymm7", Y8: "%ymm8", Y9: "%ymm9", Y10: "%ymm10", Y11: "%ymm11", Y12: "%ymm12", Y13: "%ymm13", Y14: "%ymm14", Y15: "%ymm15", Y16: "%ymm16", Y17: "%ymm17", Y18: "%ymm18", Y19: "%ymm19", Y20: "%ymm20", Y21: "%ymm21", Y22: "%ymm22", Y23: "%ymm23", Y24: "%ymm24", Y25: "%ymm25", Y26: "%ymm26", Y27: "%ymm27", Y28: "%ymm28", Y29: "%ymm29", Y30: "%ymm30", Y31: "%ymm31", Z0: "%zmm0", Z1: "%zmm1", Z2: "%zmm2", Z3: "%zmm3", Z4: "%zmm4", Z5: "%zmm5", Z6: "%zmm6", Z7: "%zmm7", Z8: "%zmm8", Z9: "%zmm9", Z10: "%zmm10", Z11: "%zmm11", Z12: "%zmm12", Z13: "%zmm13", Z14: "%zmm14", Z15: "%zmm15", Z16: "%zmm16", Z17: "%zmm17", Z18: "%zmm18", Z19: "%zmm19", Z20: "%zmm20", Z21: "%zmm21", Z22: "%zmm22", Z23: "%zmm23", Z24: "%zmm24", Z25: "%zmm25", Z26: "%zmm26", Z27: "%zmm27", Z28: "%zmm28", Z29: "%zmm29", Z30: "%zmm30", Z31: "%zmm31", K0: "%k0", K1: "%k1", K2: "%k2", K3: "%k3", K4: "%k4", K5: "%k5", K6: "%k6", K7: "%k7", CS: "%cs", SS: "%ss", DS: "%ds", ES: "%es", FS: "%fs", GS: "%gs", GDTR: "%gdtr", IDTR: "%idtr", LDTR: "%ldtr", MSW: "%msw", TASK: "%task", CR0: "%cr0", CR1: "%cr1", CR2: "%cr2", CR3: "%cr3", CR4: "%cr4", CR5: "%cr5", CR6: "%cr6", CR7: "%cr7", CR8: "%cr8", CR9: "%cr9", CR10: "%cr10", CR11: "%cr11", CR12: "%cr12", CR13: "%cr13", CR14: "%cr14", CR15: "%cr15", DR0: "%db0", DR1: "%db1", DR2: "%db2", DR3: "%db3", DR4: "%db4", DR5: "%db5", DR6: "%db6", DR7: "%db7", TR0: "%tr0", TR1: "%tr1", TR2: "%tr2", TR3: "%tr3", TR4: "%tr4", TR5: "%tr5", TR6: "%tr6", TR7: "%tr7" }

let gnu_op = ({Op: string}) { CBW: "cbtw", CDQ: "cltd", CMPSD: "cmpsl", CMPSD_XMM: "cmpsd", CWD: "cwtd", CWDE: "cwtl", CQO: "cqto", INSD: "insl", IRET: "iretw", IRETD: "iret", IRETQ: "iretq", LODSB: "lods", LODSD: "lods", LODSQ: "lods", LODSW: "lods", MOVSD: "movsl", MOVSD_XMM: "movsd", OUTSD: "outsl", POPA: "popaw", POPAD: "popa", POPF: "popfw", POPFD: "popf", PUSHA: "pushaw", PUSHAD: "pusha", PUSHF: "pushfw", PUSHFD: "pushf", SCASB: "scas", SCASD: "scas", SCASQ: "scas", SCASW: "scas", STOSB: "stos", STOSD: "stos", STOSQ: "stos", STOSW: "stos", XLATB: "xlat" }

let cmpps_ops = ([string]) { "cmpeq", "cmplt", "cmple", "cmpunord", "cmpneq", "cmpnlt", "cmpnle", "cmpord" }

let pclmulq_ops = ([string]) { "pclmullqlqdq", "pclmulhqlqdq", "pclmullqhqdq", "pclmulhqhqdq" }

function count_prefix(inst: &Inst, target: Prefix) -> integer {
    let mutable n = 0
    for p in inst.prefix {
        if (p & 0xFF) == (target & 0xFF) {
            n += 1
        }
    }
    return n
}

function mark_last_implicit(mutable inst: &Inst, prefix: Prefix) -> boolean {
    {
        let mutable i = inst.prefix.length() - 1
        while i >= 0 {
            let p = inst.prefix[i]
            if (p & 0xFF) == prefix {
                inst.prefix[i] |= PREFIX_IMPLICIT
                return true
            }
            i -= 1
        }
    }
    return false
}

function unmark_implicit(mutable inst: &Inst, prefix: Prefix) {
    {
        let mutable i = inst.prefix.length() - 1
        while i >= 0 {
            let p = inst.prefix[i]
            if (p & 0xFF) == prefix {
                inst.prefix[i] &= ~(PREFIX_IMPLICIT as Prefix)
            }
            i -= 1
        }
    }
}

function byte_size_suffix(b: integer) -> string {
    when b is {
        1 => {
            return "b"
        }
        2 => {
            return "w"
        }
        4 => {
            return "l"
        }
        8 => {
            return "q"
        }
    }
    return ""
}

function arg_bytes(inst: &Inst, arg: Arg) -> integer {
    if is_mem(arg) {
        return inst.mem_bytes
    }
    return reg_bytes(arg)
}

function is_float(op: Op) -> boolean {
    when op is {
        FADD | FCOM | FCOMP | FDIV | FDIVR | FIADD | FICOM | FICOMP | FIDIV | FIDIVR | FILD | FIMUL | FIST | FISTP | FISTTP | FISUB | FISUBR | FLD | FMUL | FST | FSTP | FSUB | FSUBR => {
            return true
        }
    }
    return false
}

function is_float_int(op: Op) -> boolean {
    when op is {
        FIADD | FICOM | FICOMP | FIDIV | FIDIVR | FILD | FIMUL | FIST | FISTP | FISTTP | FISUB | FISUBR => {
            return true
        }
    }
    return false
}
