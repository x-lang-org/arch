// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// genavx generates data tables for AVX instructions based on XED data,
// used in x86asm.

module main

import bytes
import flag
import fmt
import x.format
import log
import os
import regexp
import sort
import strings
import "golang.org/x/arch/x86/xeddata"

let mutable db: &xeddata::Database
let mutable xed_path: string
let mutable out_file: string

function main() {
    log::set_prefix("genavx: ")
    log::set_flags(0)
    flag::string_var(&xed_path, "xedPath", "", "XED datafiles location")
    flag::string_var(&out_file, "o", "", "output file (stdout if empty)")
    flag::parse()
    if xed_path == "" {
        xed_path = os::getenv("XEDPATH")
    }
    if xed_path == "" {
        log::fatalf("XEDPATH not set and -xedPath not provided")
    }
    let mutable err: Error = nil
    (db, err) = xeddata::new_database(xed_path)
    if err != nil {
        log::fatalf("open database: %v", err)
    }
    generate()
}

struct Instruction {
    iclass: string,
    opcode: string,
    opbyte: string,
    opdigit: string,
    vex_l: string,
    vex_w: string,
    vex_p: string,
    map_select: string,
    evex: boolean,
    args: [string],
    ismem: integer,
    disp_scale: integer,
    bcst_scale: integer,
    mem_bytes: uint8,
    vsib: boolean,
    no_mod_rm: boolean,
}

let register_args = ({string: string}) { "GPR32_R()": "argGPR32_R", "GPR64_R()": "argGPR64_R", "VGPR32_R()": "argGPR32_R", "VGPR64_R()": "argGPR64_R", "VGPR32_N()": "argGPR32_N", "VGPR64_N()": "argGPR64_N", "GPR32_B()": "argGPR32_B", "GPR64_B()": "argGPR64_B", "VGPR32_B()": "argGPR32_B", "VGPR64_B()": "argGPR64_B", "XMM_R()": "argXmm_R", "XMM_R3()": "argXmmEvex_R", "XMM_N()": "argXmm_N", "XMM_N3()": "argXmmEvex_N", "XMM_B()": "argXmm_B", "XMM_B3()": "argXmmEvex_B", "XMM_SE()": "argXmm_SE", "YMM_R()": "argYmm_R", "YMM_R3()": "argYmmEvex_R", "YMM_N()": "argYmm_N", "YMM_N3()": "argYmmEvex_N", "YMM_B()": "argYmm_B", "YMM_B3()": "argYmmEvex_B", "YMM_SE()": "argYmm_SE", "ZMM_R3()": "argZmm_R", "ZMM_N3()": "argZmm_N", "ZMM_B3()": "argZmm_B", "MASK_R()": "argK_R", "MASK_N()": "argK_N", "MASK_B()": "argK_B", "MASKNOT0()": "argKnot0" }

function generate() {
    let mutable insts: [&Instruction] = nil
    let err_1 = xeddata::walk_insts(xed_path, function(mutable inst: &xeddata::Inst) {
        inst.pattern = xeddata::expand_states(db, inst.pattern)
        let pset = xeddata::new_pattern_set(inst.pattern)
        if inst.has_attribute("AMDONLY") or (inst.extension == "XOP") {
            return
        }
        if not pset.is("VEX") and not pset.is("EVEX") {
            return
        }
        let avx = strings::has_prefix(inst.iclass, "V") or strings::has_prefix(inst.iclass, "K")
        let bmi = pset.is("VEX") and ((inst.extension == "BMI1") or (inst.extension == "BMI2"))
        if not avx and not bmi {
            return
        }
        if inst.real_opcode == "N" {
            return
        }
        let mutable dec = &Instruction { iclass: inst.iclass, evex: pset.is("EVEX"), vsib: strings::contains(inst.iclass, "GATHER") or strings::contains(inst.iclass, "SCATTER") }
        dec.opdigit = find_opdigit(pset)
        dec.opbyte = find_opbyte(pset)
        dec.no_mod_rm = not has_mod_rm(pset)
        for f in strings::fields(inst.operands) {
            let (xarg, err) = xeddata::new_operand(db, f)
            if err != nil {
                continue
            }
            if (xarg.action == "") or not xarg.is_visible() {
                continue
            }
            let name = xarg.name_lhs()
            when name is {
                "IMM0" => {
                    if pset["IMM0SIGNED=1"] {
                        dec.args = dec.args.appending("argImm8")
                    } else {
                        dec.args = dec.args.appending("argImm8u")
                    }
                }
                "REG0" | "REG1" | "REG2" | "REG3" => {
                    let rhs = xarg.name_rhs()
                    if rhs == "MASK1()" {
                        dec.args = dec.args.appending("argKmask")
                        continue
                    }
                    let arg = register_args[rhs]
                    if arg == "" {
                        log::printf("unknown reg: %s", rhs)
                        return
                    }
                    dec.args = dec.args.appending(arg)
                }
                "MEM0" => {
                    dec.args = dec.args.appending("argM")
                }
            }
        }
        dec.vex_p = pset.match("VEX_PREFIX=1", "1", "VEX_PREFIX=2", "2", "VEX_PREFIX=3", "3")
        if dec.vex_p == "" {
            dec.vex_p = "0"
        }
        dec.map_select = pset.match("MAP=1", "1", "MAP=2", "2", "MAP=3", "3")
        dec.vex_l = pset.match("VL=0", "0", "VL=1", "1", "VL=2", "2")
        if dec.vex_l == "" {
            dec.vex_l = "0"
        }
        dec.vex_w = pset.match("REXW=1", "1")
        if dec.vex_w == "" {
            dec.vex_w = "0"
        }
        dec.ismem = -1
        if pset.is("MemOnly") {
            dec.ismem = 1
        } else if pset.is("RegOnly") {
            dec.ismem = 0
        }
        if strings::contains(inst.attributes, "DISP8_") {
            dec.disp_scale = evex_scale(pset)
            dec.bcst_scale = evex_bcst_scale(pset, inst)
        }
        for op in strings::fields(inst.operands) {
            if strings::has_prefix(op, "MEM") {
                let parts = strings::split(op, ":")
                if parts.length() >= 3 {
                    let wcode = parts[2]
                    let size_str = db.width_size(wcode, xeddata::OP_SIZE64)
                    if size_str != "" {
                        let mutable size: integer = 0
                        fmt::sscanf(size_str, "%d", &size)
                        if strings::has_suffix(size_str, "bits") {
                            size /= 8
                        }
                        dec.mem_bytes = (size as uint8)
                    }
                }
                break
            }
        }
        insts = insts.appending(dec)
    })
    if err_1 != nil {
        log::fatalf("walk: %v", err_1)
    }
    print_tables(out_file, insts)
}

function find_opdigit(pset: xeddata::PatternSet) -> string {
    let reg = pset.index("REG[0b000]", "REG[0b001]", "REG[0b010]", "REG[0b011]", "REG[0b100]", "REG[0b101]", "REG[0b110]", "REG[0b111]")
    if reg != -1 {
        return fmt::sprintf("%d", reg)
    }
    return ""
}

// hasModRM reports whether the pattern has a ModRM byte, i.e. whether
// it constrains or binds any of the MOD, REG or RM fields.
// Most VEX/EVEX instructions do, but VZEROALL and VZEROUPPER don't.
function has_mod_rm(pset: xeddata::PatternSet) -> boolean {
    for k in pset.keys() {
        for f in ([string]) { "MOD", "REG", "RM" } {
            if strings::has_prefix(k, f + "[") or strings::has_prefix(k, f + "=") or strings::has_prefix(k, f + "!=") {
                return true
            }
        }
    }
    return false
}

let opbyte_re = regexp::must_compile("0x[0-9A-F]{2}")

function find_opbyte(pset: xeddata::PatternSet) -> string {
    for k in pset.keys() {
        if opbyte_re.match_string(k) {
            return k
        }
    }
    return ""
}

// evexScale returns the scaling factor for EVEX compressed displacement
// when broadcasting is not used.
//
// E.g. (in Intel syntax) for "VADDPS ZMM1, ZMM2, [RAX+64]",
// the scale factor is 64, the disp8 value in the encoding is 1.
function evex_scale(pset: xeddata::PatternSet) -> integer {
    let mutable scale_str = ""
    when {
        pset["NELEM_FULL()"] | pset["NELEM_FULLMEM()"] => {
            scale_str = pset.match("VL=0", "N16", "VL=1", "N32", "VL=2", "N64")
        }
        pset["NELEM_MOVDDUP()"] => {
            scale_str = pset.match("VL=0", "N8", "VL=1", "N32", "VL=2", "N64")
        }
        pset["NELEM_HALF()"] | pset["NELEM_HALFMEM()"] => {
            scale_str = pset.match("VL=0", "N8", "VL=1", "N16", "VL=2", "N32")
        }
        pset["NELEM_QUARTERMEM()"] => {
            scale_str = pset.match("VL=0", "N4", "VL=1", "N8", "VL=2", "N16")
        }
        pset["NELEM_EIGHTHMEM()"] => {
            scale_str = pset.match("VL=0", "N2", "VL=1", "N4", "VL=2", "N8")
        }
        pset["NELEM_TUPLE2()"] => {
            scale_str = pset.match("ESIZE_32_BITS()", "N8", "ESIZE_64_BITS()", "N16")
        }
        pset["NELEM_TUPLE4()"] => {
            scale_str = pset.match("ESIZE_32_BITS()", "N16", "ESIZE_64_BITS()", "N32")
        }
        pset["NELEM_TUPLE8()"] => {
            scale_str = "N32"
        }
        pset["NELEM_MEM128()"] | pset["NELEM_TUPLE1_4X()"] => {
            scale_str = "N16"
        }
    }
    if scale_str == "" {
        let scalars = ([string; 14]) { "NELEM_SCALAR()", "NELEM_GSCAT()", "NELEM_GPR_READER()", "NELEM_GPR_READER_BYTE()", "NELEM_GPR_READER_WORD()", "NELEM_GPR_WRITER_STORE()", "NELEM_GPR_WRITER_STORE_BYTE()", "NELEM_GPR_WRITER_STORE_WORD()", "NELEM_GPR_WRITER_LDOP_D()", "NELEM_GPR_WRITER_LDOP_Q()", "NELEM_TUPLE1()", "NELEM_TUPLE1_BYTE()", "NELEM_TUPLE1_WORD()", "NELEM_ONE()" }
        for scalar in scalars {
            if pset[scalar] {
                scale_str = pset.match("ESIZE_8_BITS()", "N1", "ESIZE_16_BITS()", "N2", "ESIZE_32_BITS()", "N4", "ESIZE_64_BITS()", "N8")
                break
            }
        }
    }
    when scale_str is {
        "N1" => {
            return 1
        }
        "N2" => {
            return 2
        }
        "N4" => {
            return 4
        }
        "N8" => {
            return 8
        }
        "N16" => {
            return 16
        }
        "N32" => {
            return 32
        }
        "N64" => {
            return 64
        }
    }
    return 0
}

// evexBcstScale returns the scaling factor for EVEX compressed displacement
// when broadcasting is used (i.e. evex_b == 1). In this mode, the scale
// factor is the element size, not the full vector size.
//
// E.g. (in Intel syntax) for "VADDPS ZMM1, ZMM2, [RAX+4]{1to16}",
// the scale factor is 4, and the disp8 value in the encoding is 1.
function evex_bcst_scale(pset: xeddata::PatternSet, inst: &xeddata::Inst) -> integer {
    let mutable scale_str = ""
    when {
        pset["NELEM_FULL()"] => {
            scale_str = pset.match("ESIZE_32_BITS()", "BcstN4", "ESIZE_64_BITS()", "BcstN8")
        }
        pset["NELEM_HALF()"] => {
            scale_str = "BcstN4"
        }
        _ => {
            if inst.has_attribute("BROADCAST_ENABLED") {
                scale_str = pset.match("ESIZE_32_BITS()", "BcstN4", "ESIZE_64_BITS()", "BcstN8")
            }
        }
    }
    when scale_str is {
        "BcstN4" => {
            return 4
        }
        "BcstN8" => {
            return 8
        }
    }
    return 0
}

function print_tables(out_file_1: string, insts: [&Instruction]) {
    let mutable groups = ({string: {uint8: [&Instruction]}})::new()
    groups["1"] = ({uint8: [&Instruction]})::new()
    groups["2"] = ({uint8: [&Instruction]})::new()
    groups["3"] = ({uint8: [&Instruction]})::new()
    for inst in insts {
        if inst.opbyte == "" {
            continue
        }
        let opbyte: uint8 = 0
        fmt::sscanf(inst.opbyte, "0x%02X", &opbyte)
        let m = inst.map_select
        if m == "" {
            log::printf("missing map for %s", inst.iclass)
            continue
        }
        groups[m][opbyte] = groups[m][opbyte].appending(inst)
    }
    let buf: bytes::Buffer = bytes::Buffer {}
    fmt::fprintf(&buf, "// Code generated by genavx. DO NOT EDIT.\n\npackage x86asm\n\n")
    let mutable ops_map = ({string: boolean})::new()
    for inst_1 in insts {
        ops_map[inst_1.iclass] = true
    }
    let mutable ops: [string] = nil
    for op in ops_map.keys() {
        ops = ops.appending(op)
    }
    sort::strings(ops)
    fmt::fprintf(&buf, "const (\n")
    fmt::fprintf(&buf, "\t_ Op = iota + maxNonAVXOp\n")
    for op_1 in ops {
        fmt::fprintf(&buf, "\t%s\n", op_1)
    }
    fmt::fprintf(&buf, ")\n\n")
    fmt::fprintf(&buf, "var avxOpNames = []string{\n")
    for op_2 in ops {
        fmt::fprintf(&buf, "\t%s: %q,\n", op_2, op_2)
    }
    fmt::fprintf(&buf, "}\n\n")
    if ops.length() > 0 {
        fmt::fprintf(&buf, "const maxOp = %s\n\n", ops[ops.length() - 1])
    }
    let mutable vsib_ops = ({string: boolean})::new()
    for inst_2 in insts {
        if inst_2.vsib {
            vsib_ops[inst_2.iclass] = true
        }
    }
    let mutable vsib_ops_list: [string] = nil
    for op_3 in vsib_ops.keys() {
        vsib_ops_list = vsib_ops_list.appending(op_3)
    }
    sort::strings(vsib_ops_list)
    fmt::fprintf(&buf, "func isVSIB(op Op) bool {\n")
    fmt::fprintf(&buf, "\tswitch op {\n")
    if vsib_ops_list.length() > 0 {
        fmt::fprintf(&buf, "\tcase ")
        for (i, op_4) in vsib_ops_list {
            if i > 0 {
                fmt::fprintf(&buf, ", ")
            }
            fmt::fprintf(&buf, "%s", op_4)
        }
        fmt::fprintf(&buf, ":\n\t\treturn true\n")
    }
    fmt::fprintf(&buf, "\t}\n")
    fmt::fprintf(&buf, "\treturn false\n")
    fmt::fprintf(&buf, "}\n\n")
    fmt::fprintf(&buf, "type avxOptab struct {\n\top       Op\n\targs     [6]argType\n\tvexP     uint8 // 0=any, 1=none, 2=66, 3=F2, 4=F3\n\tvexL     uint8 // 0=128, 1=256, 2=512\n\tvexW     uint8 // 0=W0, 1=W1\n\topdigit  int8  // -1 if none\n\tismem    int8  // -1 = any, 0 = reg, 1 = mem\n\tevex     bool\n\tdispScale int8\n\tbcstScale int8\n\tmemBytes  uint8\n\tvsib      bool\n\tnoModRM   bool\n}\n\n")
    emit_table(&buf, "avxMap0F", groups["1"])
    emit_table(&buf, "avxMap0F38", groups["2"])
    emit_table(&buf, "avxMap0F3A", groups["3"])
    let (src, err) = format::source(buf.bytes())
    if err != nil {
        log::fatalf("gofmt failed: %v\nsource:\n%s", err, buf.bytes())
    }
    let mutable w = os::stdout
    if out_file_1 != "" {
        let (f, err_1) = os::create(out_file_1)
        if err_1 != nil {
            log::fatalf("create: %v", err_1)
        }
        defer f.close()
        w = f
    }
    {
        let (_, err_2) = w.write(src)
        if err_2 != nil {
            log::fatalf("write: %v", err_2)
        }
    }
}

function emit_table(buf: &bytes::Buffer, name: string, m: {uint8: [&Instruction]}) {
    fmt::fprintf(buf, "var %s = [256][]*avxOptab{\n", name)
    {
        let mutable i = 0
        while i < 256 {
            let list = m[(i as uint8)]
            if list.length() == 0 {
                i += 1
                continue
            }
            fmt::fprintf(buf, "\t%d: {\n", i)
            for inst in list {
                let mutable fields: [string] = nil
                fields = fields.appending(fmt::sprintf("op: %s", inst.iclass))
                if inst.args.length() > 0 {
                    fields = fields.appending(fmt::sprintf("args: [6]argType{%s}", strings::join(inst.args, ", ")))
                }
                if inst.vex_p != "0" {
                    fields = fields.appending(fmt::sprintf("vexP: %s", inst.vex_p))
                }
                if inst.vex_l != "0" {
                    fields = fields.appending(fmt::sprintf("vexL: %s", inst.vex_l))
                }
                if inst.vex_w != "0" {
                    fields = fields.appending(fmt::sprintf("vexW: %s", inst.vex_w))
                }
                if inst.opdigit == "" {
                    fields = fields.appending("opdigit: -1")
                } else if inst.opdigit != "0" {
                    fields = fields.appending(fmt::sprintf("opdigit: %s", inst.opdigit))
                }
                if inst.ismem != 0 {
                    fields = fields.appending(fmt::sprintf("ismem: %d", inst.ismem))
                }
                if inst.evex {
                    fields = fields.appending("evex: true")
                }
                if inst.disp_scale != 0 {
                    fields = fields.appending(fmt::sprintf("dispScale: %d", inst.disp_scale))
                }
                if inst.bcst_scale != 0 {
                    fields = fields.appending(fmt::sprintf("bcstScale: %d", inst.bcst_scale))
                }
                if inst.mem_bytes != 0 {
                    fields = fields.appending(fmt::sprintf("memBytes: %d", inst.mem_bytes))
                }
                if inst.vsib {
                    fields = fields.appending("vsib: true")
                }
                if inst.no_mod_rm {
                    fields = fields.appending("noModRM: true")
                }
                fmt::fprintf(buf, "\t\t{%s},\n", strings::join(fields, ", "))
            }
            fmt::fprintf(buf, "\t},\n")
            i += 1
        }
    }
    fmt::fprintf(buf, "}\n\n")
}
