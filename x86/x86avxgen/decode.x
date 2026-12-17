// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import fmt
import log
import regexp
import strings
import "golang.org/x/arch/x86/xeddata"

// encoding is decoded XED instruction pattern.
struct Encoding {
    opbyte: string,
    opdigit: string,
    vex: struct { export p: string `json:"P"`, export l: string `json:"L"`, export m: string `json:"M"`, export w: string `json:"W"` },
    evex_scale: string,
    evex_bcst_scale: string,
    evex: struct { export sae: boolean `json:"SAE"`, export rounding: boolean `json:"Rounding"`, export zeroing: boolean `json:"Zeroing"` },
}

struct Decoder {
    ctx: &Context,
    insts: [&Instruction],
}

// decodeGroups fills ctx.groups with decoded instruction groups.
//
// Reads XED objects from ctx.xedPath.
function decode_groups(mutable ctx: &Context) {
    let d = Decoder { ctx: ctx }
    let mutable groups = ({string: [&Instruction]})::new()
    for inst in d.decode_all() {
        groups[inst.opcode] = groups[inst.opcode].appending(inst)
    }
    for (op, insts) in groups {
        ctx.groups = ctx.groups.appending(&InstGroup { opcode: op, list: insts })
    }
}

// DecodeAll decodes every XED instruction.
export function (mutable d: &Decoder).decode_all() -> [&Instruction] {
    let err = xeddata::walk_insts(d.ctx.xed_path, function(mutable inst: &xeddata::Inst) {
        inst.pattern = xeddata::expand_states(d.ctx.db, inst.pattern)
        let pset = xeddata::new_pattern_set(inst.pattern)
        let opcode = inst.iclass
        when {
            (inst.has_attribute("AMDONLY") or (inst.extension == "XOP")) => {
                return
            }
            (not pset.is("VEX") and not pset.is("EVEX")) => {
                return
            }
            (inst.real_opcode == "N") => {
                return
            }
        }
        pset.replace("FIX_ROUND_LEN128()", "VL=0")
        pset.replace("FIX_ROUND_LEN512()", "VL=2")
        let (mask, args) = d.decode_args(pset, inst)
        d.insts = d.insts.appending(&Instruction { pset: pset, opcode: opcode, mask: mask, args: args, enc: d.decode_pattern(pset, inst) })
    })
    if err != nil {
        log::fatalf("walk insts: %v", err)
    }
    return d.insts
}

// registerArgs maps XED argument name RHS to its decoded version.
let register_args = ({string: Argument}) { "GPR32_R()": Argument { ytype: "Yrl", zkind: "reg" }, "GPR64_R()": Argument { ytype: "Yrl", zkind: "reg" }, "VGPR32_R()": Argument { ytype: "Yrl", zkind: "reg" }, "VGPR64_R()": Argument { ytype: "Yrl", zkind: "reg" }, "VGPR32_N()": Argument { ytype: "Yrl", zkind: "regV" }, "VGPR64_N()": Argument { ytype: "Yrl", zkind: "regV" }, "GPR32_B()": Argument { ytype: "Yrl", zkind: "reg/mem" }, "GPR64_B()": Argument { ytype: "Yrl", zkind: "reg/mem" }, "VGPR32_B()": Argument { ytype: "Yrl", zkind: "reg/mem" }, "VGPR64_B()": Argument { ytype: "Yrl", zkind: "reg/mem" }, "XMM_R()": Argument { ytype: "Yxr", zkind: "reg" }, "XMM_R3()": Argument { ytype: "YxrEvex", zkind: "reg" }, "XMM_N()": Argument { ytype: "Yxr", zkind: "regV" }, "XMM_N3()": Argument { ytype: "YxrEvex", zkind: "regV" }, "XMM_B()": Argument { ytype: "Yxr", zkind: "reg/mem" }, "XMM_B3()": Argument { ytype: "YxrEvex", zkind: "reg/mem" }, "XMM_SE()": Argument { ytype: "Yxr", zkind: "regIH" }, "YMM_R()": Argument { ytype: "Yyr", zkind: "reg" }, "YMM_R3()": Argument { ytype: "YyrEvex", zkind: "reg" }, "YMM_N()": Argument { ytype: "Yyr", zkind: "regV" }, "YMM_N3()": Argument { ytype: "YyrEvex", zkind: "regV" }, "YMM_B()": Argument { ytype: "Yyr", zkind: "reg/mem" }, "YMM_B3()": Argument { ytype: "YyrEvex", zkind: "reg/mem" }, "YMM_SE()": Argument { ytype: "Yyr", zkind: "regIH" }, "ZMM_R3()": Argument { ytype: "Yzr", zkind: "reg" }, "ZMM_N3()": Argument { ytype: "Yzr", zkind: "regV" }, "ZMM_B3()": Argument { ytype: "Yzr", zkind: "reg/mem" }, "MASK_R()": Argument { ytype: "Yk", zkind: "reg" }, "MASK_N()": Argument { ytype: "Yk", zkind: "regV" }, "MASK_B()": Argument { ytype: "Yk", zkind: "reg/mem" }, "MASKNOT0()": Argument { ytype: "Yknot0", zkind: "kmask" }, "MASK1()": Argument { ytype: "MASK1()", zkind: "MASK1()" } }

function (d: &Decoder).decode_args(pset: xeddata::PatternSet, inst: &xeddata::Inst) -> (&Argument, [&Argument]) {
    let mutable mask: &Argument = nil
    _ = mask
    let mutable args: [&Argument] = nil
    _ = args
    for (i, f) in strings::fields(inst.operands) {
        let (xarg, err) = xeddata::new_operand(d.ctx.db, f)
        if err != nil {
            log::fatalf("%s: args[%d]: %v", inst, i, err)
        }
        when {
            (xarg.action == "") => {
                continue
            }
            not xarg.is_visible() => {
                continue
            }
        }
        let mutable arg = &Argument {}
        args = args.appending(arg)
        when xarg.name_lhs() is {
            "IMM0" => {
                if xarg.width != "b" {
                    log::fatalf("%s: args[%d]: expected width=b, found %s", inst, i, xarg.width)
                }
                if pset["IMM0SIGNED=1"] {
                    arg.ytype = "Yi8"
                } else {
                    arg.ytype = "Yu8"
                }
                arg.zkind = "imm8"
            }
            "REG0" | "REG1" | "REG2" | "REG3" => {
                let rhs = xarg.name_rhs()
                if rhs == "MASK1()" {
                    mask = arg
                }
                *arg = register_args[rhs]
                if arg.ytype == "" {
                    log::fatalf("%s: args[%d]: unexpected %s reg", inst, i, rhs)
                }
                if xarg.attributes["MULTISOURCE4"] {
                    arg.ytype += "Multi4"
                }
            }
            "MEM0" => {
                arg.ytype = pset.match_or_default("Ym", "VMODRM_XMM()", "Yxvm", "VMODRM_YMM()", "Yyvm", "UISA_VMODRM_XMM()", "YxvmEvex", "UISA_VMODRM_YMM()", "YyvmEvex", "UISA_VMODRM_ZMM()", "Yzvm")
                arg.zkind = "reg/mem"
            }
            _ => {
                log::fatalf("%s: args[%d]: unexpected %s", inst, i, xarg.name_rhs())
            }
        }
    }
    {
        let mutable i_1 = (args.length() / 2) - 1
        while i_1 >= 0 {
            let j = args.length() - 1 - i_1
            (args[i_1], args[j]) = (args[j], args[i_1])
            i_1 -= 1
        }
    }
    return (mask, args)
}

function (d: &Decoder).decode_pattern(pset: xeddata::PatternSet, inst: &xeddata::Inst) -> &Encoding {
    let mutable enc: Encoding = Encoding {}
    enc.opdigit = d.find_opdigit(pset)
    enc.opbyte = d.find_opbyte(pset, inst)
    if strings::contains(inst.attributes, "DISP8_") {
        enc.evex_scale = d.find_evex_scale(pset)
        enc.evex_bcst_scale = d.find_evex_bcst_scale(pset, inst)
    }
    enc.vex.p = pset.match("VEX_PREFIX=1", "66", "VEX_PREFIX=2", "F2", "VEX_PREFIX=3", "F3")
    enc.vex.m = pset.match("MAP=1", "0F", "MAP=2", "0F38", "MAP=3", "0F3A")
    enc.vex.l = pset.match_or_default("128", "VL=0", "128", "VL=1", "256", "VL=2", "512")
    enc.vex.w = pset.match_or_default("W0", "REXW=0", "W0", "REXW=1", "W1")
    if pset.is("EVEX") {
        enc.evex.sae = strings::contains(inst.operands, "TXT=SAESTR")
        enc.evex.rounding = strings::contains(inst.operands, "TXT=ROUNDC")
        enc.evex.zeroing = strings::contains(inst.operands, "TXT=ZEROSTR")
    }
    let parts = ([&string; 6]) { &enc.evex_scale, &enc.evex_bcst_scale, &enc.vex.p, &enc.vex.m, &enc.vex.l, &enc.vex.w }
    for p in parts {
        if *p == "" {
            continue
        }
        if pset.is("EVEX") {
            *p = "evex" + *p
        } else {
            *p = "vex" + *p
        }
    }
    return &enc
}

function (d: &Decoder).find_opdigit(pset: xeddata::PatternSet) -> string {
    let reg = pset.index("REG[0b000]", "REG[0b001]", "REG[0b010]", "REG[0b011]", "REG[0b100]", "REG[0b101]", "REG[0b110]", "REG[0b111]")
    if reg != -1 {
        return fmt::sprintf("0%d", reg)
    }
    return ""
}

// opbyteRE matches uint8 hex literal.
let opbyte_re = regexp::must_compile("0x[0-9A-F]{2}")

function (d: &Decoder).find_opbyte(pset: xeddata::PatternSet, inst: &xeddata::Inst) -> string {
    let mutable opbyte = ""
    for k in pset.keys() {
        if opbyte_re.match_string(k) {
            if opbyte == "" {
                opbyte = k
            } else {
                log::fatalf("%s: multiple opbytes", inst)
            }
        }
    }
    return opbyte
}

function (d: &Decoder).find_evex_scale(pset: xeddata::PatternSet) -> string {
    when {
        pset["NELEM_FULL()"] | pset["NELEM_FULLMEM()"] => {
            return pset.match("VL=0", "N16", "VL=1", "N32", "VL=2", "N64")
        }
        pset["NELEM_MOVDDUP()"] => {
            return pset.match("VL=0", "N8", "VL=1", "N32", "VL=2", "N64")
        }
        pset["NELEM_HALF()"] | pset["NELEM_HALFMEM()"] => {
            return pset.match("VL=0", "N8", "VL=1", "N16", "VL=2", "N32")
        }
        pset["NELEM_QUARTERMEM()"] => {
            return pset.match("VL=0", "N4", "VL=1", "N8", "VL=2", "N16")
        }
        pset["NELEM_EIGHTHMEM()"] => {
            return pset.match("VL=0", "N2", "VL=1", "N4", "VL=2", "N8")
        }
        pset["NELEM_TUPLE2()"] => {
            return pset.match("ESIZE_32_BITS()", "N8", "ESIZE_64_BITS()", "N16")
        }
        pset["NELEM_TUPLE4()"] => {
            return pset.match("ESIZE_32_BITS()", "N16", "ESIZE_64_BITS()", "N32")
        }
        pset["NELEM_TUPLE8()"] => {
            return "N32"
        }
        pset["NELEM_MEM128()"] | pset["NELEM_TUPLE1_4X()"] => {
            return "N16"
        }
    }
    let scalars = ([string; 13]) { "NELEM_SCALAR()", "NELEM_GSCAT()", "NELEM_GPR_READER()", "NELEM_GPR_READER_BYTE()", "NELEM_GPR_READER_WORD()", "NELEM_GPR_WRITER_STORE()", "NELEM_GPR_WRITER_STORE_BYTE()", "NELEM_GPR_WRITER_STORE_WORD()", "NELEM_GPR_WRITER_LDOP_D()", "NELEM_GPR_WRITER_LDOP_Q()", "NELEM_TUPLE1()", "NELEM_TUPLE1_BYTE()", "NELEM_TUPLE1_WORD()" }
    for scalar in scalars {
        if pset[scalar] {
            return pset.match("ESIZE_8_BITS()", "N1", "ESIZE_16_BITS()", "N2", "ESIZE_32_BITS()", "N4", "ESIZE_64_BITS()", "N8")
        }
    }
    return ""
}

function (d: &Decoder).find_evex_bcst_scale(pset: xeddata::PatternSet, inst: &xeddata::Inst) -> string {
    when {
        pset["NELEM_FULL()"] => {
            return pset.match("ESIZE_32_BITS()", "BcstN4", "ESIZE_64_BITS()", "BcstN8")
        }
        pset["NELEM_HALF()"] => {
            return "BcstN4"
        }
        _ => {
            if inst.has_attribute("BROADCAST_ENABLED") {
                log::fatalf("%s: unexpected tuple for bcst", inst)
            }
            return ""
        }
    }
}
