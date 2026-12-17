// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Armmap constructs the ARM opcode map from the instruction set CSV file.
//
// Usage:
//
//	armmap [-fmt=format] arm.csv
//
// The known output formats are:
//
//	text (default) - print decoding tree in text form
//	decoder - print decoding tables for the armasm package

module main

import bufio
import encoding.csv
import flag
import fmt
import log
import os
import sort
import strconv
import strings

let format = flag::string_val("fmt", "text", "output format: text, decoder")

let mutable input_file: string

function usage() {
    fmt::fprintf(os::stderr, "usage: armmap [-fmt=format] x86.csv\n")
    os::exit(2)
}

function main() {
    log::set_flags(0)
    log::set_prefix("armmap: ")
    flag::usage = usage
    flag::parse()
    if flag::n_arg() != 1 {
        usage()
    }
    input_file = flag::arg(0)
    let mutable print_1: (&Prog) -> unit = nil
    when *format is {
        _ => {
            log::fatalf("unknown output format %q", *format)
        }
        "text" => {
            print_1 = print_text
        }
        "decoder" => {
            print_1 = print_decoder
        }
    }
    let (p, err) = read_csv(flag::arg(0))
    if err != nil {
        log::fatal(err)
    }
    print_1(p)
}

// readCSV reads the CSV file and returns the corresponding Prog.
// It may print details about problems to standard error using the log package.
function read_csv(file: string) -> (&Prog, Error) {
    let (f, mutable err) = os::open(file)
    if err != nil {
        return (nil, err)
    }
    let b = bufio::new_reader(f)
    loop {
        let (c, mutable err_1) = b.read_byte()
        if err_1 != nil {
            break
        }
        if c == '\n' {
            continue
        }
        if c == '#' {
            b.read_bytes('\n')
            continue
        }
        b.unread_byte()
        break
    }
    let (table, _tmp) = csv::new_reader(b).read_all()
    err = _tmp
    if err != nil {
        return (nil, fmt::errorf("parsing %s: %v", file, err))
    }
    if table.length() == 0 {
        return (nil, fmt::errorf("empty csv input"))
    }
    if table[0].length() < 5 {
        return (nil, fmt::errorf("csv too narrow: need at least five columns"))
    }
    let p = &Prog {}
    for row in table {
        add(p, row[0], row[1], row[2], row[3], row[4])
    }
    return (p, nil)
}

export struct Prog {
    export inst: [Inst] `json:"Inst"`,
    export op_ranges: {string: string} `json:"OpRanges"`,
}

export struct Inst {
    export text: string `json:"Text"`,
    export encoding: string `json:"Encoding"`,
    export mask: uint32 `json:"Mask"`,
    export value: uint32 `json:"Value"`,
    export priority: integer `json:"Priority"`,
    export op_base: string `json:"OpBase"`,
    export op_bits: uint64 `json:"OpBits"`,
    export args: [string] `json:"Args"`,
}

export struct Arg {
    export name: string `json:"Name"`,
    export bits: uint64 `json:"Bits"`,
}

// add adds the entry from the CSV described by maskstr, valuestr, text, encoding, tags
// to the program p.
function add(mutable p: &Prog, maskstr: string, valuestr: string, text: string, encoding: string, tags: string) {
    if strings::contains(tags, "pseudo") {
        return
    }
    if strings::has_prefix(text, "V") and not strings::contains(tags, "vfp") {
        return
    }
    let (mask, mutable err) = strconv::parse_uint(maskstr, 0, 32)
    if err != nil {
        log::printf("invalid mask %q", maskstr)
        return
    }
    let (value, _tmp) = strconv::parse_uint(valuestr, 0, 32)
    err = _tmp
    if err != nil {
        log::printf("invalid value %q", valuestr)
        return
    }
    let mutable fuzzy = (0 as uint32)
    let mutable field_offset = ({string: integer})::new()
    let mutable field_width = ({string: integer})::new()
    let mutable off = 32
    for f in strings::split(encoding, "|") {
        let mutable n = 1
        {
            let mutable i = strings::index(f, ":")
            if i >= 0 {
                (n, _) = strconv::atoi(f[i + 1..])
            }
        }
        off -= n
        field_offset[f] = off
        field_width[f] = n
        if (f == "(0)") or (f == "(1)") {
            fuzzy |= 1 << (off as uint)
        }
    }
    if off != 0 {
        fmt::fprintf(os::stderr, "%s: counted %d bits in %s\n", text, 32 - off, encoding)
    }
    let mutable field_used = ({string: boolean})::new()
    let mutable op: string = ""
    let mutable argstr: string = ""
    {
        let mutable i_1 = strings::index(text, " ")
        if i_1 >= 0 {
            op = text[..<i_1]
            argstr = text[i_1..]
        } else {
            op = text
        }
    }
    op = strings::trim_space(op)
    argstr = strings::trim_space(argstr)
    let mutable i_2 = strings::index(op, "<")
    if i_2 < 0 {
        i_2 = op.length()
    }
    {
        let j = strings::index(op, "{")
        if (j >= 0) and (j < i_2) {
            i_2 = j
        }
    }
    let (_tmp_1, mutable suffix) = (op[..<i_2], op[i_2..])
    op = _tmp_1
    if (suffix != "") and (op_suffix[suffix] == "") {
        fmt::fprintf(os::stderr, "%s: invalid op suffix %q in %s\n", text, suffix, op + suffix)
    }
    for f_1 in strings::split(op_suffix[suffix], ",") {
        if (f_1 != "") and (field_width[f_1] == 0) {
            fmt::fprintf(os::stderr, "%s: opsuffix %s missing %s in encoding %s\n", text, suffix, f_1, encoding)
        }
        field_used[f_1] = true
    }
    let mutable ops = ([string]) { op }
    let mutable op_bits = (0 as uint64)
    let mutable op_fields = strings::split(op_suffix[suffix], ",")
    while strings::has_prefix(suffix, "{") {
        let mutable i_3 = strings::index(suffix, "}")
        let mutable f_2: string = ""
        let mutable option: string = ""
        (option, suffix) = (suffix[1..<i_3], suffix[i_3 + 1..])
        (f_2, op_fields) = (op_fields[0], op_fields[1..])
        if option == "W" {
            ops = cross(ops, "." + option, "")
        } else {
            ops = cross(ops, "", "." + option)
        }
        if field_width[f_2] != 1 {
            fmt::fprintf(os::stderr, "%s: have %d bits for {%s}\n", text, field_width[f_2], option)
        }
        op_bits = (op_bits << 16) | ((field_offset[f_2] as uint64) << 8) | 1
    }
    let mutable have_cond = false
    while strings::contains(suffix, "<") {
        let mutable f_3: string = ""
        let mutable literal: string = ""
        let mutable x: string = ""
        if op_fields.length() == 0 {
            fmt::fprintf(os::stderr, "%s: ran out of suffix fields for <%s>\n", text, x)
            break
        }
        (f_3, op_fields) = (op_fields[0], op_fields[1..])
        let mutable i_4 = strings::index(suffix, "<")
        let j_1 = strings::index(suffix, ">")
        (literal, x, suffix) = (suffix[..<i_4], suffix[i_4 + 1..<j_1], suffix[j_1 + 1..])
        ops = cross(ops, literal)
        if (x == "c") and (f_3 == "cond:4") {
            have_cond = true
            ops = cross(ops, "_COND_")
            continue
        }
        let mutable expand = choices[x]
        if (expand == nil) and strings::contains(x, ",") {
            expand = strings::split(x, ",")
        }
        if expand == nil {
            fmt::fprintf(os::stderr, "%s: unknown choices for <%s>\n", text, x)
            expand = ([string]) { x }
        } else if expand.length() != (1 << (field_width[f_3] as uint)) {
            fmt::fprintf(os::stderr, "%s: have %d choices for <%s> but %d bits\n", text, expand.length(), x, field_width[f_3])
        }
        op_bits = (op_bits << 16) | ((field_offset[f_3] as uint64) << 8) | (field_width[f_3] as uint64)
        ops = cross(ops, expand...)
    }
    if have_cond {
        op_bits = (op_bits << 16) | (28 << 8) | 4
        ops = cross_cond(ops)
    }
    ops = cross(ops, suffix)
    if p.op_ranges == nil {
        p.op_ranges = ({string: string})::new()
    }
    let mutable opstr = "," + strings::join(ops, ",") + ","
    for op_1 in ops {
        {
            let old = p.op_ranges[op_1]
            if (old != "") and (old != opstr) {
                if strings::contains(old, opstr) {
                    opstr = old
                } else if strings::contains(opstr, old) {
                } else {
                    fmt::fprintf(os::stderr, "%s: %s appears in both %s and %s\n", text, op_1, old, opstr)
                }
            }
        }
    }
    for op_2 in strings::split(opstr, ",") {
        if op_2 != "" {
            p.op_ranges[op_2] = opstr
        }
    }
    let mutable args: [string] = nil
    while argstr != "" {
        let mutable best = 0
        for a in arg_suffixes.keys() {
            if (argstr == a) or strings::has_prefix(argstr, a + ",") {
                if best < a.length() {
                    best = a.length()
                }
            }
        }
        if best == 0 {
            fmt::fprintf(os::stderr, "%s: unknown arg %s\n", text, argstr)
            break
        }
        let mutable arg: string = ""
        let mutable desc: string = ""
        (arg, argstr) = (argstr[..<best], strings::trim_space(strings::trim_left(argstr[best..], ",")))
        desc = arg
        for f_4 in strings::split(arg_suffixes[desc], ",") {
            if f_4 == "" {
                continue
            }
            if field_width[f_4] == 0 {
                fmt::fprintf(os::stderr, "%s: arg %s missing %s in encoding %s\n", text, arg, f_4, encoding)
            }
            field_used[f_4] = true
            desc += fmt::sprintf("|%s@%d", f_4, field_offset[f_4])
        }
        args = args.appending(desc)
    }
    for f_5 in field_width.keys() {
        when f_5 is {
            "0" | "1" | "(0)" | "(1)" => {
            }
            _ => {
                if not field_used[f_5] {
                    fmt::fprintf(os::stderr, "%s: encoding field %s not used in %s\n", text, f_5, encoding)
                }
            }
        }
    }
    let mutable pri = 4
    if strings::contains(tags, "SEE") {
        pri = 2
    }
    let mutable inst = Inst { text: text, encoding: encoding, mask: (mask as uint32), value: (value as uint32), priority: pri, op_base: ops[0], op_bits: op_bits, args: args }
    p.inst = p.inst.appending(inst)
    if fuzzy != 0 {
        inst.mask &= ~(fuzzy as uint32)
        inst.priority -= 1
        p.inst = p.inst.appending(inst)
    }
}

// opSuffix describes the encoding fields used to resolve a given opcode suffix.
let op_suffix = ({string: string}) { "<ADD,SUB>": "op", "<BIF,BIT,BSL>": "op:2", "<MLA,MLS><c>.F<32,64>": "op,cond:4,sz", "<MLS,MLA><c>.F<32,64>": "op,cond:4,sz", "<BT,TB><c>": "tb,cond:4", "<TBL,TBX>.8": "op", "<c>": "cond:4", "<c>.32": "cond:4", "<c>.F<32,64>": "cond:4,sz", "<x><y><c>": "N,M,cond:4", "<y><c>": "M,cond:4", "{B}<c>": "B,cond:4", "{E}<c>.F<32,64>": "E,cond:4,sz", "{R}<c>": "R,cond:4", "<c>.F<32,64>.<U,S>32": "cond:4,sz,op", "<R,><c>.<U,S>32.F<32,64>": "op,cond:4,signed,sz", "{S}<c>": "S,cond:4", "{W}": "R", "{X}<c>": "M,cond:4", "<B,T><c>.<F32.F16,F16.F32>": "T,cond:4,op", "<c>.<F64.F32,F32.F64>": "cond:4,sz", "<c>.FX<S,U><16,32>.F<32,64>": "cond:4,U,sx,sz", "<c>.F<32,64>.FX<S,U><16,32>": "cond:4,sz,U,sx" }

// choices[x] describes the choices for filling in "<"+x+">" in an opcode suffix.
// Opcodes that end up containing ZZ take up a numeric sequence value but are
// not exported in the package API.
let choices = ({string: [string]}) { "c": ([string]) { ".EQ", ".NE", ".CS", ".CC", ".MI", ".PL", ".VS", ".VC", ".HI", ".LS", ".GE", ".LT", ".GT", ".LE", "", ".ZZ" }, "x": ([string]) { "B", "T" }, "y": ([string]) { "B", "T" } }

// argOps maps from argument descriptions to internal decoder name.
let arg_ops = ({string: string}) { "<Rm>|Rm:4@0": "arg_R_0", "<Rn>|Rn:4@0": "arg_R_0", "<Rt>|Rt:4@0": "arg_R_0", "<Rm>|Rm:4@8": "arg_R_8", "<Ra>|Ra:4@12": "arg_R_12", "<Rd>|Rd:4@12": "arg_R_12", "<RdLo>|RdLo:4@12": "arg_R_12", "<Rt>|Rt:4@12": "arg_R_12", "<Rt_nzcv>|Rt:4@12": "arg_R_12_nzcv", "<Rd>|Rd:4@16": "arg_R_16", "<RdHi>|RdHi:4@16": "arg_R_16", "<Rn>|Rn:4@16": "arg_R_16", "<Rt1>|Rt:4@0": "arg_R1_0", "<Rt1>|Rt:4@12": "arg_R1_12", "<Rt2>|Rt:4@0": "arg_R2_0", "<Rt2>|Rt:4@12": "arg_R2_12", "<Rm>,<type> <Rs>|Rm:4@0|Rs:4@8|type:2@5": "arg_R_shift_R", "<Rm>{,<shift>}|Rm:4@0|imm5:5@7|type:2@5": "arg_R_shift_imm", "<Rn>{,<shift>}|Rn:4@0|imm5:5@7|sh@6": "arg_R_shift_imm", "<Rm>{,LSL #<imm5>}|Rm:4@0|imm5:5@7": "arg_R_shift_imm", "<Rm>{,<rotation>}|Rm:4@0|rotate:2@10": "arg_R_rotate", "<Rn>{!}|Rn:4@16|W@21": "arg_R_16_WB", "[<Rn>]|Rn:4@16": "arg_mem_R", "[<Rn>,+/-<Rm>{, <shift>}]{!}|Rn:4@16|U@23|Rm:4@0|type:2@5|imm5:5@7|P@24|W@21": "arg_mem_R_pm_R_shift_imm_W", "[<Rn>{,#+/-<imm8>}]{!}|Rn:4@16|P@24|U@23|W@21|imm4H:4@8|imm4L:4@0": "arg_mem_R_pm_imm8_W", "[<Rn>] {,#+/-<imm8>}|Rn:4@16|U@23|imm4H:4@8|imm4L:4@0": "arg_mem_R_pm_imm8_postindex", "[<Rn>{,#+/-<imm12>}]{!}|Rn:4@16|P@24|U@23|W@21|imm12:12@0": "arg_mem_R_pm_imm12_W", "[<Rn>],#+/-<imm12>|Rn:4@16|imm12:12@0|U@23": "arg_mem_R_pm_imm12_postindex", "[<Rn>,#+/-<imm12>]|Rn:4@16|U@23|imm12:12@0": "arg_mem_R_pm_imm12_offset", "[<Rn>] {,#+/-<imm12>}|Rn:4@16|U@23|imm12:12@0": "arg_mem_R_pm_imm12_postindex", "[<Rn>], +/-<Rm>|Rn:4@16|U@23|Rm:4@0": "arg_mem_R_pm_R_postindex", "[<Rn>,+/-<Rm>]{!}|Rn:4@16|U@23|Rm:4@0|P@24|W@21": "arg_mem_R_pm_R_W", "[<Rn>],+/-<Rm>{, <shift>}|Rn:4@16|Rm:4@0|imm5:5@7|type:2@5|U@23": "arg_mem_R_pm_R_shift_imm_postindex", "[<Rn>,+/-<Rm>{, <shift>}]|Rn:4@16|U@23|Rm:4@0|type:2@5|imm5:5@7": "arg_mem_R_pm_R_shift_imm_offset", "[<Rn>{,#+/-<imm8>}]|Rn:4@16|U@23|imm8:8@0": "arg_mem_R_pm_imm8at0_offset", "<label+12>|imm12:12@0": "arg_label_p_12", "<label-12>|imm12:12@0": "arg_label_m_12", "<label+/-12>|imm12:12@0|U@23": "arg_label_pm_12", "<label+/-4+4>|imm4H:4@8|imm4L:4@0|U@23": "arg_label_pm_4_4", "#<const>|imm12:12@0": "arg_const", "#<imm5>|imm5:5@7": "arg_imm5", "#<imm5_nz>|imm5:5@7": "arg_imm5_nz", "#<imm5_32>|imm5:5@7": "arg_imm5_32", "<label24>|imm24:24@0": "arg_label24", "#<lsb>|lsb:5@7": "arg_imm5", "#<width>|lsb:5@7|msb:5@16": "arg_lsb_width", "#<imm12+4>|imm12:12@8|imm4:4@0": "arg_imm_12at8_4at0", "#<imm12+4>|imm12:12@0|imm4:4@16": "arg_imm_4at16_12at0", "<label24H>|imm24:24@0|H@24": "arg_label24H", "#<option>|option:4@0": "arg_option", "#<widthm1>|widthm1:5@16": "arg_widthm1", "#<sat_imm4>|sat_imm:4@16": "arg_satimm4", "#<sat_imm5>|sat_imm:5@16": "arg_satimm5", "#<sat_imm4m1>|sat_imm:4@16": "arg_satimm4m1", "#<sat_imm5m1>|sat_imm:5@16": "arg_satimm5m1", "#<imm24>|imm24:24@0": "arg_imm24", "<registers>|register_list:16@0": "arg_registers", "<registers2>|register_list:16@0": "arg_registers2", "<registers1>|Rt:4@12": "arg_registers1", "<endian_specifier>|E@9": "arg_endian", "SP": "arg_SP", "APSR": "arg_APSR", "FPSCR": "arg_FPSCR", "<Sd>|Vd:4@12|D@22": "arg_Sd", "<Sd,Dd>|Vd:4@12|D@22|sz@8": "arg_Sd_Dd", "<Dd,Sd>|Vd:4@12|D@22|sz@8": "arg_Dd_Sd", "<Sn>|Vn:4@16|N@7": "arg_Sn", "<Sn,Dn>|Vn:4@16|N@7|sz@8": "arg_Sn_Dn", "<Sm>|Vm:4@0|M@5": "arg_Sm", "<Sm,Dm>|Vm:4@0|M@5|sz@8": "arg_Sm_Dm", "#0.0": "arg_fp_0", "#<imm_vfp>|imm4H:4@16|imm4L:4@0|sz@8": "arg_imm_vfp", "#<fbits>|sx@7|imm4:4@0|i@5": "arg_fbits", "<Dn[x]>|N@7|Vn:4@16|opc1@21": "arg_Dn_half", "<Dd[x]>|D@7|Vd:4@16|opc1@21": "arg_Dn_half" }

// argSuffixes describes the encoding fields needed for a particular suffix.
// The set of keys in argSuffixes also drives the identification of suffix pieces.
// For example, <Rm> and <Rm>{, <type> <Rs>} are both keys in the map
// and matching is done 'longest first', so "<Rm>, <Rm>{, <type> <Rs>}" is
// parsed as just two arguments despite the extra ", ".
// The field order in the map values must match the order expected in
// the argument descriptions in argOps.
let arg_suffixes = ({string: string}) { "#0": "", "#0.0": "", "#<const>": "imm12:12", "#<fbits>": "sx,imm4:4,i", "#<imm12+4>": "imm12:12,imm4:4", "#<imm24>": "imm24:24", "#<imm3>": "imm3:3", "#<imm4>": "imm4:4", "#<imm5>": "imm5:5", "#<imm5_nz>": "imm5:5", "#<imm5_32>": "imm5:5", "#<imm6>": "imm6:6", "#<immsize>": "size:2", "#<imm_vfp>": "imm4H:4,imm4L:4,sz", "#<sat_imm4>": "sat_imm:4", "#<sat_imm5>": "sat_imm:5", "#<sat_imm4m1>": "sat_imm:4", "#<sat_imm5m1>": "sat_imm:5", "#<lsb>": "lsb:5", "#<option>": "option:4", "#<width>": "lsb:5,msb:5", "#<widthm1>": "widthm1:5", "+/-<Rm>": "Rm:4,U", "<Dd>": "D,Vd:4", "<Dd[x]>": "D,Vd:4,opc1", "<Dm>": "M,Vm:4", "<Dm[x]>": "M,Vm:4,size:2", "<Dn>": "N,Vn:4", "<Dn[x]>": "N,Vn:4,opc1", "<Dm[size_x]>": "imm4:4", "<Qd>": "D,Vd:4", "<Qm>": "M,Vm:4", "<Qn>": "N,Vn:4", "<Ra>": "Ra:4", "<Rd>": "Rd:4", "<RdHi>": "RdHi:4", "<RdLo>": "RdLo:4", "<Rm>": "Rm:4", "<Rm>{,<rotation>}": "Rm:4,rotate:2", "<Rm>{,<shift>}": "Rm:4,imm5:5,type:2", "<Rm>{,LSL #<imm5>}": "Rm:4,imm5:5", "<Rn>": "Rn:4", "<Rn>{!}": "Rn:4,W", "<Rn>{,<shift>}": "Rn:4,imm5:5,sh", "<Rs>": "Rs:4", "<Rt1>": "Rt:4", "<Rt2>": "Rt:4", "<Rt>": "Rt:4", "<Rt_nzcv>": "Rt:4", "<Sd>": "Vd:4,D", "<Sm1>": "Vm:4,M", "<Sm>": "Vm:4,M", "<Sn>": "Vn:4,N", "<Sd,Dd>": "Vd:4,D,sz", "<Dd,Sd>": "Vd:4,D,sz", "<Sn,Dn>": "Vn:4,N,sz", "<Sm,Dm>": "Vm:4,M,sz", "<endian_specifier>": "E", "<label+/-12>": "imm12:12,U", "<label+12>": "imm12:12", "<label-12>": "imm12:12", "<label24>": "imm24:24", "<label24H>": "imm24:24,H", "<label+/-4+4>": "imm4H:4,imm4L:4,U", "<list4>": "D,Vd:4,type:4", "<list3>": "D,Vd:4,index_align:4", "<list3t>": "D,Vd:4,T", "<list1>": "D,Vd:4", "<list_len>": "N,Vn:4,len:2", "<vlist32>": "D,Vd:4,imm8:8", "<vlist64>": "D,Vd:4,imm8:8", "<registers>": "register_list:16", "<registers2>": "register_list:16", "<registers1>": "Rt:4", "APSR": "", "<Rm>,<type> <Rs>": "Rm:4,Rs:4,type:2", "FPSCR": "", "SP": "", "[<Rn>,#+/-<imm12>]": "Rn:4,U,imm12:12", "[<Rn>,+/-<Rm>]{!}": "Rn:4,U,Rm:4,P,W", "[<Rn>,+/-<Rm>{, <shift>}]": "Rn:4,U,Rm:4,type:2,imm5:5", "[<Rn>,+/-<Rm>{, <shift>}]{!}": "Rn:4,U,Rm:4,type:2,imm5:5,P,W", "[<Rn>] {,#+/-<imm12>}": "Rn:4,U,imm12:12", "[<Rn>] {,#+/-<imm8>}": "Rn:4,U,imm4H:4,imm4L:4", "[<Rn>]": "Rn:4", "[<Rn>],#+/-<imm12>": "Rn:4,imm12:12,U", "[<Rn>],+/-<Rm>{, <shift>}": "Rn:4,Rm:4,imm5:5,type:2,U", "[<Rn>]{!}": "Rn:4,Rm:4", "[<Rn>{@<align>}]{!}": "XXX", "[<Rn>{,#+/-<imm12>}]{!}": "Rn:4,P,U,W,imm12:12", "[<Rn>{,#+/-<imm8>}]{!}": "Rn:4,P,U,W,imm4H:4,imm4L:4", "[<Rn>{,#+/-<imm8>}]": "Rn:4,U,imm8:8", "[<Rn>], +/-<Rm>": "Rn:4,U,Rm:4", "#<imm_simd1>": "i,imm3:3,imm4:4,cmode:4", "#<imm_simd>": "op,i,imm3:3,imm4:4,cmode:4", "#<imm_vs>": "L,imm6:6", "#<imm_vsn>": "imm6:6" }

// cross returns the string concatenation cross product of xs and ys.
function cross(xs: [string], ys: [string]...) -> [string] {
    let mutable xys: [string] = nil
    for x in xs {
        for y in ys {
            xys = xys.appending(x + y)
        }
    }
    return xys
}

// crossCond returns the cross product of xs with all the possible
// conditional execution suffixes. It is assumed that each string x in xs
// contains a substring _COND_ marking where the conditional suffix
// should be placed.
function cross_cond(xs: [string]) -> [string] {
    let ys = choices["c"]
    let mutable xys: [string] = nil
    for x in xs {
        let i = strings::index(x, "_COND_")
        let (pre, post) = (x[..<i], x[i + 6..])
        for y in ys {
            xys = xys.appending(pre + y + post)
        }
    }
    return xys
}

// printText implements the -fmt=text mode, which is not implemented (yet?).
function print_text(p: &Prog) {
    log::fatal("-fmt=text not implemented")
}

// printDecoder implements the -fmt=decoder mode.
// It emits the tables.go for package armasm's decoder.
function print_decoder(p: &Prog) {
    fmt::printf("package armasm\n\n")
    let mutable have_range = ({string: string})::new()
    for r in p.op_ranges.values() {
        have_range[r] = r
    }
    let mutable ranges: [string] = nil
    for r_1 in have_range.values() {
        ranges = ranges.appending(r_1)
    }
    sort::strings(ranges)
    fmt::printf("const (\n")
    let mutable iota = 0
    fmt::printf("\t_ Op = iota\n")
    iota += 1
    for r_2 in ranges {
        for op in strings::split(r_2, ",") {
            if op == "" {
                continue
            }
            if strings::contains(op, ".EQ") {
                while (iota & 15) != 0 {
                    fmt::printf("\t_\n")
                    iota += 1
                }
            }
            fmt::printf("\t%s\n", strings::replace(op, ".", "_", -1))
            iota += 1
        }
    }
    fmt::printf(")\n")
    fmt::printf("\nvar opstr = [...]string{\n")
    for r_3 in ranges {
        for op_1 in strings::split(r_3, ",") {
            if op_1 == "" {
                continue
            }
            fmt::printf("\t%s: %q,\n", strings::replace(op_1, ".", "_", -1), op_1)
        }
    }
    fmt::printf("}\n")
    let mutable unknown = ({string: boolean})::new()
    fmt::printf("\nvar instFormats = [...]instFormat{\n")
    for inst in p.inst {
        fmt::printf("\t{%#08x, %#08x, %d, %s, %#x, instArgs{", inst.mask, inst.value, inst.priority, strings::replace(inst.op_base, ".", "_", -1), inst.op_bits)
        for (i, a) in inst.args {
            if i > 0 {
                fmt::printf(", ")
            }
            let str = arg_ops[a]
            if (str == "") and not unknown[a] {
                fmt::fprintf(os::stderr, "%s: unknown arg %s\n", inst.text, a)
                unknown[a] = true
            }
            fmt::printf("%s", str)
        }
        fmt::printf("}}, // %s %s\n", inst.text, inst.encoding)
    }
    fmt::printf("}\n")
}
