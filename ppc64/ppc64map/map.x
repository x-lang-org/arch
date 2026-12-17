// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// ppc64map constructs the ppc64 opcode map from the instruction set CSV file.
//
// Usage:
//
//	ppc64map [-fmt=format] ppc64.csv
//
// The known output formats are:
//
//	text (default) - print decoding tree in text form
//	decoder - print decoding tables for the ppc64asm package
//	encoder - generate a self-contained file which can be used to encode
//		  go obj.Progs into machine code
//	asm - generate a gnu asm file which can be compiled by gcc containing
//	      all opcodes discovered in ppc64.csv using macro friendly arguments.

module main

import bytes
import encoding.csv
import flag
import fmt
import x.format as gofmt
import log
import math.bits
import os
import regexp
import sort
import strconv
import strings
import text.template
import "golang.org/x/arch/ppc64/ppc64asm" as asm

let format = flag::string_val("fmt", "text", "output format: text, decoder, asm")

let debug = flag::bool_val("debug", false, "enable debugging output")

let mutable input_file: string

type Isaversion = uint32

// Sort as supersets of each other. Generally speaking, each newer ISA
// supports a superset of the previous instructions with a few exceptions
// throughout.
export const ISA_P1: Isaversion = 0
export const ISA_P2: Isaversion = 1
export const ISA_PPC: Isaversion = 2
export const ISA_V200: Isaversion = 3
export const ISA_V201: Isaversion = 4
export const ISA_V202: Isaversion = 5
export const ISA_V203: Isaversion = 6
export const ISA_V205: Isaversion = 7
export const ISA_V206: Isaversion = 8
export const ISA_V207: Isaversion = 9
export const ISA_V30: Isaversion = 10
export const ISA_V30_B: Isaversion = 11
export const ISA_V30_C: Isaversion = 12
export const ISA_V31: Isaversion = 13
export const ISA_V31_B: Isaversion = 14

let isa_to_isa = ({string: Isaversion}) { "P1": ISA_P1, "P2": ISA_P2, "PPC": ISA_PPC, "v2.00": ISA_V200, "v2.01": ISA_V201, "v2.02": ISA_V202, "v2.03": ISA_V203, "v2.05": ISA_V205, "v2.06": ISA_V206, "v2.07": ISA_V207, "v3.0": ISA_V30, "v3.0B": ISA_V30_B, "v3.0C": ISA_V30_C, "v3.1": ISA_V31, "v3.1B": ISA_V31_B }

function usage() {
    fmt::fprintf(os::stderr, "usage: ppc64map [-fmt=format] ppc64.csv\n")
    os::exit(2)
}

function main() {
    log::set_flags(0)
    log::set_prefix("ppc64map: ")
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
        "asm" => {
            print_1 = print_asm
        }
        "encoder" => {
            print_1 = print_encoder
        }
    }
    let (p, err) = read_csv(flag::arg(0))
    if err != nil {
        log::fatal(err)
    }
    log::printf("Parsed %d instruction forms.", p.insts.length())
    print_1(p)
}

// readCSV reads the CSV file and returns the corresponding Prog.
// It may print details about problems to standard error using the log package.
function read_csv(file: string) -> (&Prog, Error) {
    let (f, mutable err) = os::open(file)
    if err != nil {
        return (nil, err)
    }
    let mutable csv_reader = csv::new_reader(f)
    csv_reader.comment = '#'
    let (table, _tmp) = csv_reader.read_all()
    err = _tmp
    if err != nil {
        return (nil, fmt::errorf("parsing %s: %v", file, err))
    }
    if table.length() == 0 {
        return (nil, fmt::errorf("empty csv input"))
    }
    if table[0].length() < 4 {
        return (nil, fmt::errorf("csv too narrow: need at least four columns"))
    }
    let p = &Prog {}
    for row in table {
        add(p, row[0], row[1], row[2], row[3])
    }
    return (p, nil)
}

export struct Prog {
    export insts: [Inst] `json:"Insts"`,
    export op_ranges: {string: string} `json:"OpRanges"`,
    next_order: integer,
}

export struct Field {
    export name: string `json:"Name"`,
    export bit_fields: asm::BitFields `json:"BitFields"`,
    export bit_field_names: [string] `json:"BitFieldNames"`,
    export type: asm::ArgType `json:"Type"`,
    export shift: uint8 `json:"Shift"`,
}

export function (f: Field).string() -> string {
    return fmt::sprintf("%v(%s%v)", f.type, f.name, f.bit_fields)
}

export struct Inst {
    export text: string `json:"Text"`,
    export encoding: string `json:"Encoding"`,
    export op: string `json:"Op"`,
    export mask: uint32 `json:"Mask"`,
    export value: uint32 `json:"Value"`,
    export dont_care: uint32 `json:"DontCare"`,
    export s_mask: uint32 `json:"SMask"`,
    export s_value: uint32 `json:"SValue"`,
    export s_dont_care: uint32 `json:"SDontCare"`,
    export fields: [Field] `json:"Fields"`,
    export words: integer `json:"Words"`,
    export isa: Isaversion `json:"Isa"`,
    mem_op: boolean,
    mem_op_x: boolean,
    mem_op_st: boolean,
    order: integer,
}

export function (i: Inst).string() -> string {
    return fmt::sprintf("%s (%s) %08x/%08x[%08x] %v (%s)", i.op, i.encoding, i.value, i.mask, i.dont_care, i.fields, i.text)
}

export struct Arg {
    export name: string `json:"Name"`,
    export bits: int8 `json:"Bits"`,
    export offs: int8 `json:"Offs"`,
    export word: int8 `json:"Word"`,
}

export function (a: Arg).string() -> string {
    return fmt::sprintf("%s[%d:%d]", a.name, a.offs, (a.offs + a.bits) - 1)
}

export function (a: Arg).maximum() -> integer {
    return (1 << (a.bits as uint8)) - 1
}

export function (a: Arg).bit_mask() -> uint32 {
    return (a.maximum() as uint32) << a.shift()
}

export function (a: Arg).shift() -> uint8 {
    return ((32 - a.offs - a.bits) as uint8)
}

export type Args = [Arg]

export function (as_: Args).string() -> string {
    let mutable ss = ([string])::with_length(as_.length())
    for i in 0..<as_.length() {
        ss[i] = as_[i].string()
    }
    return strings::join(ss, "|")
}

export function (as_: Args).find(name: string) -> integer {
    for i in 0..<as_.length() {
        if as_[i].name == name {
            return i
        }
    }
    return -1
}

export function (as_: &Args).append(a: Arg) {
    *as_ = (*as_).appending(a)
}

export function (as_: &Args).delete(i: integer) {
    *as_ = (*as_)[..<i].extend((*as_)[i + 1..])
}

export function (as_: Args).clone() -> Args {
    return Args::with_length(0).extend(as_)
}

function (a: Arg).is_dont_care() -> boolean {
    return (a.name[0] == '/') and (a.name == strings::repeat("/", a.name.length()))
}

type InstArray = [Inst]

export function (i: InstArray).len() -> integer {
    return i.length()
}

export function (mutable i: InstArray).swap(j: integer, k: integer) {
    (i[j], i[k]) = (i[k], i[j])
}

// Sort by decreasing number of mask bits to ensure extended mnemonics
// are always found first when scanning the table.
export function (i: InstArray).less(j: integer, k: integer) -> boolean {
    return bits::ones_count32(i[j].mask) > bits::ones_count32(i[k].mask)
}

// Split the string encoding into an Args. The encoding string loosely matches the regex
// (arg@bitpos|)+
function parse_fields(encoding: string, text: string, word: int8) -> Args {
    let mutable err: Error = nil
    let mutable args: Args = nil
    let fields = strings::split(encoding, "|")
    for (i, f) in fields {
        let (mutable name, mutable off) = ("", -1)
        if f == "" {
            off = 32
            if (i == 0) or (i != (fields.length() - 1)) {
                fmt::fprintf(os::stderr, "%s: wrong %d-th encoding field: %q\n", text, i, f)
                panic("Invalid encoding entry.")
            }
        } else {
            let j = strings::index(f, "@")
            if j < 0 {
                fmt::fprintf(os::stderr, "%s: wrong %d-th encoding field: %q\n", text, i, f)
                panic("Invalid encoding entry.")
            }
            let k = strings::index(f[j + 1..], " ")
            if k >= 0 {
                if strings::has_suffix(f[j + 1..], " 31") {
                    f = f[..<f.length() - 3]
                }
            }
            (off, err) = strconv::atoi(f[j + 1..])
            if err != nil {
                fmt::fprintf(os::stderr, "err for: %s has: %s for %s\n", f[..<j], err, f[j + 1..])
            }
            name = f[..<j]
        }
        if args.length() > 0 {
            args[args.length() - 1].bits += (off as int8)
        }
        if name != "" {
            let arg = Arg { name: name, offs: (off as int8), bits: ((-off) as int8), word: word }
            args.append(arg)
        }
    }
    return args
}

// Compute the Mask (usually Opcode + secondary Opcode bitfields),
// the Value (the expected value under the mask), and
// reserved bits (i.e the // fields which should be set to 0)
function compute_mask_value_reserved(mutable args: Args, text: string) -> (uint32, uint32, uint32) {
    let mutable mask: uint32 = 0
    _ = mask
    let mutable value: uint32 = 0
    _ = value
    let mutable reserved: uint32 = 0
    _ = reserved
    {
        let mutable i = 0
        while i < args.length() {
            let arg = args[i]
            let (v, err) = strconv::atoi(arg.name)
            when {
                (err == nil) => {
                    if (v < 0) or (v > arg.maximum()) {
                        fmt::fprintf(os::stderr, "%s: field %s value (%d) is out of range (%d-bit)\n", text, arg, v, arg.bits)
                    }
                    mask |= arg.bit_mask()
                    value |= (v as uint32) << arg.shift()
                    args.delete(i)
                    i -= 1
                }
                (arg.name[0] == '/') => {
                    if arg.name != strings::repeat("/", arg.name.length()) {
                        log::fatalf("%s: arg %v named like a don't care bit, but it's not", text, arg)
                    }
                    reserved |= arg.bit_mask()
                    args.delete(i)
                    i -= 1
                }
                _ => {
                    i += 1
                    continue
                }
            }
            i += 1
        }
    }
    {
        let mutable i_1 = 1
        while i_1 < args.length() {
            if args[..<i_1].find(args[i_1].name) >= 0 {
                args[i_1].name += "2"
            }
            if args[..<i_1].find(args[i_1].name) >= 0 {
                log::fatalf("%s: more than one duplicated fields: %s", text, args)
            }
            i_1 += 1
        }
    }
    if (mask & reserved) != 0 {
        log::fatalf("%s: mask (%08x) and don't care (%08x) collide", text, mask, reserved)
    }
    if (value & ~(mask as uint32)) != 0 {
        log::fatalf("%s: value (%08x) out of range of mask (%08x)", text, value, mask)
    }
    let mutable arg_mask: uint32 = 0
    for arg_1 in args {
        if (arg_1.bits <= 0) or (arg_1.bits > 32) or (arg_1.offs > 31) or (arg_1.offs <= 0) {
            log::fatalf("%s: arg %v has wrong bit field spec", text, arg_1)
        }
        if (mask & arg_1.bit_mask()) != 0 {
            log::fatalf("%s: mask (%08x) intersect with arg %v", text, mask, arg_1)
        }
        if (arg_mask & arg_1.bit_mask()) != 0 {
            log::fatalf("%s: arg %v overlap with other args %v", text, arg_1, args)
        }
        arg_mask |= arg_1.bit_mask()
    }
    if ((1 << 32) - 1) != (mask | reserved | arg_mask) {
        log::fatalf("%s: args %v fail to cover all 32 bits", text, args)
    }
    return (mask, value, reserved)
}

// Parse a row from the CSV describing the instructions, and place the
// detected instructions into p. One entry may generate multiple intruction
// entries as each extended mnemonic listed in text is treated like a unique
// instruction.
function add(mutable p: &Prog, text: string, mnemonics: string, mutable encoding: string, isa: string) {
    let mutable args: Args = nil
    let mutable pargs: Args = nil
    let mutable pmask: uint32 = 0
    let mutable pvalue: uint32 = 0
    let mutable presv: uint32 = 0
    let resv: uint32 = 0
    let mutable iword = (0 as int8)
    let mutable ispfx = false
    let (isa_level, fnd) = isa_to_isa[isa]
    if not fnd {
        log::fatalf("%s: ISA level '%s' is unknown\n", text, isa)
        return
    }
    if encoding[0] == ',' {
        let pfields = strings::split(encoding, ",")[1..]
        if pfields.length() != 2 {
            log::fatalf("%s: Prefixed instruction must be 2 words long.\n", text)
            return
        }
        pargs = parse_fields(pfields[0], text, iword)
        (pmask, pvalue, presv) = compute_mask_value_reserved(pargs, text)
        iword += 1
        encoding = pfields[1]
        ispfx = true
    }
    args = parse_fields(encoding, text, iword)
    let (mutable mask, mutable value, dont_care) = compute_mask_value_reserved(args, text)
    if ispfx {
        args = args.extend(pargs)
    }
    let insts = strings::split(category_re.replace_all_string(mnemonics, ""), "|")
    let mutable found_inst = ([Inst])::with_length(0)
    for inst in insts {
        let (mutable value_1, mutable mask_1) = (value, mask)
        let (mutable pvalue_1, mutable pmask_1) = (pvalue, pmask)
        let mutable args_1 = args.clone()
        if inst == "" {
            continue
        }
        let parts = inst_re.find_string_submatch(inst)
        if parts == nil {
            log::fatalf("%v couldn't match %s", inst_re, inst)
        }
        let conds = cond_re.find_all_string_submatch(parts[2], -1)
        let mutable is_pc_rel = true
        for cond in conds {
            let i = args_1.find(cond[1])
            let (v, _) = strconv::parse_int(cond[2], 16, 32)
            if i < 0 {
                log::fatalf("%s: %s don't contain arg %s used in %s", text, args_1, cond[1], inst)
            }
            if (cond[1] == "AA") and (v == 1) {
                is_pc_rel = false
            }
            mask_1 |= args_1[i].bit_mask()
            value_1 |= (v as uint32) << args_1[i].shift()
            args_1.delete(i)
        }
        let mutable inst_1 = Inst { text: text, encoding: parts[1], value: value_1, mask: mask_1, dont_care: dont_care }
        if ispfx {
            inst_1 = Inst { text: text, encoding: parts[1], value: pvalue_1, mask: pmask_1, dont_care: presv, s_value: value_1, s_mask: mask_1, s_dont_care: resv }
        }
        for (i_1, opr) in operand_re.find_all_string(parts[1], -1) {
            if i_1 == 0 {
                inst_1.op = opr
                continue
            }
            let mutable field = Field { name: opr }
            let mutable typ = asm::TYPE_UNKNOWN
            let mutable shift: uint8 = 0
            let mutable opr2 = ""
            let mutable opr3 = ""
            when opr is {
                "target_addr" => {
                    shift = 2
                    if is_pc_rel {
                        typ = asm::TYPE_PC_REL
                    } else {
                        typ = asm::TYPE_LABEL
                    }
                    if args_1.find("LI") >= 0 {
                        opr = "LI"
                    } else {
                        opr = "BD"
                    }
                }
                "offset" => {
                    when inst_1.op is {
                        "hashchk" | "hashchkp" | "hashst" | "hashstp" => {
                            typ = asm::TYPE_NEG_OFFSET
                            opr = "DX"
                            opr2 = "D"
                            shift = 3
                        }
                    }
                }
                "XMSK" | "YMSK" | "PMSK" | "IX" | "BHRBE" => {
                    typ = asm::TYPE_IMM_UNSIGNED
                }
                "IMM32" => {
                    typ = asm::TYPE_IMM_UNSIGNED
                    opr = "imm0"
                    opr2 = "imm1"
                }
                "R" | "UIM" | "IMM" => {
                    if ispfx {
                        typ = asm::TYPE_IMM_UNSIGNED
                        break
                    }
                    {
                        typ = asm::TYPE_IMM_UNSIGNED
                        {
                            let i_2 = args_1.find(opr)
                            if i_2 < 0 {
                                log::printf("coerce to D: %s: couldn't find extended field %s in %s", text, opr, args_1)
                                opr = "D"
                            }
                        }
                    }
                }
                "UI" | "BO" | "BH" | "TH" | "LEV" | "NB" | "L" | "TO" | "FXM" | "FC" | "U" | "W" | "FLM" | "IMM8" | "RIC" | "PRS" | "SHB" | "SHW" | "ST" | "SIX" | "PS" | "DCM" | "DGM" | "RMC" | "SP" | "S" | "DM" | "CT" | "EH" | "E" | "MO" | "WC" | "A" | "IH" | "OC" | "DUI" | "DUIS" | "CY" | "SC" | "PL" | "MP" | "N" | "DRM" | "RM" => {
                    typ = asm::TYPE_IMM_UNSIGNED
                    {
                        let i_3 = args_1.find(opr)
                        if i_3 < 0 {
                            log::printf("coerce to D: %s: couldn't find extended field %s in %s", text, opr, args_1)
                            opr = "D"
                        }
                    }
                }
                "bm" => {
                    opr = "b0"
                    opr2 = "b1"
                    opr3 = "b2"
                    typ = asm::TYPE_IMM_UNSIGNED
                }
                "SH" => {
                    typ = asm::TYPE_IMM_UNSIGNED
                    if args_1.find("sh2") >= 0 {
                        opr = "sh2"
                        opr2 = "sh"
                    }
                }
                "MB" | "ME" => {
                    typ = asm::TYPE_IMM_UNSIGNED
                    {
                        let n = strings::to_lower(opr)
                        if args_1.find(n) >= 0 {
                            opr = n
                        }
                    }
                }
                "SI" | "SIM" | "TE" => {
                    if ispfx {
                        typ = asm::TYPE_IMM_SIGNED
                        opr = "si0"
                        opr2 = "si1"
                        break
                    }
                    typ = asm::TYPE_IMM_SIGNED
                    {
                        let i_4 = args_1.find(opr)
                        if i_4 < 0 {
                            opr = "D"
                        }
                    }
                }
                "DCMX" => {
                    typ = asm::TYPE_IMM_UNSIGNED
                    {
                        let i_5 = args_1.find(opr)
                        if i_5 >= 0 {
                            break
                        }
                    }
                    typ = asm::TYPE_IMM_UNSIGNED
                    opr = "dc"
                    opr2 = "dm"
                    opr3 = "dx"
                }
                "DS" => {
                    typ = asm::TYPE_OFFSET
                    shift = 2
                }
                "DQ" => {
                    typ = asm::TYPE_OFFSET
                    shift = 4
                }
                "D" => {
                    if ispfx {
                        typ = asm::TYPE_OFFSET
                        opr = "d0"
                        opr2 = "d1"
                        break
                    }
                    {
                        let i_6 = args_1.find(opr)
                        if i_6 >= 0 {
                            typ = asm::TYPE_OFFSET
                            break
                        }
                    }
                    {
                        let i_7 = args_1.find("UI")
                        if i_7 >= 0 {
                            typ = asm::TYPE_IMM_UNSIGNED
                            opr = "UI"
                            break
                        }
                    }
                    {
                        let i_8 = args_1.find("SI")
                        if i_8 >= 0 {
                            typ = asm::TYPE_IMM_SIGNED
                            opr = "SI"
                            break
                        }
                    }
                    {
                        let i_9 = args_1.find("d0")
                        if i_9 >= 0 {
                            typ = asm::TYPE_IMM_SIGNED
                            opr = "d0"
                            opr2 = "d1"
                            opr3 = "d2"
                        }
                    }
                }
                "RA" | "RB" | "RC" | "RS" | "RSp" | "RT" | "RTp" => {
                    typ = asm::TYPE_REG
                }
                "BT" | "BA" | "BB" | "BC" | "BI" => {
                    if strings::has_prefix(inst_1.op, "mtfs") {
                        typ = asm::TYPE_IMM_UNSIGNED
                    } else {
                        typ = asm::TYPE_COND_REG_BIT
                    }
                }
                "BF" | "BFA" => {
                    if strings::has_prefix(inst_1.op, "mtfs") {
                        typ = asm::TYPE_IMM_UNSIGNED
                    } else {
                        typ = asm::TYPE_COND_REG_FIELD
                    }
                }
                "FRA" | "FRB" | "FRBp" | "FRC" | "FRS" | "FRSp" | "FRT" | "FRTp" | "FRAp" => {
                    typ = asm::TYPE_FP_REG
                }
                "XA" | "XB" | "XC" | "XS" | "XT" => {
                    typ = asm::TYPE_VEC_S_REG
                    opr2 = opr[1..]
                    opr = opr[1..] + "X"
                }
                "XTp" | "XSp" => {
                    typ = asm::TYPE_VEC_SP_REG
                    opr2 = opr[1..<2] + "p"
                    opr = opr[1..<2] + "X"
                }
                "XAp" => {
                    typ = asm::TYPE_VEC_S_REG
                    opr2 = opr[1..<2] + "p"
                    opr = opr[1..<2] + "X"
                }
                "AT" | "AS" => {
                    typ = asm::TYPE_MMA_REG
                }
                "VRA" | "VRB" | "VRC" | "VRS" | "VRT" => {
                    typ = asm::TYPE_VEC_REG
                }
                "SPR" | "TBR" => {
                    typ = asm::TYPE_SP_REG
                    {
                        let n_1 = strings::to_lower(opr)
                        if (n_1 != opr) and (args_1.find(n_1) >= 0) {
                            opr = n_1
                        }
                    }
                }
            }
            if typ == asm::TYPE_UNKNOWN {
                log::fatalf("%s %s unknown type for opr %s", text, inst_1, opr)
            }
            field.type = typ
            field.shift = shift
            let mutable f1: asm::BitField = asm::BitField {}
            let mutable f2: asm::BitField = asm::BitField {}
            let mutable f3: asm::BitField = asm::BitField {}
            when {
                (opr3 != "") => {
                    let b0 = args_1.find(opr)
                    let b1 = args_1.find(opr2)
                    let b2 = args_1.find(opr3)
                    (f1.offs, f1.bits, f1.word) = ((args_1[b0].offs as uint8), (args_1[b0].bits as uint8), (args_1[b0].word as uint8))
                    (f2.offs, f2.bits, f2.word) = ((args_1[b1].offs as uint8), (args_1[b1].bits as uint8), (args_1[b1].word as uint8))
                    (f3.offs, f3.bits, f3.word) = ((args_1[b2].offs as uint8), (args_1[b2].bits as uint8), (args_1[b2].word as uint8))
                }
                (opr2 != "") => {
                    let ext = args_1.find(opr)
                    if ext < 0 {
                        log::fatalf("%s: couldn't find extended field %s in %s", text, opr, args_1)
                    }
                    (f1.offs, f1.bits, f1.word) = ((args_1[ext].offs as uint8), (args_1[ext].bits as uint8), (args_1[ext].word as uint8))
                    let base = args_1.find(opr2)
                    if base < 0 {
                        log::fatalf("%s: couldn't find base field %s in %s", text, opr2, args_1)
                    }
                    (f2.offs, f2.bits, f2.word) = ((args_1[base].offs as uint8), (args_1[base].bits as uint8), (args_1[base].word as uint8))
                }
                (opr == "mb") | (opr == "me") => {
                    let i_10 = args_1.find(opr)
                    if i_10 < 0 {
                        log::fatalf("%s: couldn't find special 'm[be]' field for %s in %s", text, opr, args_1)
                    }
                    (f1.offs, f1.bits, f1.word) = (((args_1[i_10].offs + args_1[i_10].bits) as uint8) - 1, 1, (args_1[i_10].word as uint8))
                    (f2.offs, f2.bits, f2.word) = ((args_1[i_10].offs as uint8), (args_1[i_10].bits as uint8) - 1, (args_1[i_10].word as uint8))
                }
                (opr == "spr") | (opr == "tbr") | (opr == "tmr") | (opr == "dcr") => {
                    let i_11 = args_1.find(opr)
                    if i_11 < 0 {
                        log::fatalf("%s: couldn't find special 'spr' field for %s in %s", text, opr, args_1)
                    }
                    if args_1[i_11].bits != 10 {
                        log::fatalf("%s: special 'spr' field is not 10-bit: %s", text, args_1)
                    }
                    (f1.offs, f1.bits, f2.word) = ((args_1[i_11].offs as uint8) + 5, 5, (args_1[i_11].word as uint8))
                    (f2.offs, f2.bits, f2.word) = ((args_1[i_11].offs as uint8), 5, (args_1[i_11].word as uint8))
                }
                _ => {
                    let i_12 = args_1.find(opr)
                    if i_12 < 0 {
                        log::fatalf("%s: couldn't find %s in %s", text, opr, args_1)
                    }
                    (f1.offs, f1.bits, f1.word) = ((args_1[i_12].offs as uint8), (args_1[i_12].bits as uint8), (args_1[i_12].word as uint8))
                }
            }
            field.bit_fields.append(f1)
            field.bit_field_names = field.bit_field_names.appending(opr)
            if f2.bits > 0 {
                field.bit_fields.append(f2)
                field.bit_field_names = field.bit_field_names.appending(opr2)
            }
            if f3.bits > 0 {
                field.bit_fields.append(f3)
                field.bit_field_names = field.bit_field_names.appending(opr3)
            }
            inst_1.fields = inst_1.fields.appending(field)
        }
        if *debug {
            fmt::printf("%v\n", inst_1)
        }
        inst_1.isa = isa_level
        inst_1.mem_op = has_memory_arg(&inst_1)
        inst_1.mem_op_x = inst_1.mem_op and (inst_1.op[inst_1.op.length() - 1] == 'x')
        inst_1.mem_op_st = inst_1.mem_op and strings::contains(inst_1.text, "Store")
        inst_1.words = 1
        inst_1.order = p.next_order
        p.next_order += 1
        if ispfx {
            inst_1.words = 2
        }
        found_inst = found_inst.appending(inst_1)
    }
    sort::sort((found_inst as InstArray))
    p.insts = p.insts.extend(found_inst)
}

// condRegexp is a regular expression that matches condition in mnemonics (e.g. "AA=1")
const COND_REGEXP = "\\s*([[:alpha:]]+)=([0-9a-f]+)\\s*"

// condRe matches condition in mnemonics (e.g. "AA=1")
let cond_re = regexp::must_compile(COND_REGEXP)

// instRe matches instruction with potentially multiple conditions in mnemonics
let inst_re = regexp::must_compile("^(.*?)\\s?(\\((" + COND_REGEXP + ")+\\))?$")

// categoryRe matches intruction category notices in mnemonics
let category_re = regexp::must_compile("(\\s*\\[Category:[^]]*\\]\\s*)|(\\s*\\[Co-requisite[^]]*\\]\\s*)|(\\s*\\(\\s*0[Xx][[0-9A-Fa-f_]{9}\\s*\\)\\s*)")

// operandRe matches each operand (including opcode) in instruction mnemonics
let operand_re = regexp::must_compile("([[:alpha:]][[:alnum:]_]*\\.?)")

// printText implements the -fmt=text mode, which is not implemented (yet?).
function print_text(p: &Prog) {
    log::fatal("-fmt=text not implemented")
}

// Some ISA instructions look like memory ops, but are not.
let is_not_memop_map = ({string: boolean}) { "lxvkq": true, "lvsl": true, "lvsr": true }

// Some ISA instructions are memops, but are not described like "Load ..." or "Store ..."
let is_memop_map = ({string: boolean}) { "hashst": true, "hashstp": true, "hashchk": true, "hashchkp": true }

// Does this instruction contain a memory argument (e.g x-form load or d-form store)
function has_memory_arg(insn: &Inst) -> boolean {
    return ((strings::has_prefix(insn.text, "Load") or strings::has_prefix(insn.text, "Store") or strings::has_prefix(insn.text, "Prefixed Load") or strings::has_prefix(insn.text, "Prefixed Store")) and not is_not_memop_map[insn.op]) or is_memop_map[insn.op]
}

// Generate a function which takes an obj.Proj and convert it into
// machine code in the supplied buffer. These functions are used
// by asm9.go.
function insn_enc_func_str(insn: &Inst, first_name: [string; 2]) -> string {
    let buf = &bytes::Buffer {}
    let mutable arg_order = ([string]) { "p.To", "p.From", "p", "p.RestArgs[0].Addr", "p.RestArgs[1].Addr", "p.RestArgs[2].Addr" }
    if insn.fields.length() > arg_order.length() {
        log::fatalf("cannot handle %v. Only %d args supported.", insn, arg_order.length())
    }
    let is_immediate = function(t: asm::ArgType) -> boolean {
        return (t == asm::TYPE_IMM_UNSIGNED) or (t == asm::TYPE_SP_REG) or (t == asm::TYPE_IMM_SIGNED) or (t == asm::TYPE_OFFSET) or (t == asm::TYPE_NEG_OFFSET)
    }
    if insn.mem_op {
        if insn.mem_op_st {
            (arg_order[0], arg_order[1]) = (arg_order[1], arg_order[0])
        }
        arg_order[2] = arg_order[1]
    } else if (insn.fields.length() > 2) and is_immediate(insn.fields[2].type) {
        arg_order = arg_order[0..<2].extend(arg_order[3..])
    }
    fmt::fprintf(buf, "// %s\n", insn.encoding)
    fmt::fprintf(buf, "func type_%s(c *ctxt9, p *obj.Prog, t *Optab, out *[5]uint32) {\n", insn.op)
    if insn.words > 1 {
        fmt::fprintf(buf, "o0 := GenPfxOpcodes[p.As - A%s]\n", first_name[1])
    }
    fmt::fprintf(buf, "o%d := GenOpcodes[p.As - A%s]\n", insn.words - 1, first_name[0])
    let mutable err_check = ""
    for (j, atype) in insn.fields {
        let mutable itype = ".Reg"
        if is_immediate(atype.type) {
            itype = ".Offset"
        } else if insn.mem_op_x and (atype.name == "RA") {
            itype = ".Index"
        }
        let mutable bit_pos = (0 as uint64)
        if atype.type == asm::TYPE_VEC_SP_REG {
            bit_pos += 1
        }
        for f in atype.bit_fields {
            bit_pos += (f.bits as uint64)
        }
        bit_pos += (atype.shift as uint64)
        let bits_1 = bit_pos
        for (i, f_1) in atype.bit_fields {
            bit_pos -= (f_1.bits as uint64)
            let mutable arg_str = arg_order[j] + itype
            if bit_pos != 0 {
                arg_str = fmt::sprintf("(%s>>%d)", arg_str, bit_pos)
            }
            let mutable mask = (1 << (f_1.bits as uint64)) - 1
            let shift = 32 - (f_1.offs as uint64) - (f_1.bits as uint64)
            fmt::fprintf(buf, "o%d |= uint32(%s&0x%x)<<%d // %s\n", f_1.word, arg_str, mask, shift, atype.bit_field_names[i])
        }
        if (atype.type != asm::TYPE_NEG_OFFSET) and (atype.shift != 0) and (atype.shift != 16) and (bits_1 != 32) {
            let arg = arg_order[j] + itype
            let mod = (1 << atype.shift) - 1
            err_check += fmt::sprintf("if %s & 0x%x != 0 {\n", arg, mod)
            err_check += fmt::sprintf("c.ctxt.Diag(\"Constant 0x%%x (%%d) is not a multiple of %d\\n%%v\",%s,%s,p)\n", mod + 1, arg, arg)
            err_check += fmt::sprintf("}\n")
        }
        if atype.type == asm::TYPE_NEG_OFFSET {
            let arg_1 = arg_order[j] + itype
            let mutable mask_1 = -1 << (atype.bit_fields.num_bits() + (atype.shift as integer))
            let maskl = mask_1
            mask_1 |= (1 << atype.shift) - 1
            let min_1 = maskl
            let max_1 = maskl | (~mask_1)
            let step = 1 << atype.shift
            err_check += fmt::sprintf("if %s & 0x%x != 0x%x {\n", arg_1, (mask_1 as uint32), (maskl as uint32))
            err_check += fmt::sprintf("c.ctxt.Diag(\"Constant(%%d) must within the range of [%d,%d] in steps of %d\\n%%v\",%s,p)\n", min_1, max_1, step, arg_1)
            err_check += fmt::sprintf("}\n")
        }
        j += 1
    }
    buf.write_string(err_check)
    if insn.words > 1 {
        fmt::fprintf(buf, "out[1] = o1\n")
    }
    fmt::fprintf(buf, "out[0] = o0\n")
    fmt::fprintf(buf, "}\n")
    return buf.string()
}

// Generate a stringed name representing the type of arguments ISA
// instruction needs to be encoded into a usable machine instruction
function insn_type_str(insn: &Inst, unique_reg_types: boolean) -> string {
    if insn.fields.length() == 0 {
        return "type_none"
    }
    let mutable ret = "type_"
    if insn.mem_op {
        if insn.mem_op_st {
            ret += "st_"
        } else {
            ret += "ld_"
        }
    }
    for atype in insn.fields {
        when atype.type is {
            asm::TYPE_REG | asm::TYPE_FP_REG | asm::TYPE_VEC_REG | asm::TYPE_COND_REG_BIT => {
                if unique_reg_types {
                    ret += ({asm::ArgType: string}) { asm::TYPE_REG: "R", asm::TYPE_FP_REG: "F", asm::TYPE_VEC_REG: "V", asm::TYPE_COND_REG_BIT: "C" }[atype.type]
                    if atype.name[atype.name.length() - 1] == 'p' {
                        ret += "p"
                    }
                } else {
                    ret += "R"
                }
            }
            asm::TYPE_MMA_REG | asm::TYPE_COND_REG_FIELD => {
                ret += "M"
            }
            asm::TYPE_SP_REG => {
                ret += "P"
            }
            asm::TYPE_VEC_S_REG => {
                ret += "X"
            }
            asm::TYPE_VEC_SP_REG => {
                ret += "Y"
            }
            asm::TYPE_IMM_SIGNED | asm::TYPE_OFFSET | asm::TYPE_IMM_UNSIGNED => {
                if atype.type == asm::TYPE_IMM_UNSIGNED {
                    ret += "I"
                } else {
                    ret += "S"
                }
                if atype.shift != 0 {
                    ret += fmt::sprintf("%d", atype.shift)
                }
            }
            asm::TYPE_NEG_OFFSET => {
                ret += "N"
            }
            _ => {
                log::fatalf("Unhandled type in insnTypeStr: %v\n", atype)
            }
        }
        for bf in atype.bit_fields {
            ret += fmt::sprintf("_%d_%d", (bf.word * 32) + bf.offs, bf.bits)
        }
    }
    return ret
}

export struct AggInfo {
    export insns: [&Inst] `json:"Insns"`,
    export typef: string `json:"Typef"`,
}

// Generate an Optab entry for a set of instructions with identical argument types
// and write it to buf.
function gen_optab_entry(ta: &AggInfo, type_map: {string: &Inst}) -> string {
    let buf = &bytes::Buffer {}
    let fit_arg = function(f: &Field, i: &Inst) -> string {
        let arg_to_reg_type = ({asm::ArgType: string}) { asm::TYPE_REG: "C_REG", asm::TYPE_COND_REG_FIELD: "C_CREG", asm::TYPE_COND_REG_BIT: "C_CRBIT", asm::TYPE_FP_REG: "C_FREG", asm::TYPE_VEC_REG: "C_VREG", asm::TYPE_VEC_S_REG: "C_VSREG", asm::TYPE_VEC_SP_REG: "C_VSREG", asm::TYPE_MMA_REG: "C_AREG", asm::TYPE_SP_REG: "C_SPR" }
        {
            let (t, fnd) = arg_to_reg_type[f.type]
            if fnd {
                if f.name[f.name.length() - 1] == 'p' {
                    return t + "P"
                }
                return t
            }
        }
        let mutable bits_1 = f.shift
        for sf in f.bit_fields {
            bits_1 += sf.bits
        }
        let mutable shift = ""
        if f.shift != 0 {
            shift = fmt::sprintf("S%d", f.shift)
        }
        let mutable sign = "U"
        if (f.type == asm::TYPE_IMM_SIGNED) or (f.type == asm::TYPE_OFFSET) {
            sign = "S"
            if f.type == asm::TYPE_OFFSET {
                shift = ""
            }
        }
        if f.type == asm::TYPE_NEG_OFFSET {
            sign = "S"
            bits_1 = 16
            shift = ""
        }
        return fmt::sprintf("C_%s%d%sCON", sign, bits_1, shift)
    }
    let insn = ta.insns[0]
    let mutable args = ([string; 6])::zero()
    let arg_order = ([integer]) { 5, 0, 1, 2, 3, 4 }
    let mutable i_1 = 0
    for j in insn.fields {
        let at = fit_arg(&j, insn)
        if (arg_order[i_1] == 1) and not strings::has_suffix(at, "REG") {
            i_1 += 1
        }
        args[arg_order[i_1]] = at
        i_1 += 1
    }
    if insn.mem_op {
        when args[0] + " " + args[1] is {
            "C_REG C_REG" => {
                args[0] = "C_XOREG"
            }
            "C_S16CON C_REG" => {
                args[0] = "C_SOREG"
            }
            "C_S34CON C_REG" => {
                args[0] = "C_LOREG"
            }
        }
        args[1] = ""
        if insn.mem_op_st {
            (args[0], args[5]) = (args[5], args[0])
        }
    }
    fmt::fprintf(buf, "{as: A%s,", op_name(insn.op))
    for (i_2, s) in args {
        if s.length() <= 0 {
            continue
        }
        fmt::fprintf(buf, "a%d: %s, ", i_2 + 1, s)
    }
    let typef = type_map[ta.typef].op
    let mutable pfx = ""
    if insn.words > 1 {
        pfx = " ispfx: true,"
    }
    fmt::fprintf(buf, "asmout: type_%s,%s size: %d},\n", typef, pfx, insn.words * 4)
    return buf.string()
}

// printEncoder implements the -fmt=encoder mode. This generates a go file named
// asm9_gtables.go.new. It is self-contained and is called into by the PPC64
// assembler routines.
//
// For now it is restricted to generating code for ISA 3.1 and newer, but it could
// support older ISA versions with some work, and integration effort.
function print_encoder(p: &Prog) {
    const MIN_ISA = ISA_V31
    let mutable type_map = ({string: &Inst})::new()
    let mutable type_agg_map = ({string: &AggInfo})::new()
    let oplist_buf: bytes::Buffer = bytes::Buffer {}
    let opname_buf: bytes::Buffer = bytes::Buffer {}
    let mutable first_insn = ([string; 2])::zero()
    sort::slice(p.insts, function(i: integer, j: integer) -> boolean {
        if p.insts[i].words != p.insts[j].words {
            return p.insts[i].words < p.insts[j].words
        }
        return p.insts[i].order > p.insts[j].order
    })
    for (i_1, insn) in p.insts {
        if insn.isa < MIN_ISA {
            continue
        }
        let mutable extra = ""
        if first_insn[insn.words - 1] == "" {
            first_insn[insn.words - 1] = op_name(insn.op)
            if insn.words == 1 {
                extra = " = ALASTAOUT + iota"
            }
        }
        let op_type = insn_type_str(&insn, false)
        let op_type_optab = insn_type_str(&insn, true)
        fmt::fprintf(&oplist_buf, "A%s%s\n", op_name(insn.op), extra)
        fmt::fprintf(&opname_buf, "\"%s\",\n", op_name(insn.op))
        {
            let (_, fnd) = type_map[op_type]
            if not fnd {
                type_map[op_type] = &p.insts[i_1]
            }
        }
        let (mutable at, fnd_1) = type_agg_map[op_type_optab]
        if not fnd_1 {
            type_agg_map[op_type_optab] = &AggInfo { insns: ([&Inst]) { &p.insts[i_1] }, typef: op_type }
        } else {
            at.insns = at.insns.appending(&p.insts[i_1])
        }
    }
    fmt::fprintf(&oplist_buf, "ALASTGEN\n")
    fmt::fprintf(&oplist_buf, "AFIRSTGEN = A%s\n", first_insn[0])
    let mutable targ = struct { export input_file: string `json:"InputFile"`, export insts: [Inst] `json:"Insts"`, export min_isa: Isaversion `json:"MinISA"`, export type_agg_list: [&AggInfo] `json:"TypeAggList"`, export type_list: [&Inst] `json:"TypeList"`, export first_insn: [string; 2] `json:"FirstInsn"`, export type_map: {string: &Inst} `json:"TypeMap"`, export oplist: string `json:"Oplist"`, export opnames: string `json:"Opnames"` } { input_file: input_file, insts: p.insts, min_isa: MIN_ISA, first_insn: first_insn, type_map: type_map, oplist: oplist_buf.string(), opnames: opname_buf.string() }
    for v in type_agg_map.values() {
        targ.type_agg_list = targ.type_agg_list.appending(v)
    }
    for v_1 in type_map.values() {
        targ.type_list = targ.type_list.appending(v_1)
    }
    sort::slice(targ.type_agg_list, function(i_2: integer, j_1: integer) -> boolean {
        return targ.type_agg_list[i_2].insns[0].op < targ.type_agg_list[j_1].insns[0].op
    })
    sort::slice(targ.type_list, function(i_3: integer, j_2: integer) -> boolean {
        return targ.type_list[i_3].op < targ.type_list[j_2].op
    })
    let asm9_gtable_go = "\n\t\t// DO NOT EDIT\n\t\t// generated by: ppc64map -fmt=encoder {{.InputFile}}\n\n\t\tpackage ppc64\n\n\t\timport (\n\t\t\t\"cmd/internal/obj\"\n\t\t)\n\n\t\tconst (\n\t\t\t{{print $.Oplist -}}\n\t\t)\n\n\t\tvar GenAnames = []string {\n\t\t\t{{print $.Opnames -}}\n\t\t}\n\n\t\tvar GenOpcodes = [...]uint32 {\n\t\t\t{{range $v := .Insts}}{{if ge $v.Isa $.MinISA -}}\n\t\t\t{{if (eq $v.Words 1)}}{{printf \"0x%08x, // A%s\" $v.Value  (opname $v.Op)}}\n\t\t\t{{else}}              {{printf \"0x%08x, // A%s\" $v.SValue (opname $v.Op)}}\n\t\t\t{{end}}{{end}}{{end -}}\n\t\t}\n\n\t\tvar GenPfxOpcodes = [...]uint32 {\n\t\t\t{{range $v := .Insts}}{{if and (ge $v.Isa $.MinISA) (eq $v.Words 2) -}}\n\t\t\t{{printf \"0x%08x, // A%s\" $v.Value (opname $v.Op)}}\n\t\t\t{{end}}{{end -}}\n\t\t}\n\n\t\tvar optabGen = []Optab {\n\t\t\t{{range $v := .TypeAggList -}}\n\t\t\t{{genoptabentry $v $.TypeMap -}}\n\t\t\t{{end -}}\n\t\t}\n\n\t\t{{range $v := .TypeList}}\n\t\t{{genencoderfunc $v $.FirstInsn}}\n\t\t{{end}}\n\n\t\tfunc opsetGen(from obj.As) bool {\n\t\t\tr0 := from & obj.AMask\n\t\t\tswitch from {\n\t\t\t{{range $v := .TypeAggList -}}\n\t\t\tcase A{{opname (index $v.Insns 0).Op}}:\n\t\t\t\t{{range $w := (slice $v.Insns 1) -}}\n\t\t\t\topset(A{{opname $w.Op}},r0)\n\t\t\t\t{{end -}}\n\t\t\t{{end -}}\n\t\t\tdefault:\n\t\t\t\treturn false\n\t\t\t}\n\t\t\treturn true\n\t\t}\n\t"
    let tmpl = template::new("asm9_gtable.go")
    tmpl.funcs(template::FuncMap { "opname": op_name, "genencoderfunc": insn_enc_func_str, "genoptabentry": gen_optab_entry })
    tmpl.parse(asm9_gtable_go)
    let tbuf: bytes::Buffer = bytes::Buffer {}
    {
        let err = tmpl.execute(&tbuf, targ)
        if err != nil {
            log::fatal(err)
        }
    }
    let (tout, err_1) = gofmt::source(tbuf.bytes())
    if err_1 != nil {
        fmt::printf("%s", tbuf.bytes())
        log::fatalf("gofmt error: %v", err_1)
    }
    {
        let err_2 = os::write_file("asm9_gtables.go.new", tout, 0666)
        if err_2 != nil {
            log::fatalf("Failed to create asm9_gtables.new: %v", err_2)
        }
    }
}

// printASM implements the -fmt=asm mode.  This prints out a gnu assembler file
// which can be used to used to generate test output to verify the golang
// disassembler's gnu output matches gnu binutils. This is used as an input to
// ppc64util to generate the decode_generated.txt test case.
function print_asm(p: &Prog) {
    fmt::printf("#include \"hack.h\"\n")
    fmt::printf(".text\n")
    for inst in p.insts {
        let mutable str = inst.encoding
        if (str[0] == 'p') and (str[str.length() - 1] == 'R') {
            str = strings::replace(str, "D(RA),R", "Dpfx(RApfx),Rpfx", 1)
            str = strings::replace(str, "RA,SI,R", "RApfx,SIpfx,Rpfx", 1)
        }
        fmt::printf("\t%s\n", str)
    }
}

// opName translate an opcode to a valid Go identifier all-cap op name.
function op_name(op: string) -> string {
    return strings::to_upper(strings::replace(op, ".", "CC", 1))
}

// argFieldName constructs a name for the argField
function arg_field_name(f: Field) -> string {
    let mutable ns = ([string]) { "ap", f.type.string() }
    for b in f.bit_fields {
        ns = ns.appending(fmt::sprintf("%d_%d", (b.word * 32) + b.offs, ((b.word * 32) + b.offs + b.bits) - 1))
    }
    if f.shift > 0 {
        ns = ns.appending(fmt::sprintf("shift%d", f.shift))
    }
    return strings::join(ns, "_")
}

let func_body_tmpl = template::must(template::new("funcBody").parse(""))

// printDecoder implements the -fmt=decoder mode.
// It emits the tables.go for package armasm's decoder.
function print_decoder(p: &Prog) {
    let buf: bytes::Buffer = bytes::Buffer {}
    fmt::fprintf(&buf, "// Code generated by ppc64map -fmt=decoder %s DO NOT EDIT.\n", input_file)
    fmt::fprintf(&buf, "\n")
    fmt::fprintf(&buf, "package ppc64asm\n\n")
    let mutable m = ({string: boolean})::new()
    fmt::fprintf(&buf, "const (\n\t_ Op = iota\n")
    for inst in p.insts {
        let name = op_name(inst.op)
        {
            let ok = m[name]
            if ok {
                continue
            }
        }
        m[name] = true
        fmt::fprintf(&buf, "\t%s\n", name)
    }
    fmt::fprint(&buf, ")\n\n\n")
    m = ({string: boolean})::new()
    fmt::fprintf(&buf, "var opstr = [...]string{\n")
    for inst_1 in p.insts {
        let name_1 = op_name(inst_1.op)
        {
            let ok_1 = m[name_1]
            if ok_1 {
                continue
            }
        }
        m[name_1] = true
        fmt::fprintf(&buf, "\t%s: %q,\n", op_name(inst_1.op), inst_1.op)
    }
    fmt::fprint(&buf, "}\n\n\n")
    fmt::fprintf(&buf, "var (\n")
    m = ({string: boolean})::new()
    for inst_2 in p.insts {
        for f in inst_2.fields {
            let name_2 = arg_field_name(f)
            {
                let ok_2 = m[name_2]
                if ok_2 {
                    continue
                }
            }
            m[name_2] = true
            fmt::fprintf(&buf, "\t%s = &argField{Type: %#v, Shift: %d, BitFields: BitFields{", name_2, f.type, f.shift)
            for b in f.bit_fields {
                fmt::fprintf(&buf, "{%d, %d, %d},", b.offs, b.bits, b.word)
            }
            fmt::fprintf(&buf, "}}\n")
        }
    }
    fmt::fprint(&buf, ")\n\n\n")
    fmt::fprintf(&buf, "var instFormats = [...]instFormat{\n")
    for inst_3 in p.insts {
        let (mutable m_1, mutable v, mutable dc) = ((inst_3.mask as uint64) << 32, (inst_3.value as uint64) << 32, (inst_3.dont_care as uint64) << 32)
        (m_1, v, dc) = ((inst_3.s_mask as uint64) | m_1, (inst_3.s_value as uint64) | v, (inst_3.s_dont_care as uint64) | dc)
        fmt::fprintf(&buf, "\t{ %s, %#x, %#x, %#x,", op_name(inst_3.op), m_1, v, dc)
        fmt::fprintf(&buf, " // %s (%s)\n\t\t[6]*argField{", inst_3.text, inst_3.encoding)
        for f_1 in inst_3.fields {
            fmt::fprintf(&buf, "%s, ", arg_field_name(f_1))
        }
        fmt::fprintf(&buf, "}},\n")
    }
    fmt::fprint(&buf, "}\n\n")
    let (out, err) = gofmt::source(buf.bytes())
    if err != nil {
        log::fatalf("gofmt error: %v", err)
        fmt::printf("%s", buf.bytes())
    } else {
        fmt::printf("%s", out)
    }
}
