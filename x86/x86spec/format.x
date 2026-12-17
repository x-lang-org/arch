// Copyright 2016 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Derive format specifications.

module main

import sort
import strings

function format(insts: [&Instruction]) {
    sort::sort((insts as BySyntax))
    let mutable need_size = ({string: boolean})::new()
    {
        let mutable i = 0
        while i < 2 {
            let mutable seen = ({string: boolean})::new()
            for inst in insts {
                if has_tag(inst, "pseudo") or has_tag(inst, "pseudo64") {
                    continue
                }
                when i is {
                    0 => {
                        if inst.valid32 != "V" {
                            continue
                        }
                    }
                    1 => {
                        if inst.valid64 != "V" {
                            continue
                        }
                    }
                }
                let unsized = strip_size.replace(inst.syntax)
                if seen[unsized] {
                    let (mutable op, _) = split_syntax(inst.syntax)
                    need_size[op] = true
                }
                seen[unsized] = true
            }
            i += 1
        }
    }
    for inst_1 in insts {
        let (mutable op_1, _) = split_syntax(inst_1.syntax)
        if need_size[op_1] or force_need_size[op_1] {
            inst_1.multisize = "Y"
        }
    }
    for inst_2 in insts {
        if inst_2.multisize != "Y" {
            continue
        }
        let (mutable op_2, mutable args) = split_syntax(inst_2.syntax)
        {
            let mutable i_1 = start_arg[op_2]
            label 'args:
            while i_1 < args.length() {
                when args[i_1] is {
                    "AL" | "r8" | "r8op" | "r/m8" => {
                        inst_2.datasize = 8
                        break 'args
                    }
                    "AX" | "r16" | "r16op" | "r/m16" => {
                        inst_2.datasize = 16
                        break 'args
                    }
                    "EAX" | "r32" | "r32op" | "r/m32" | "rmr32" | "m32fp" | "m32int" => {
                        inst_2.datasize = 32
                        break 'args
                    }
                    "RAX" | "r64" | "r64op" | "r/m64" | "rmr64" | "m64fp" | "m64int" => {
                        inst_2.datasize = 64
                        break 'args
                    }
                    "m80fp" => {
                        inst_2.datasize = 80
                        break 'args
                    }
                    "xmm2/m128" => {
                        inst_2.datasize = 128
                        break 'args
                    }
                    "ymm2/m256" => {
                        inst_2.datasize = 256
                        break 'args
                    }
                }
                i_1 += 1
            }
        }
    }
    for inst_3 in insts {
        let (mutable op_3, mutable args_1) = split_syntax(inst_3.syntax)
        let intel_op = op_3
        op_3 = strings::to_lower(op_3)
        {
            let (custom, ok) = gnu_opcode[inst_3.syntax]
            if ok {
                op_3 = custom
            } else {
                if inst_3.multisize == "Y" {
                    let mutable suffix = default_size_suffix[inst_3.datasize]
                    {
                        let (custom_1, ok_1) = gnu_size_suffix[op_3]
                        if ok_1 {
                            suffix = custom_1[inst_3.datasize]
                        }
                    }
                    op_3 += suffix
                }
            }
        }
        when intel_op is {
            "BOUND" | "ENTER" => {
            }
            _ => {
                {
                    let (mutable i_2, mutable j) = (0, args_1.length() - 1)
                    while i_2 < j {
                        (args_1[i_2], args_1[j]) = (args_1[j], args_1[i_2])
                        (i_2, j) = (i_2 + 1, j - 1)
                    }
                }
            }
        }
        inst_3.gnu_syntax = join_syntax(op_3, args_1)
    }
    for inst_4 in insts {
        let (intel_op_1, mutable args_2) = split_syntax(inst_4.syntax)
        let (mutable op_4, _) = split_syntax(inst_4.gnu_syntax)
        op_4 = strings::to_upper(op_4)
        {
            let (custom_2, ok_2) = go_opcode[inst_4.syntax]
            if ok_2 {
                op_4 = custom_2
            } else {
                {
                    let (custom_3, ok_3) = go_opcode[intel_op_1]
                    if ok_3 {
                        op_4 = custom_3
                    } else {
                        {
                            let (custom_4, ok_4) = go_opcode[op_4]
                            if ok_4 {
                                op_4 = custom_4
                            } else {
                                {
                                    let (mutable suffix_1, ok_5) = go_size_suffix[op_4]
                                    if ok_5 {
                                        op_4 += suffix_1[inst_4.datasize]
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        when intel_op_1 is {
            "CMP" => {
            }
            "CMPPD" | "CMPPS" | "CMPSD" | "CMPSS" => {
                if args_2.length() == 3 {
                    (args_2[0], args_2[1], args_2[2]) = (args_2[2], args_2[0], args_2[1])
                    break
                }
                {
                    {
                        let (mutable i_3, mutable j_1) = (0, args_2.length() - 1)
                        while i_3 < j_1 {
                            (args_2[i_3], args_2[j_1]) = (args_2[j_1], args_2[i_3])
                            (i_3, j_1) = (i_3 + 1, j_1 - 1)
                        }
                    }
                }
            }
            _ => {
                {
                    let (mutable i_4, mutable j_2) = (0, args_2.length() - 1)
                    while i_4 < j_2 {
                        (args_2[i_4], args_2[j_2]) = (args_2[j_2], args_2[i_4])
                        (i_4, j_2) = (i_4 + 1, j_2 - 1)
                    }
                }
            }
        }
        inst_4.go_syntax = join_syntax(op_4, args_2)
    }
}

let force_need_size = ({string: boolean}) { "SAL": true }

let strip_size = strings::new_replacer("rel8", "rel8", "rel16", "rel16", "rel32", "rel32", "8", "#", "16", "#", "32", "#", "64", "#", "xmm2/m128", "xy/#", "ymm2/m256", "xy/#", "EAX", "AX")

let default_size_suffix = ({integer: string}) { 8: "b", 16: "w", 32: "l", 64: "q" }

let gnu_size_suffix = ({string: {integer: string}}) { "cvtsd2si": ({integer: string}) { 64: "q" }, "cvtss2si": ({integer: string}) { 64: "q" }, "cvttsd2si": ({integer: string}) { 64: "q" }, "cvttss2si": ({integer: string}) { 64: "q" }, "vcvtsd2si": ({integer: string}) { 64: "q" }, "vcvtss2si": ({integer: string}) { 64: "q" }, "vcvttsd2si": ({integer: string}) { 64: "q" }, "vcvttss2si": ({integer: string}) { 64: "q" }, "vcvtpd2dq": ({integer: string}) { 128: "x", 256: "y" }, "vcvtpd2ps": ({integer: string}) { 128: "x", 256: "y" }, "vcvttpd2dq": ({integer: string}) { 128: "x", 256: "y" }, "vcvttpd2ps": ({integer: string}) { 128: "x", 256: "y" }, "fadd": ({integer: string}) { 32: "s", 64: "l" }, "fcom": ({integer: string}) { 32: "s", 64: "l" }, "fcomp": ({integer: string}) { 32: "s", 64: "l" }, "fdiv": ({integer: string}) { 32: "s", 64: "l" }, "fdivr": ({integer: string}) { 32: "s", 64: "l" }, "fmul": ({integer: string}) { 32: "s", 64: "l" }, "fsub": ({integer: string}) { 32: "s", 64: "l" }, "fsubr": ({integer: string}) { 32: "s", 64: "l" }, "fld": ({integer: string}) { 32: "s", 64: "l", 80: "t" }, "fst": ({integer: string}) { 32: "s", 64: "l", 80: "t" }, "fstp": ({integer: string}) { 32: "s", 64: "l", 80: "t" }, "fiadd": ({integer: string}) { 32: "l" }, "ficom": ({integer: string}) { 32: "l" }, "ficomp": ({integer: string}) { 32: "l" }, "fidiv": ({integer: string}) { 32: "l" }, "fidivr": ({integer: string}) { 32: "l" }, "fimul": ({integer: string}) { 32: "l" }, "fist": ({integer: string}) { 32: "l" }, "fisub": ({integer: string}) { 32: "l" }, "fisubr": ({integer: string}) { 32: "l" }, "fild": ({integer: string}) { 32: "l", 64: "ll" }, "fistp": ({integer: string}) { 32: "l", 64: "ll" }, "fisttp": ({integer: string}) { 32: "l", 64: "ll" }, "fldenv": ({integer: string}) { 64: "l" }, "bswap": ({integer: string})::new(), "rdfsbase": ({integer: string})::new(), "rdgsbase": ({integer: string})::new(), "rdrand": ({integer: string})::new(), "rdseed": ({integer: string})::new(), "wrfsbase": ({integer: string})::new(), "wrgsbase": ({integer: string})::new() }

let gnu_opcode = ({string: string}) { "CBW": "cbtw", "CDQ": "cltd", "CDQE": "cltq", "CMPSD": "cmpsl", "CQO": "cqto", "CWD": "cwtd", "CWDE": "cwtl", "INSD": "insl", "LODSD": "lodsl", "MOVSD": "movsl", "OUTSD": "outsl", "PUSHAD": "pushal", "PUSHFD": "pushfl", "POPAD": "popal", "POPFD": "popfl", "STOSD": "stosl", "XLATB": "xlat", "POPA": "popaw", "POPF": "popfw", "PUSHA": "pushaw", "PUSHF": "pushfw", "SCASD": "scasl", "FDIV ST(i), ST(0)": "fdivr", "FDIVR ST(i), ST(0)": "fdiv", "FDIVP ST(i), ST(0)": "fdivrp", "FDIVRP ST(i), ST(0)": "fdivp", "FSUB ST(i), ST(0)": "fsubr", "FSUBR ST(i), ST(0)": "fsub", "FSUBP ST(i), ST(0)": "fsubrp", "FSUBRP ST(i), ST(0)": "fsubp", "MOV r64op, imm64": "movabsq", "MOV moffs64, RAX": "movabsq", "MOV RAX, moffs64": "movabsq", "MOV moffs8, AL": "movb/movb/movabsb", "MOV AL, moffs8": "movb/movb/movabsb", "LGDT m16&32": "lgdtw/lgdtl", "LIDT m16&32": "lidtw/lidtl", "SGDT m": "sgdtw/sgdtl/sgdt", "SIDT m": "sidtw/sidtl/sidt", "LEAVE": "leavew/leavel/leaveq", "MOVBE r16, m16": "movbeww", "MOVBE m16, r16": "movbeww", "MOVBE m32, r32": "movbell", "MOVBE r32, m32": "movbell", "MOVBE m64, r64": "movbeqq", "MOVBE r64, m64": "movbeqq", "MOVSX r16, r/m16": "movsww", "MOVSX r16, r/m8": "movsbw", "MOVSX r32, r/m16": "movswl", "MOVSX r32, r/m8": "movsbl", "MOVSX r64, r/m16": "movswq", "MOVSX r64, r/m8": "movsbq", "MOVSXD r64, r/m32": "movslq", "MOVZX r16, r/m16": "movzww", "MOVZX r16, r/m8": "movzbw", "MOVZX r32, r/m16": "movzwl", "MOVZX r32, r/m8": "movzbl", "MOVZX r64, r/m16": "movzwq", "MOVZX r64, r/m8": "movzbq", "CALL r/m16": "callw*", "CALL r/m32": "calll*", "CALL r/m64": "callq*", "JMP r/m16": "jmpw*", "JMP r/m32": "jmpl*", "JMP r/m64": "jmpq*", "CALL_FAR m16:16": "lcallw*", "CALL_FAR m16:32": "lcalll*", "CALL_FAR m16:64": "lcallq*", "JMP_FAR m16:16": "ljmpw*", "JMP_FAR m16:32": "ljmpl*", "JMP_FAR m16:64": "ljmpq*", "CALL_FAR ptr16:16": "lcallw", "CALL_FAR ptr16:32": "lcalll", "JMP_FAR ptr16:16": "ljmpw", "JMP_FAR ptr16:32": "ljmpl", "STR r32/m16": "str{l/w}", "SMSW r32/m16": "smsw{l/w}", "SLDT r32/m16": "sldt{l/w}", "MOV Sreg, r32/m16": "mov{l/w}", "MOV r32/m16, Sreg": "mov{l/w}", "STR r64/m16": "str{q/w}", "SMSW r64/m16": "smsw{q/w}", "SLDT r64/m16": "sldt{q/w}", "MOV Sreg, r64/m16": "mov{q/w}", "MOV r64/m16, Sreg": "mov{q/w}", "FLDENV m14/28byte": "fldenvs/fldenvl", "FNSAVE m94/108byte": "fnsaves/fnsavel", "FNSTENV m14/28byte": "fnstenvs/fnstenvl", "FRSTOR m94/108byte": "frstors/frstorl", "IRETD": "iretl", "IRET": "iretw", "RET_FAR imm16u": "lretw/lretl/lretl", "RET_FAR": "lretw/lretl/lretl", "ENTER imm16, imm8b": "enterw/enterl/enterq", "RET": "retw/retl/retq", "SYSRET": "sysretw/sysretl/sysretl", "RET imm16u": "retw/retl/retq", "PUSH CS": "pushw/pushl/pushq", "PUSH DS": "pushw/pushl/pushq", "PUSH ES": "pushw/pushl/pushq", "PUSH FS": "pushw/pushl/pushq", "PUSH GS": "pushw/pushl/pushq", "PUSH SS": "pushw/pushl/pushq", "PUSH imm16": "pushw", "POP CS": "popw/popl/popq", "POP DS": "popw/popl/popq", "POP ES": "popw/popl/popq", "POP FS": "popw/popl/popq", "POP GS": "popw/popl/popq", "POP SS": "popw/popl/popq", "PUSH imm32": "-/pushl/pushq", "PUSH imm8": "pushw/pushl/pushq" }

let start_arg = ({string: integer}) { "CRC32": 1 }

let go_size_suffix = ({string: {integer: string}}) { "BSWAP": ({integer: string}) { 16: "W", 32: "L", 64: "Q" } }

let go_opcode = ({string: string}) { "CBW": "CBW", "CDQ": "CDQ", "CDQE": "CDQE", "CQO": "CQO", "CWD": "CWD", "CWDE": "CWDE", "SYSRET": "SYSRET", "MOVABSQ": "MOVQ", "CVTPD2DQ": "CVTPD2PL", "CVTDQ2PD": "CVTPL2PD", "CVTDQ2PS": "CVTPL2PS", "CVTPS2DQ": "CVTPS2PL", "CVTSD2SI": "CVTSD2SL", "CVTSD2SIQ": "CVTSD2SQ", "CVTSI2SDL": "CVTSL2SD", "CVTSI2SDQ": "CVTSQ2SD", "CVTSI2SSL": "CVTSL2SS", "CVTSI2SSQ": "CVTSQ2SS", "CVTSS2SI": "CVTSS2SL", "CVTSS2SIQ": "CVTSS2SQ", "CVTTPD2DQ": "CVTTPD2PL", "CVTTPS2DQ": "CVTTPS2PL", "CVTTSD2SI": "CVTTSD2SL", "CVTTSD2SIQ": "CVTTSD2SQ", "CVTTSS2SI": "CVTTSS2SL", "CVTTSS2SIQ": "CVTTSS2SQ", "LOOPE": "LOOPEQ", "MASKMOVDQU": "MASKMOVOU", "MOVDQA": "MOVO", "MOVDQU": "MOVOU", "MOVNTDQ": "MOVNTO", "MOVQ2DQ": "MOVQOZX", "MOVDQ2Q": "MOVQ", "MOVSBL": "MOVBLSX", "MOVSBQ": "MOVBQSX", "MOVSBW": "MOVBWSX", "MOVSLQ": "MOVLQSX", "MOVSWL": "MOVWLSX", "MOVSWQ": "MOVWQSX", "MOVZBL": "MOVBLZX", "MOVZBQ": "MOVBQZX", "MOVZBW": "MOVBWZX", "MOVZLQ": "MOVLQZX", "MOVZWL": "MOVWLZX", "MOVZWQ": "MOVWQZX", "PACKSSDW": "PACKSSLW", "PADDD": "PADDL", "PCMPEQD": "PCMPEQL", "PCMPGTD": "PCMPGTL", "PMADDWD": "PMADDWL", "PMULUDQ": "PMULULQ", "PSLLD": "PSLLL", "PSLLDQ": "PSLLO", "PSRAD": "PSRAL", "PSRLD": "PSRLL", "PSRLDQ": "PSRLO", "PSUBD": "PSUBL", "PUNPCKLWD": "PUNPCKLWL", "PUNPCKHDQ": "PUNPCKHLQ", "PUNPCKHWD": "PUNPCKHWL", "PUNPCKLDQ": "PUNPCKLLQ", "PUSHA": "PUSHAW", "PUSHAD": "PUSHAL", "PUSHF": "PUSHFW", "PUSHFD": "PUSHFL", "RET_FAR": "RETFW/RETFL/RETFQ", "CALLQ": "CALL", "CALLL": "CALL", "CALLW": "CALL", "MOVSXDW": "MOVWQSX", "MOVSXDL": "MOVLQSX", "SHLDW": "SHLW", "SHLDL": "SHLL", "SHLDQ": "SHLQ", "SHRDW": "SHRW", "SHRDL": "SHRL", "SHRDQ": "SHRQ", "CMOVAW": "CMOVWHI", "CMOVAEW": "CMOVWCC", "CMOVBW": "CMOVWCS", "CMOVBEW": "CMOVWLS", "CMOVCW": "CMOVWCS", "CMOVCCW": "CMOVWCC", "CMOVCSW": "CMOVWCS", "CMOVEW": "CMOVWEQ", "CMOVEQW": "CMOVWEQ", "CMOVGW": "CMOVWGT", "CMOVGEW": "CMOVWGE", "CMOVGTW": "CMOVWGT", "CMOVHIW": "CMOVWHI", "CMOVHSW": "CMOVWCC", "CMOVLW": "CMOVWLT", "CMOVLEW": "CMOVWLE", "CMOVLSW": "CMOVWLS", "CMOVLTW": "CMOVWLT", "CMOVLOW": "CMOVWCS", "CMOVMIW": "CMOVWMI", "CMOVNAW": "CMOVWLS", "CMOVNAEW": "CMOVWCS", "CMOVNBW": "CMOVWCC", "CMOVNBEW": "CMOVWHI", "CMOVNCW": "CMOVWCC", "CMOVNEW": "CMOVWNE", "CMOVNGW": "CMOVWLE", "CMOVNGEW": "CMOVWLT", "CMOVNLW": "CMOVWGE", "CMOVNLEW": "CMOVWGT", "CMOVNOW": "CMOVWOC", "CMOVNPW": "CMOVWPC", "CMOVNSW": "CMOVWPL", "CMOVNZW": "CMOVWNE", "CMOVOW": "CMOVWOS", "CMOVOCW": "CMOVWOC", "CMOVOSW": "CMOVWOS", "CMOVPW": "CMOVWPS", "CMOVPCW": "CMOVWPC", "CMOVPEW": "CMOVWPS", "CMOVPOW": "CMOVWPC", "CMOVPSW": "CMOVWPS", "CMOVSW": "CMOVWMI", "CMOVZW": "CMOVWEQ", "CMOVAL": "CMOVLHI", "CMOVAEL": "CMOVLCC", "CMOVBL": "CMOVLCS", "CMOVBEL": "CMOVLLS", "CMOVCL": "CMOVLCS", "CMOVCCL": "CMOVLCC", "CMOVCSL": "CMOVLCS", "CMOVEL": "CMOVLEQ", "CMOVEQL": "CMOVLEQ", "CMOVGL": "CMOVLGT", "CMOVGEL": "CMOVLGE", "CMOVGTL": "CMOVLGT", "CMOVHIL": "CMOVLHI", "CMOVHSL": "CMOVLCC", "CMOVLL": "CMOVLLT", "CMOVLEL": "CMOVLLE", "CMOVLSL": "CMOVLLS", "CMOVLTL": "CMOVLLT", "CMOVLOL": "CMOVLCS", "CMOVMIL": "CMOVLMI", "CMOVNAL": "CMOVLLS", "CMOVNAEL": "CMOVLCS", "CMOVNBL": "CMOVLCC", "CMOVNBEL": "CMOVLHI", "CMOVNCL": "CMOVLCC", "CMOVNEL": "CMOVLNE", "CMOVNGL": "CMOVLLE", "CMOVNGEL": "CMOVLLT", "CMOVNLL": "CMOVLGE", "CMOVNLEL": "CMOVLGT", "CMOVNOL": "CMOVLOC", "CMOVNPL": "CMOVLPC", "CMOVNSL": "CMOVLPL", "CMOVNZL": "CMOVLNE", "CMOVOL": "CMOVLOS", "CMOVOCL": "CMOVLOC", "CMOVOSL": "CMOVLOS", "CMOVPL": "CMOVLPS", "CMOVPCL": "CMOVLPC", "CMOVPEL": "CMOVLPS", "CMOVPOL": "CMOVLPC", "CMOVPSL": "CMOVLPS", "CMOVSL": "CMOVLMI", "CMOVZL": "CMOVLEQ", "CMOVAQ": "CMOVQHI", "CMOVAEQ": "CMOVQCC", "CMOVBQ": "CMOVQCS", "CMOVBEQ": "CMOVQLS", "CMOVCQ": "CMOVQCS", "CMOVCCQ": "CMOVQCC", "CMOVCSQ": "CMOVQCS", "CMOVEQ": "CMOVQEQ", "CMOVEQQ": "CMOVQEQ", "CMOVGQ": "CMOVQGT", "CMOVGEQ": "CMOVQGE", "CMOVGTQ": "CMOVQGT", "CMOVHIQ": "CMOVQHI", "CMOVHSQ": "CMOVQCC", "CMOVLQ": "CMOVQLT", "CMOVLEQ": "CMOVQLE", "CMOVLSQ": "CMOVQLS", "CMOVLTQ": "CMOVQLT", "CMOVLOQ": "CMOVQCS", "CMOVMIQ": "CMOVQMI", "CMOVNAQ": "CMOVQLS", "CMOVNAEQ": "CMOVQCS", "CMOVNBQ": "CMOVQCC", "CMOVNBEQ": "CMOVQHI", "CMOVNCQ": "CMOVQCC", "CMOVNEQ": "CMOVQNE", "CMOVNGQ": "CMOVQLE", "CMOVNGEQ": "CMOVQLT", "CMOVNLQ": "CMOVQGE", "CMOVNLEQ": "CMOVQGT", "CMOVNOQ": "CMOVQOC", "CMOVNPQ": "CMOVQPC", "CMOVNSQ": "CMOVQPL", "CMOVNZQ": "CMOVQNE", "CMOVOQ": "CMOVQOS", "CMOVOCQ": "CMOVQOC", "CMOVOSQ": "CMOVQOS", "CMOVPQ": "CMOVQPS", "CMOVPCQ": "CMOVQPC", "CMOVPEQ": "CMOVQPS", "CMOVPOQ": "CMOVQPC", "CMOVPSQ": "CMOVQPS", "CMOVSQ": "CMOVQMI", "CMOVZQ": "CMOVQEQ", "SETA": "SETHI", "SETAE": "SETCC", "SETB": "SETCS", "SETBE": "SETLS", "SETC": "SETCS", "SETCC": "SETCC", "SETCS": "SETCS", "SETE": "SETEQ", "SETEQ": "SETEQ", "SETG": "SETGT", "SETGE": "SETGE", "SETGT": "SETGT", "SETHI": "SETHI", "SETHS": "SETCC", "SETL": "SETLT", "SETLE": "SETLE", "SETLS": "SETLS", "SETLT": "SETLT", "SETLO": "SETCS", "SETMI": "SETMI", "SETNA": "SETLS", "SETNAE": "SETCS", "SETNB": "SETCC", "SETNBE": "SETHI", "SETNC": "SETCC", "SETNE": "SETNE", "SETNG": "SETLE", "SETNGE": "SETLT", "SETNL": "SETGE", "SETNLE": "SETGT", "SETNO": "SETOC", "SETNP": "SETPC", "SETNS": "SETPL", "SETNZ": "SETNE", "SETO": "SETOS", "SETOC": "SETOC", "SETOS": "SETOS", "SETP": "SETPS", "SETPC": "SETPC", "SETPE": "SETPS", "SETPO": "SETPC", "SETPS": "SETPS", "SETS": "SETMI", "SETZ": "SETEQ", "FADD": "FADDD", "FADDP": "FADDDP", "FADDS": "FADDF", "FCOM": "FCOMD", "FCOMS": "FCOMF", "FCOMPS": "FCOMFP", "FDIV": "FDIVD", "FDIVS": "FDIVF", "FDIVRS": "FDIVFR" }
