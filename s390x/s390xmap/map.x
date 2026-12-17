// Copyright 2024 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// s390xmap constructs the s390x opcode map from the instruction set CSV file.
//
// Usage:
//
//	s390map [-fmt=format] s390x.csv
//
// The known output formats are:
//
//	text (default) - print decoding tree in text form
//	decoder - print decoding tables for the s390xasm package
//	encoder - generate a self-contained file which can be used to encode
//		  go obj.Progs into machine code
//	asm - generate a GNU asm file which can be compiled by gcc containing
//	      all opcodes discovered in s390x.csv using macro friendly arguments.

module main

import bytes
import encoding.csv
import flag
import fmt
import x.format as gofmt
import log
import os
import regexp
import strconv
import strings
import "golang.org/x/arch/s390x/s390xasm" as asm

let format = flag::string_val("fmt", "text", "output format: text, decoder, asm")

let debug = flag::bool_val("debug", false, "enable debugging output")

let mutable input_file: string

function usage() {
    fmt::fprintf(os::stderr, "usage: s390xmap [-fmt=format] s390x.csv\n")
    os::exit(2)
}

function main() {
    log::set_flags(0)
    log::set_prefix("s390xmap: ")
    flag::usage = usage
    flag::parse()
    if flag::n_arg() != 1 {
        usage()
    }
    input_file = flag::arg(0)
    let mutable print_typ: (&Prog) -> unit = nil
    when *format is {
        _ => {
            log::fatalf("unknown output format %q", *format)
        }
        "text" => {
            print_typ = print_text
        }
        "decoder" => {
            print_typ = print_decoder
        }
        "asm" => {
            print_typ = print_asm
        }
        "encoder" => {
            print_typ = print_encoder
        }
    }
    let (p, err) = read_csv(flag::arg(0))
    if err != nil {
        log::fatal(err)
    }
    log::printf("Parsed %d instruction forms.", p.insts.length())
    print_typ(p)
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
    if table[0].length() < 3 {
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
    export bit_field: asm::BitField `json:"BitField"`,
    export type: asm::ArgType `json:"Type"`,
    flags: uint16,
}

export function (f: Field).string() -> string {
    return fmt::sprintf("%v(%s%v)", f.type, f.name, f.bit_field)
}

export struct Inst {
    export text: string `json:"Text"`,
    export encoding: string `json:"Encoding"`,
    export op: string `json:"Op"`,
    export mask: uint64 `json:"Mask"`,
    export value: uint64 `json:"Value"`,
    export dont_care: uint64 `json:"DontCare"`,
    export len: uint16 `json:"Len"`,
    export fields: [Field] `json:"Fields"`,
}

export function (i: Inst).string() -> string {
    return fmt::sprintf("%s (%s) %08x/%08x %v (%s)", i.op, i.encoding, i.value, i.mask, i.fields, i.text)
}

export struct Arg {
    export name: string `json:"Name"`,
    export bits: int8 `json:"Bits"`,
    export offs: int8 `json:"Offs"`,
}

export function (a: Arg).string() -> string {
    return fmt::sprintf("%s[%d:%d]", a.name, a.offs, (a.offs + a.bits) - 1)
}

export function (a: Arg).maximum() -> integer {
    return (1 << (a.bits as uint8)) - 1
}

export function (a: Arg).bit_mask() -> uint64 {
    return (a.maximum() as uint64) << a.shift()
}

export function (a: Arg).shift() -> uint8 {
    return ((64 - a.offs - a.bits) as uint8)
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

// Split the string encoding into an Args. The encoding string loosely matches the regex
// (arg@bitpos|)+
function parse_fields(encoding: string, text: string) -> Args {
    let mutable err: Error = nil
    let mutable args: Args = nil
    let fields = strings::split(encoding, "|")
    for (i, f) in fields {
        let (mutable name, mutable off) = ("", -1)
        if f == "" {
            off = 64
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
            (off, err) = strconv::atoi(f[j + 1..])
            if err != nil {
                fmt::fprintf(os::stderr, "err for: %s has: %s for %s\n", f[..<j], err, f[j + 1..])
            }
            name = f[..<j]
        }
        if args.length() > 0 {
            args[args.length() - 1].bits += (off as int8)
        }
        if (name != "") and (name != "??") {
            let arg = Arg { name: name, offs: (off as int8), bits: ((-off) as int8) }
            args.append(arg)
        }
    }
    return args
}

// Compute the Mask (usually Opcode + secondary Opcode bitfields),
// the Value (the expected value under the mask), and
// reserved bits (i.e the // fields which should be set to 0)
function compute_mask_value_reserved(args: Args, text: string) -> (uint64, uint64, uint64) {
    let mutable mask: uint64 = 0
    _ = mask
    let mutable value: uint64 = 0
    _ = value
    let mutable reserved: uint64 = 0
    _ = reserved
    {
        let mutable i = 0
        while i < args.length() {
            let arg = args[i]
            let (v, err) = strconv::atoi(arg.name)
            when {
                ((err == nil) and (v >= 0)) => {
                    if (v < 0) or (v > arg.maximum()) {
                        fmt::fprintf(os::stderr, "%s: field %s value (%d) is out of range (%d-bit)\n", text, arg, v, arg.bits)
                    }
                    mask |= arg.bit_mask()
                    value |= (v as uint64) << arg.shift()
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
    if (mask & reserved) != 0 {
        log::fatalf("%s: mask (%08x) and don't care (%08x) collide", text, mask, reserved)
    }
    if (value & ~(mask as uint64)) != 0 {
        log::fatalf("%s: value (%08x) out of range of mask (%08x)", text, value, mask)
    }
    return (mask, value, reserved)
}

export function imm_signed_8bit_check(op: string) -> boolean {
    let imm_8 = ([string]) { "ASI", "AGSI", "ALSI", "ALGSI", "CIB", "CGIB", "CIJ", "CGIJ", "NI", "NIY", "OI", "OIY", "XI", "XIY" }
    let mutable ret: boolean = false
    ret = false
    for str in imm_8 {
        if strings::compare(op, str) == 0 {
            ret = true
            break
        }
    }
    return ret
}

export function imm_signed_16bit_check(op: string) -> boolean {
    let imm_16 = ([string]) { "AHI", "AGHI", "ALHSIK", "ALGHSIK", "AHIK", "AGHIK", "LHI", "LGHI", "MVGHI", "CIT", "CGIT", "CGHI", "CGHSI", "CHHSI", "CHI", "CHSI", "CRJ", "CGRJ", "NIHH", "NILL", "NIHL", "NILH", "LLIHH", "LLILL", "LLIHL", "LLILH", "OIHH", "OILL", "OIHL", "OILH", "VLEIB", "VLEIH", "VLEIF", "VLEIG" }
    let mutable ret: boolean = false
    ret = false
    for str in imm_16 {
        if strings::compare(op, str) == 0 {
            ret = true
            break
        }
    }
    return ret
}

export function imm_signed_32bit_check(op: string) -> boolean {
    let imm_32 = ([string]) { "AFI", "AGFI", "AIH", "CIH", "CFI", "CGFI", "CRL", "STRL", "STGRL", "LGFI", "LLIHF", "LLILF", "MSFI", "MSGFI", "MGHI", "MHI", "NIHF", "NILF", "OILF", "OIHF", "XILF", "XIHF" }
    let mutable ret: boolean = false
    ret = false
    for str in imm_32 {
        if strings::compare(op, str) == 0 {
            ret = true
            break
        }
    }
    return ret
}

function check_flags(flags: string) -> boolean {
    if strings::contains(flags, "Da") {
        return true
    } else if strings::contains(flags, "Db") {
        return true
    } else if strings::contains(flags, "Dt") {
        return true
    } else {
        return false
    }
}

// Parse a row from the CSV describing the instructions, and place the
// detected instructions into p. One entry may generate multiple intruction
// entries as each extended mnemonic listed in text is treated like a unique
// instruction.
function add(mutable p: &Prog, text: string, mnemonics: string, encoding: string, flags: string) {
    let mutable args: Args = nil
    args = parse_fields(encoding, text)
    let (mask, value, dont_care) = compute_mask_value_reserved(args, text)
    let mutable inst = Inst { text: text, encoding: mnemonics, value: value, mask: mask, dont_care: dont_care }
    for (i, opr) in operand_re.find_all_string(mnemonics, -1) {
        if i == 0 {
            inst.op = opr
            continue
        }
        let mutable field = Field { name: opr }
        let mutable typ = asm::TYPE_UNKNOWN
        let mutable flag_1 = (0 as uint16)
        when opr is {
            "R1" | "R2" | "R3" => {
                let s = strings::split(mnemonics, " ")
                when opr is {
                    "R1" => {
                        when s[0] is {
                            "CPDT" | "CPXT" | "CDXT" | "CZXT" | "CZDT" => {
                                typ = asm::TYPE_FP_REG
                                flag_1 = 0x2
                            }
                            "CUXTR" | "EEXTR" | "EEDTR" | "EFPC" | "ESXTR" | "ESDTR" | "LGDR" | "SFPC" | "SFASR" => {
                                typ = asm::TYPE_REG
                                flag_1 = 0x1
                            }
                            "CPYA" | "LAM" | "LAMY" | "STAM" | "STAMY" | "SAR" | "TAR" => {
                                typ = asm::TYPE_AC_REG
                                flag_1 = 0x3
                            }
                            "LCTL" | "LCTLG" | "STCTL" | "STCTG" => {
                                typ = asm::TYPE_C_REG
                                flag_1 = 0x4
                            }
                            _ => {
                                if check_flags(flags) {
                                    if strings::contains(text, "CONVERT TO") {
                                        typ = asm::TYPE_REG
                                        flag_1 = 0x1
                                    } else {
                                        typ = asm::TYPE_FP_REG
                                        flag_1 = 0x2
                                    }
                                } else {
                                    typ = asm::TYPE_REG
                                    flag_1 = 0x1
                                }
                            }
                        }
                    }
                    "R2" => {
                        when s[0] is {
                            "IEXTR" | "IEDTR" | "LDGR" | "RRXTR" | "RRDTR" => {
                                typ = asm::TYPE_REG
                                flag_1 = 0x1
                            }
                            "CPYA" | "EAR" => {
                                typ = asm::TYPE_AC_REG
                                flag_1 = 0x3
                            }
                            _ => {
                                if check_flags(flags) {
                                    if strings::contains(text, "CONVERT FROM") {
                                        typ = asm::TYPE_REG
                                        flag_1 = 0x1
                                    } else {
                                        typ = asm::TYPE_FP_REG
                                        flag_1 = 0x2
                                    }
                                } else {
                                    typ = asm::TYPE_REG
                                    flag_1 = 0x1
                                }
                            }
                        }
                    }
                    "R3" => {
                        when s[0] is {
                            "LAM" | "LAMY" | "STAM" | "STAMY" => {
                                typ = asm::TYPE_AC_REG
                                flag_1 = 0x3
                            }
                            "LCTL" | "LCTLG" | "STCTL" | "STCTG" => {
                                typ = asm::TYPE_C_REG
                                flag_1 = 0x4
                            }
                            _ => {
                                if check_flags(flags) {
                                    typ = asm::TYPE_FP_REG
                                    flag_1 = 0x2
                                } else {
                                    typ = asm::TYPE_REG
                                    flag_1 = 0x1
                                }
                            }
                        }
                    }
                }
            }
            "I" | "I1" | "I2" | "I3" | "I4" | "I5" => {
                flag_1 = 0x0
                when opr is {
                    "I" | "I1" => {
                        typ = asm::TYPE_IMM_UNSIGNED
                    }
                    "I2" => {
                        if imm_signed_8bit_check(inst.op) {
                            typ = asm::TYPE_IMM_SIGNED8
                            break
                        } else if imm_signed_16bit_check(inst.op) {
                            typ = asm::TYPE_IMM_SIGNED16
                            break
                        } else if imm_signed_32bit_check(inst.op) {
                            typ = asm::TYPE_IMM_SIGNED32
                            break
                        } else {
                            typ = asm::TYPE_IMM_UNSIGNED
                            break
                        }
                    }
                    "I3" | "I4" | "I5" => {
                        typ = asm::TYPE_IMM_UNSIGNED
                    }
                }
            }
            "RI2" | "RI3" | "RI4" => {
                flag_1 = 0x80
                let i_1 = args.find(opr)
                let count = (args[i_1].bits as uint8)
                if count == 12 {
                    typ = asm::TYPE_REG_IM_SIGNED12
                    break
                } else if count == 16 {
                    typ = asm::TYPE_REG_IM_SIGNED16
                    break
                } else if count == 24 {
                    typ = asm::TYPE_REG_IM_SIGNED24
                    break
                } else if count == 32 {
                    typ = asm::TYPE_REG_IM_SIGNED32
                    break
                }
            }
            "M1" | "M3" | "M4" | "M5" | "M6" => {
                flag_1 = 0x800
                typ = asm::TYPE_MASK
            }
            "B1" | "B2" | "B3" | "B4" => {
                typ = asm::TYPE_BASE_REG
                flag_1 = 0x20 | 0x01
            }
            "X2" => {
                typ = asm::TYPE_INDEX_REG
                flag_1 = 0x40 | 0x01
            }
            "D1" | "D2" | "D3" | "D4" => {
                flag_1 = 0x10
                let i_2 = args.find(opr)
                if (args[i_2].bits as uint8) == 20 {
                    typ = asm::TYPE_DISP_SIGNED20
                    break
                } else {
                    typ = asm::TYPE_DISP_UNSIGNED
                    break
                }
            }
            "L1" | "L2" => {
                typ = asm::TYPE_LEN
                flag_1 = 0x10
            }
            "V1" | "V2" | "V3" | "V4" | "V5" | "V6" => {
                typ = asm::TYPE_VEC_REG
                flag_1 = 0x08
            }
        }
        if typ == asm::TYPE_UNKNOWN {
            log::fatalf("%s %s unknown type for opr %s", text, inst, opr)
        }
        field.type = typ
        field.flags = flag_1
        let mutable f1: asm::BitField = asm::BitField {}
        let i_3 = args.find(opr)
        if i_3 < 0 {
            log::fatalf("%s: couldn't find %s in %s", text, opr, args)
        }
        (f1.offs, f1.bits) = ((args[i_3].offs as uint8), (args[i_3].bits as uint8))
        field.bit_field = f1
        inst.fields = inst.fields.appending(field)
    }
    if strings::has_prefix(inst.op, "V") or strings::contains(inst.op, "WFC") or strings::contains(inst.op, "WFK") {
        let bits = asm::BitField { offs: 36, bits: 4 }
        let mutable field_1 = Field { name: "RXB", bit_field: bits, type: asm::TYPE_IMM_UNSIGNED, flags: 0xC00 }
        inst.fields = inst.fields.appending(field_1)
    }
    if *debug {
        fmt::printf("%v\n", inst)
    }
    p.insts = p.insts.appending(inst)
}

// operandRe matches each operand (including opcode) in instruction mnemonics
let operand_re = regexp::must_compile("([[:alpha:]][[:alnum:]_]*\\.?)")

// printText implements the -fmt=text mode, which is not implemented (yet?).
function print_text(p: &Prog) {
    log::fatal("-fmt=text not implemented")
}

// printEncoder implements the -fmt=encoder mode. which is not implemented (yet?).
function print_encoder(p: &Prog) {
    log::fatal("-fmt=encoder not implemented")
}

function print_asm(p: &Prog) {
    fmt::printf("#include \"hack.h\"\n")
    fmt::printf(".text\n")
    for inst in p.insts {
        fmt::printf("\t%s\n", inst.encoding)
    }
}

// argFieldName constructs a name for the argField
function arg_field_name(f: Field) -> string {
    let mutable ns = ([string]) { "ap", f.type.string() }
    let b = f.bit_field
    ns = ns.appending(fmt::sprintf("%d_%d", b.offs, (b.offs + b.bits) - 1))
    return strings::join(ns, "_")
}

// printDecoder implements the -fmt=decoder mode.
// It emits the tables.go for package armasm's decoder.
function print_decoder(mutable p: &Prog) {
    let buf: bytes::Buffer = bytes::Buffer {}
    fmt::fprintf(&buf, "// Code generated by s390xmap -fmt=decoder %s DO NOT EDIT.\n", input_file)
    fmt::fprintf(&buf, "\n")
    fmt::fprintf(&buf, "package s390xasm\n\n")
    let mutable m = ({string: boolean})::new()
    fmt::fprintf(&buf, "const (\n\t_ Op = iota\n")
    {
        let mutable i = 0
        while i < p.insts.length() {
            let name = p.insts[i].op
            when name is {
                "CUUTF" | "CUTFU" | "PPNO" => {
                    m[name] = false
                    p.insts = p.insts[..<i].extend(p.insts[i + 1..])
                    i -= 1
                }
                _ => {
                    m[name] = true
                }
            }
            {
                let ok = m[name]
                if not ok {
                    i += 1
                    continue
                }
            }
            fmt::fprintf(&buf, "\t%s\n", name)
            i += 1
        }
    }
    fmt::fprint(&buf, ")\n\n\n")
    m = ({string: boolean})::new()
    fmt::fprintf(&buf, "var opstr = [...]string{\n")
    for inst in p.insts {
        let name_1 = inst.op
        {
            let ok_1 = m[name_1]
            if ok_1 {
                continue
            }
        }
        m[name_1] = true
        fmt::fprintf(&buf, "\t%s: %q,\n", inst.op, strings::to_lower(inst.op))
    }
    fmt::fprint(&buf, "}\n\n\n")
    fmt::fprintf(&buf, "var (\n")
    m = ({string: boolean})::new()
    for inst_1 in p.insts {
        for f in inst_1.fields {
            let name_2 = arg_field_name(f)
            {
                let ok_2 = m[name_2]
                if ok_2 {
                    continue
                }
            }
            m[name_2] = true
            fmt::fprintf(&buf, "\t%s = &argField{Type: %#v, flags: %#x, BitField: BitField", name_2, f.type, f.flags)
            let b = f.bit_field
            fmt::fprintf(&buf, "{%d, %d }", b.offs, b.bits)
            fmt::fprintf(&buf, "}\n")
        }
    }
    fmt::fprint(&buf, ")\n\n\n")
    fmt::fprintf(&buf, "var instFormats = [...]instFormat{\n")
    for inst_2 in p.insts {
        let (mutable m_1, v, dc) = (inst_2.mask, inst_2.value, inst_2.dont_care)
        fmt::fprintf(&buf, "\t{ %s, %#x, %#x, %#x,", inst_2.op, m_1, v, dc)
        fmt::fprintf(&buf, " // %s (%s)\n\t\t[8]*argField{", inst_2.text, inst_2.encoding)
        for f_1 in inst_2.fields {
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
