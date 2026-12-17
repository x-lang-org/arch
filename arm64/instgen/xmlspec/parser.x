// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package xmlspec implements the parser of the A64 instruction set XML specification.
// It parses the XML files and returns a list of Instruction objects.
// The expected data is fetched from:
//
//	https://developer.arm.com/-/cdn-downloads/permalink/Exploration-Tools-A64-ISA/ISA_A64/ISA_A64_xml_A_profile-2025-12.tar.gz
//
// Pass directory ISA_A64_xml_A_profile-2025-12 to ParseXMLFiles to get the instructions.
//
// Currently the parser only processes SVE and SVE2 instructions.
// Other instructions will still be unmarshalled but they won't have processing logics.

module xmlspec

import encoding.xml
import flag
import fmt
import io
import log
import os
import path
import regexp
import sort
import strconv
import strings
import sync

let debug = flag::int_val("debug", 0, "enable debug output")

let re_zreg = regexp::must_compile("(^|[^/])<Z[A-Za-z1-9]+>")
let re_preg = regexp::must_compile("<P[A-Za-z1-9]+>")

type FixedElemType = integer

export const FIXED_ARRANGEMENT: FixedElemType = 0
export const FIXED_LSL: FixedElemType = 1
export const FIXED_SXTW: FixedElemType = 2
export const FIXED_UXTW: FixedElemType = 3
export const FIXED_MOD_AMT: FixedElemType = 4

struct FixedElemRule {
    re: &regexp::Regexp,
    t: FixedElemType,
    val: string,
}

let fixed_elem_rules = ([FixedElemRule]) { FixedElemRule { re: regexp::must_compile("\\.B"), t: FIXED_ARRANGEMENT, val: "B" }, FixedElemRule { re: regexp::must_compile("\\.H"), t: FIXED_ARRANGEMENT, val: "H" }, FixedElemRule { re: regexp::must_compile("\\.S"), t: FIXED_ARRANGEMENT, val: "S" }, FixedElemRule { re: regexp::must_compile("\\.D"), t: FIXED_ARRANGEMENT, val: "D" }, FixedElemRule { re: regexp::must_compile("\\.Q"), t: FIXED_ARRANGEMENT, val: "Q" }, FixedElemRule { re: regexp::must_compile("\\.N"), t: FIXED_ARRANGEMENT, val: "N" }, FixedElemRule { re: regexp::must_compile("LSL #1"), t: FIXED_LSL, val: "1" }, FixedElemRule { re: regexp::must_compile("LSL #2"), t: FIXED_LSL, val: "2" }, FixedElemRule { re: regexp::must_compile("LSL #3"), t: FIXED_LSL, val: "3" }, FixedElemRule { re: regexp::must_compile("LSL #4"), t: FIXED_LSL, val: "4" }, FixedElemRule { re: regexp::must_compile("SXTW"), t: FIXED_SXTW, val: "SXTW" }, FixedElemRule { re: regexp::must_compile("UXTW"), t: FIXED_UXTW, val: "UXTW" }, FixedElemRule { re: regexp::must_compile("#1"), t: FIXED_MOD_AMT, val: "1" }, FixedElemRule { re: regexp::must_compile("#2"), t: FIXED_MOD_AMT, val: "2" }, FixedElemRule { re: regexp::must_compile("#3"), t: FIXED_MOD_AMT, val: "3" }, FixedElemRule { re: regexp::must_compile("#4"), t: FIXED_MOD_AMT, val: "4" }, FixedElemRule { re: regexp::must_compile("#8"), t: FIXED_MOD_AMT, val: "8" } }

struct OperandRule {
    re: &regexp::Regexp,
    class: string,
}

let operand_rules = ([OperandRule]) { OperandRule { re: regexp::must_compile("^<[PVZ][a-zA-Z]+>\\.([1-9]*[BDHQS]|<T[a-z]*>)$"), class: "AC_ARNG" }, OperandRule { re: regexp::must_compile("^<Z[a-z]+>$"), class: "AC_ZREG" }, OperandRule { re: regexp::must_compile("^<P[a-z]{1}>$"), class: "AC_PREG" }, OperandRule { re: regexp::must_compile("^<PN[a-z]{1}>$"), class: "AC_PREG" }, OperandRule { re: regexp::must_compile("^<P[N]?[a-z]{1}>\\/M$"), class: "AC_PREGZM" }, OperandRule { re: regexp::must_compile("^<P[N]?[a-z]{1}>\\/(Z|<ZM>)$"), class: "AC_PREGZM" }, OperandRule { re: regexp::must_compile("^(<[WX][a-z]+>!?|<R><[a-z]+>|X[0-9]+|{<[WX][a-z]+>})$"), class: "AC_SPZGREG" }, OperandRule { re: regexp::must_compile("^<([WX][a-z]{1}|R><n)\\|[W]?SP>$"), class: "AC_SPZGREG" }, OperandRule { re: regexp::must_compile("(^<Dd>|^<V>.*)$"), class: "AC_VREG" }, OperandRule { re: regexp::must_compile("^<[VZ][a-zA-Z]*>\\.([1-9]*[BDHQS]|<T[a-z]*>)\\[(<(index|imm)[1-9]*>|[0-9]+)\\]$"), class: "AC_ARNGIDX" }, OperandRule { re: regexp::must_compile("^{[\\s]+<[PVZ][a-z]+[1-4]*>\\.[BDHQS],*[\\s]*}\\[<index>\\]$"), class: "AC_ARNGIDX" }, OperandRule { re: regexp::must_compile("^(<P[N]?[a-z]{1}>)\\[<[a-z]+>\\]$"), class: "AC_PREGIDX" }, OperandRule { re: regexp::must_compile("^(<Z[a-z]{1}>)\\{?\\[<[a-z]+>\\]\\}?$"), class: "AC_ZREGIDX" }, OperandRule { re: regexp::must_compile("^{[\\s]+<[PVZ][a-z]+>\\.([1-9]*[BDHQS]|<T[a-z]*>)[\\s]+}$"), class: "AC_REGLIST1" }, OperandRule { re: regexp::must_compile("^{[\\s]+(<[PVZ][a-z]+([1-2]|\\+[1-2])*>\\.([1-9]*[BDHQS]|<T[a-z]*>),*[\\s]*){2}}$"), class: "AC_REGLIST2" }, OperandRule { re: regexp::must_compile("^{[\\s]+(<[PVZ][a-z]+([1-3]|\\+[1-3])*>\\.([1-9]*[BDHQS]|<T[a-z]*>)(,|-)*[\\s]*){3}}$"), class: "AC_REGLIST3" }, OperandRule { re: regexp::must_compile("^{[\\s]+(<[PVZ][a-z]+([1-4]|\\+[1-4])*>\\.([1-9]*[BDHQS]|<T[a-z]*>),*[\\s]*){4}}$"), class: "AC_REGLIST4" }, OperandRule { re: regexp::must_compile("^{[\\s]+(<[PVZ][a-z]+[1-2]*>\\.([1-9]*[BDHQS]|<T[a-z]*>)-*[\\s]*){2}}$"), class: "AC_REGLIST_RANGE" }, OperandRule { re: regexp::must_compile("^{[\\s]+(<[PVZ][a-z]+[14]>\\.([BDHQS]|<T[a-z]*>)-*[\\s]*){2}}$"), class: "AC_REGLIST_RANGE" }, OperandRule { re: regexp::must_compile("^\\[<Xn\\|SP>([\\s]*\\{,[\\s]*#([0-9]+|<[a-z]+>)\\})*\\]$"), class: "AC_MEMOFF" }, OperandRule { re: regexp::must_compile("^\\[<Z[a-z]+>\\.[BDHQS](\\{,[\\s]*#<[a-z]+>\\})*\\]$"), class: "AC_MEMOFF" }, OperandRule { re: regexp::must_compile("^\\[<Xn\\|SP>[\\s]*\\{,[\\s]*#<[a-z]+>,[\\s]*MUL[\\s]+VL[\\s]*\\}\\]$"), class: "AC_MEMOFFMULVL" }, OperandRule { re: regexp::must_compile("^\\[<Xn\\|SP>,[\\s]*(<X[a-z]+>|<Z[a-z]+>\\.[BDHQS])\\]$"), class: "AC_MEMEXT" }, OperandRule { re: regexp::must_compile("^\\[<Xn\\|SP>\\{?,[\\s]*<X[a-z]+>\\{?,[\\s]*LSL[\\s]+(<amount>|#[0-9]+)\\}?\\]$"), class: "AC_MEMEXT" }, OperandRule { re: regexp::must_compile("^\\[(<Xn\\|SP>|<Z[a-z]+>\\.[BDHQS])\\{,[\\s]*<X[a-z]+>\\}\\]$"), class: "AC_MEMEXT" }, OperandRule { re: regexp::must_compile("^\\[<Xn\\|SP>,[\\s]*<Z[a-z]+>\\.[BDHQS],[\\s]*(<mod>([\\s]+#[0-9]+)*|LSL[\\s]+#[0-9]+)\\]$"), class: "AC_MEMEXT" }, OperandRule { re: regexp::must_compile("^\\[<Z[a-z]+>\\.(<T>|[BDHQS]),[\\s]*<Z[a-z]+>\\.(<T>|[BDHQS])\\{?,[\\s]*(<mod>|SXTW\\{?|UXTW\\{?)[\\s]*<amount>\\}?\\]$"), class: "AC_MEMEXT" }, OperandRule { re: regexp::must_compile("^<prfop>$"), class: "AC_SPECIAL" }, OperandRule { re: regexp::must_compile("^<vl>$"), class: "AC_SPECIAL" }, OperandRule { re: regexp::must_compile("^<[WX][dn]+>(\\{\\s*,\\s*<pattern>(\\{\\s*,\\s*MUL\\s+#<imm>\\s*\\})?\\s*\\})?$"), class: "AC_REG_PATTERN" }, OperandRule { re: regexp::must_compile("^<Z[dn]+>\\.(<T>|[BDHQS])(\\{\\s*,\\s*<pattern>(\\{\\s*,\\s*MUL\\s+#<imm>\\s*\\})?\\s*\\})?$"), class: "AC_ZREG_PATTERN" }, OperandRule { re: regexp::must_compile("^<P[nm]>\\.<T>\\[\\s*<Wv>\\s*,\\s*<imm>\\s*\\]$"), class: "AC_PREGSEL" }, OperandRule { re: regexp::must_compile("^<P[dn]>\\.<T>(\\{\\s*,\\s*<pattern>\\s*\\})?$"), class: "AC_PREG_PATTERN" }, OperandRule { re: regexp::must_compile("(^#.*)|(<const>)$"), class: "AC_IMM" } }

// warmUpCache initializes the XML decoding cache for the Instruction type.
// This is necessary because encoding/xml uses reflect to build a cache of
// struct fields, and this process is not thread-safe if multiple goroutines
// attempt to unmarshal into the same type for the first time concurrently.
function warm_up_cache() {
    let inst: InstructionParsed = InstructionParsed {}
    let dummy_xml = "\n\t\t<instructionsection>\n\t\t\t<docvars>\n\t\t\t\t<docvar key=\"a\" value=\"b\"/>\n\t\t\t</docvars>\n\t\t\t<classes>\n\t\t\t\t<iclass>\n\t\t\t\t\t<encoding name=\"e\">\n\t\t\t\t\t\t<box hibit=\"31\" width=\"1\" name=\"n\">\n\t\t\t\t\t\t\t<c>1</c>\n\t\t\t\t\t\t</box>\n\t\t\t\t\t\t<asmtemplate>\n\t\t\t\t\t\t\t<text>ADD</text>\n\t\t\t\t\t\t\t<a link=\"s\" hover=\"h\">X0</a>\n\t\t\t\t\t\t</asmtemplate>\n\t\t\t\t\t</encoding>\n\t\t\t\t</iclass>\n\t\t\t</classes>\n\t\t\t<explanations>\n\t\t\t\t<explanation>\n\t\t\t\t\t<symbol link=\"s\">X0</symbol>\n\t\t\t\t\t<account encodedin=\"e\">\n\t\t\t\t\t\t<intro>\n\t\t\t\t\t\t\t<para>text</para>\n\t\t\t\t\t\t</intro>\n\t\t\t\t\t</account>\n\t\t\t\t\t<definition encodedin=\"e\">\n\t\t\t\t\t\t<intro>text</intro>\n\t\t\t\t\t\t<table>\n\t\t\t\t\t\t\t<tgroup cols=\"1\">\n\t\t\t\t\t\t\t\t<thead>\n\t\t\t\t\t\t\t\t\t<row>\n\t\t\t\t\t\t\t\t\t\t<entry>Val</entry>\n\t\t\t\t\t\t\t\t\t</row>\n\t\t\t\t\t\t\t\t</thead>\n\t\t\t\t\t\t\t\t<tbody>\n\t\t\t\t\t\t\t\t\t<row>\n\t\t\t\t\t\t\t\t\t\t<entry>1</entry>\n\t\t\t\t\t\t\t\t\t</row>\n\t\t\t\t\t\t\t\t</tbody>\n\t\t\t\t\t\t\t</tgroup>\n\t\t\t\t\t\t</table>\n\t\t\t\t\t</definition>\n\t\t\t\t</explanation>\n\t\t\t</explanations>\n\t\t</instructionsection>\n\t"
    _ = xml::unmarshal((dummy_xml as [byte]), &inst)
}

function init() {
    warm_up_cache()
}

export function parse_xml_files(dir: string) -> [&InstructionParsed] {
    log::println("Start parsing the xml files")
    let (files, err) = os::read_dir(dir)
    if err != nil {
        log::fatal(err)
    }
    let wg: sync::WaitGroup = sync::WaitGroup {}
    let mutable insts = ([&InstructionParsed])::with_length(files.length())
    for (i, file) in files {
        let mutable file_name = file.name()
        {
            let ext = path::ext(file_name)
            if ext != ".xml" {
                continue
            }
        }
        wg.add(1)
        file_name = path::join(dir, file_name)
        concurrently { function(name: string, i_1: integer) {
                defer wg.done()
                {
                    let inst = parse(name)
                    if inst != nil {
                        insts[i_1] = inst
                    }
                }
            }(file_name, i) }
    }
    wg.wait()
    log::println("Finish parsing the xml files")
    return insts
}

// parse parses an xml file and returns the instruction.
function parse(f: string) -> &InstructionParsed {
    let (xml_file, mutable err) = os::open(f)
    if err != nil {
        log::fatalf("Open file %s failed: %v\n", f, err)
    }
    defer xml_file.close()
    let (byte_value, _tmp) = io::read_all(xml_file)
    err = _tmp
    if err != nil {
        log::fatalf("io.ReadAll %s failed: %v\n", f, err)
    }
    let mutable inst = &InstructionParsed {}
    inst.file = f
    {
        err = xml::unmarshal(byte_value, inst)
        if err != nil {
            if strings::has_prefix(err.error(), "expected element type <instructionsection>") {
                return nil
            }
            log::fatalf("Unmarshal %s failed: %v\n", f, err)
        }
    }
    if (inst.type != "instruction") and (inst.type != "alias") {
        return nil
    }
    return inst
}

function (inst: &InstructionParsed).set_binary(mutable code: uint32, bit_val: uint32, value: string) -> uint32 {
    when value is {
        "0" | "(0)" => {
            code &= ~(bit_val as uint32)
        }
        "1" | "(1)" => {
            code |= bit_val
        }
        "x" => {
        }
        _ => {
            log::fatalf("unexpected binary value %s in %s\n", value, inst.file)
        }
    }
    return code
}

function (inst: &InstructionParsed).set_mask(mutable code: uint32, bit_val: uint32, value: string) -> uint32 {
    when value is {
        "0" | "1" | "(0)" | "(1)" => {
            code |= bit_val
        }
        "x" => {
        }
        _ => {
            log::fatalf("unexpected mask value %s in %s\n", value, inst.file)
        }
    }
    return code
}

function (inst: &InstructionParsed).box_encoding(b: Box, call_back: (uint32, uint32, string) -> uint32) -> uint32 {
    let mutable code = (0 as uint32)
    let (mutable hi, err) = strconv::atoi(b.hi_bit)
    if err != nil {
        log::fatalf("convert HiBit to int failed, HiBit = %s in %s\n", b.hi_bit, inst.file)
    }
    for c in b.cs {
        if c.col_span != "" {
            log::fatalf("unexpected colspan in %s\n", inst.file)
        }
        code = call_back(code, ((1 << hi) as uint32), c.value)
        hi -= 1
    }
    return code
}

function (inst: &InstructionParsed).supported() -> boolean {
    let mutable found_sve = false
    let mutable has_inst_class = false
    for doc in inst.doc_vars {
        if doc.key == "instr-class" {
            has_inst_class = true
            if (doc.value == "sve") or (doc.value == "sve2") {
                found_sve = true
            }
        }
    }
    if not found_sve and not has_inst_class {
        let mutable has_non_sve = false
        label 'outer:
        for ic in inst.classes.iclass {
            for av in ic.arch_variants {
                if not strings::contains(av.feature, "FEAT_SVE") {
                    has_non_sve = true
                    break 'outer
                }
            }
        }
        return not has_non_sve
    }
    return found_sve
}

// extractBinary extracts the known bits of instruction encoding in regdiagram,
// and assign the binary to inst.regdiagram.binary.
function (inst: &InstructionParsed).extract_binary() {
    if not inst.supported() {
        return
    }
    for i in 0..<inst.classes.iclass.length() {
        let (mutable bin, mutable mask) = ((0 as uint32), (0 as uint32))
        let mutable reg_diagram = &inst.classes.iclass[i].reg_diagram
        for box in reg_diagram.boxes {
            if (box.cs.length() > 1) or ((box.cs.length() == 1) and (box.cs[0].col_span == "")) {
                bin |= inst.box_encoding(box, inst.set_binary)
                mask |= inst.box_encoding(box, inst.set_mask)
            } else if (box.cs.length() == 1) and (box.cs[0].col_span != "") {
                let (mutable h, mutable err) = strconv::atoi(box.hi_bit)
                h += 1
                if err != nil {
                    log::fatalf("convert HiBit to int failed, HiBit = %s in %s\n", box.hi_bit, inst.file)
                }
                let (cs, _tmp) = strconv::atoi(box.cs[0].col_span)
                err = _tmp
                if err != nil {
                    log::fatalf("convert ColSpan to int failed, ColSpan = %s in %s\n", box.cs[0].col_span, inst.file)
                }
                if box.name == "" {
                    log::fatalf("empty name in named box in %s\n", inst.file)
                }
                if reg_diagram.var_bin == nil {
                    reg_diagram.var_bin = ({string: BitRange})::new()
                }
                {
                    let (_, ok) = reg_diagram.var_bin[box.name]
                    if ok {
                        log::fatalf("duplicate name in named box in %s\n", inst.file)
                    }
                }
                reg_diagram.var_bin[box.name] = BitRange { hi: h, lo: h - cs }
            } else {
                log::fatalf("unrecognized box in %s\n", inst.file)
            }
        }
        reg_diagram.fixed_bin = bin
        reg_diagram.mask = mask
        reg_diagram.parsed = true
        if (inst.title == "URSQRTE -- A64") or (inst.title == "URECPE -- A64") {
            reg_diagram.fixed_bin |= ((1 << 23) as uint32)
            reg_diagram.mask |= ((0b11 << 22) as uint32)
        }
        if inst.classes.iclass[i].ps_section.length() == 1 {
            let squashed_ps = inst.classes.iclass[i].ps_section[0].ps[0].ps_text
            if strings::contains(strings::join(squashed_ps, "\n"), "if size IN {'0x'} then EndOfDecode") {
                {
                    let (_, ok_1) = reg_diagram.var_bin["size"]
                    if not ok_1 {
                        log::fatalf("size box not found in %s", inst.file)
                    }
                }
                if (reg_diagram.var_bin["size"].hi != 24) or (reg_diagram.var_bin["size"].lo != 22) {
                    log::fatalf("unexpecetd size box in %s", inst.file)
                }
                reg_diagram.fixed_bin |= ((1 << 23) as uint32)
                reg_diagram.mask |= ((1 << 23) as uint32)
            }
        }
    }
}

// processEncoding handles each encoding element of a inst.
function (inst: &InstructionParsed).process_encodings() {
    if not inst.supported() {
        return
    }
    for i in 0..<inst.classes.iclass.length() {
        let iclass = &inst.classes.iclass[i]
        {
            let mutable j = 0
            while j < iclass.encodings.length() {
                let mutable enc = &iclass.encodings[j]
                if not enc.inst_class() {
                    j += 1
                    continue
                }
                enc.alias = inst.type == "alias"
                let (mutable bin, mutable mask) = (iclass.reg_diagram.fixed_bin, iclass.reg_diagram.mask)
                for box in enc.boxes {
                    bin |= inst.box_encoding(box, inst.set_binary)
                    mask |= inst.box_encoding(box, inst.set_mask)
                }
                enc.binary = bin
                enc.mask = mask
                inst.parse_operands(enc)
                inst.arm64_opcode(enc)
                inst.go_opcode(enc)
                inst.template(enc)
                inst.operands_type(enc)
                enc.sort_operands()
                if (inst.title == "REVB, REVH, REVW -- A64") or (inst.title == "SXTB, SXTH, SXTW -- A64") or (inst.title == "UXTB, UXTH, UXTW -- A64") {
                    let imnemonic = enc.operands[0].name
                    if imnemonic[imnemonic.length() - 1] == 'W' {
                        enc.binary |= ((0b11 << 22) as uint32)
                        enc.mask |= ((0b11 << 22) as uint32)
                    }
                }
                enc.parsed = true
                j += 1
            }
        }
    }
}

function (inst: &InstructionParsed).find_explanation(link: string) -> &Explanation {
    for exp in inst.explanations.explanations {
        if exp.symbol.link == link {
            return &exp
        }
    }
    return nil
}

function trim_xml_escape(s: string) -> string {
    return strings::replace_all(strings::replace_all(s, "&lt;", "<"), "&gt;", ">")
}

// key is the fixed symbol, value is its attached symbols (the currently parsed part of the operand)
// and the instruction that contains this fixed symbol.
// This data is just used for debugging.
let mutable all_fixed_symbols_lock: sync::Mutex

let mutable all_fixed_symbols = ({string: {string: &InstructionParsed}})::new()

function (inst: &InstructionParsed).parse_operands(mutable enc: &EncodingParsed) {
    let (mutable asm, mutable opr_asm) = ("", "")
    let (mutable left_curly, mutable left_square) = (0, 0)
    let mutable elems = ([Element])::with_length(0)
    let record_fixed_symbol = function(symbol: string, val: string) {
        all_fixed_symbols_lock.lock()
        {
            let (_, ok) = all_fixed_symbols[symbol]
            if not ok {
                all_fixed_symbols[symbol] = ({string: &InstructionParsed})::new()
            }
        }
        {
            let (_, ok_1) = all_fixed_symbols[symbol][val]
            if ok_1 {
                all_fixed_symbols_lock.unlock()
                return
            }
        }
        all_fixed_symbols[symbol][val] = inst
        all_fixed_symbols_lock.unlock()
    }
    for (m, ta) in enc.asm_template.text_a {
        let mutable val_1 = ta.value
        {
            let link = ta.link
            if link != "" {
                let exp = inst.find_explanation(link)
                if exp == nil {
                    log::fatalf("explanation not found for link %s in %s\n", link, inst.file)
                }
                let mutable explanation: string = ""
                let mutable encodedin: string = ""
                {
                    let tbl_class = exp.definition.table.class
                    if tbl_class != "" {
                        when tbl_class is {
                            "valuetable" => {
                                let mutable heads = ([string])::with_length(0)
                                for entry in exp.definition.table.t_group.t_head.row.entries {
                                    heads = heads.appending(trim_xml_escape(entry.value))
                                }
                                let mutable bodies = ([[string]])::with_length(0)
                                for (i, row) in exp.definition.table.t_group.t_body.row {
                                    bodies = bodies.appending(([string])::with_length(0))
                                    for entry_1 in row.entries {
                                        bodies[i] = bodies[i].appending(entry_1.value)
                                    }
                                }
                                explanation = strings::join(heads, "\t")
                                for body in bodies {
                                    explanation += "\n" + strings::join(body, "\t")
                                }
                                if explanation == "" {
                                    log::fatalf("explanation is empty in %s\n", inst.file)
                                }
                                explanation = trim_xml_escape(exp.definition.intro) + "\n" + explanation
                                encodedin = exp.definition.encodedin
                                if encodedin == "" {
                                    log::fatalf("definition.encodedin is empty in %s\n", inst.file)
                                }
                            }
                            _ => {
                                log::fatalf("unknown table class %s in %s\n", tbl_class, inst.file)
                            }
                        }
                    } else if exp.account.encodedin != "" {
                        explanation = trim_xml_escape(exp.account.intro)
                        if explanation == "" {
                            log::fatalf("account.intro.para is empty in %s\n", inst.file)
                        }
                        encodedin = exp.account.encodedin
                        if encodedin == "" {
                            log::fatalf("account.encodedin is empty in %s\n", inst.file)
                        }
                    }
                }
                val_1 = trim_xml_escape(val_1)
                let mutable elem = Element { encoded_in: encodedin, text_exp: explanation, symbol: val_1 }
                if strings::has_prefix(val_1, "<X") {
                    elem.fixed_scalar_width = 64
                    record_fixed_symbol("X", val_1)
                } else if strings::has_prefix(val_1, "<W") {
                    elem.fixed_scalar_width = 32
                    record_fixed_symbol("W", val_1)
                } else if val_1 == "<mod>" {
                    record_fixed_symbol("mod", val_1)
                    elem.has_mod = true
                } else if strings::has_prefix(val_1, "<P") {
                    record_fixed_symbol("P", val_1)
                    elem.is_p = true
                } else if strings::has_prefix(val_1, "<Z") {
                    record_fixed_symbol("Z", val_1)
                    elem.is_z = true
                }
                elems = elems.appending(elem)
            } else {
                for rule in fixed_elem_rules {
                    let mutable match_cnt = 0
                    if rule.re.match_string(val_1) {
                        if elems.length() == 0 {
                            if (rule.t == FIXED_UXTW) and (inst.title == "UXTB, UXTH, UXTW -- A64") {
                                continue
                            }
                            if (rule.t == FIXED_SXTW) and (inst.title == "SXTB, SXTH, SXTW -- A64") {
                                continue
                            }
                            log::fatalf("fixed arrangement symbol %s without preceding element in %s\n", val_1, inst.file)
                        }
                        if match_cnt != 0 {
                            log::fatalf("fixed arrangement symbol %s with multiple match in %s\n", val_1, inst.file)
                        }
                        match_cnt += 1
                        let mutable last_elem = &elems[elems.length() - 1]
                        when rule.t is {
                            FIXED_ARRANGEMENT => {
                                last_elem.fixed_arng = rule.val
                            }
                            FIXED_LSL => {
                                last_elem.fixed_lsl = rule.val
                            }
                            FIXED_SXTW => {
                                last_elem.fixed_sxtw = true
                            }
                            FIXED_UXTW => {
                                last_elem.fixed_uxtw = true
                            }
                            FIXED_MOD_AMT => {
                                if last_elem.symbol == "<mod>" {
                                    last_elem.fixed_mod_amt = rule.val
                                }
                            }
                        }
                        record_fixed_symbol(rule.val, fmt::sprintf("%s in %s", last_elem.symbol, opr_asm + val_1))
                    }
                }
            }
        }
        asm += val_1
        let append_operand = function() {
            let elems_copy = ([Element])::with_length(elems.length())
            elems_copy.copy_from(elems)
            let opr = Operand { name: opr_asm, elems: elems_copy }
            enc.operands = enc.operands.appending(opr)
            opr_asm = ""
            elems = elems[..<0]
        }
        {
            let mutable n = 0
            while n < val_1.length() {
                let ch = val_1[n]
                when ch is {
                    ',' => {
                        if (left_curly == 0) and (left_square == 0) {
                            n += 1
                            continue
                        }
                    }
                    ' ' => {
                        if (left_curly == 0) and (left_square == 0) {
                            if opr_asm == "" {
                                n += 1
                                continue
                            }
                            append_operand()
                            n += 1
                            continue
                        }
                    }
                    '{' => {
                        left_curly += 1
                    }
                    '[' => {
                        left_square += 1
                    }
                    '}' => {
                        left_curly -= 1
                    }
                    ']' => {
                        left_square -= 1
                    }
                }
                opr_asm += (ch as string)
                n += 1
            }
        }
        if (m == (enc.asm_template.text_a.length() - 1)) and (left_curly == 0) and (left_square == 0) and (opr_asm != "") {
            append_operand()
        }
    }
    if (opr_asm != "") or (elems.length() != 0) {
        log::fatalf("malformed Asmtemplate, oprAsm: %v, elems: %v in %s\n", opr_asm, elems, inst.file)
    }
    enc.asm = asm
}

// template resets the arm64 assembly template of an encoding, to make it cleaner.
function (inst: &InstructionParsed).template(mutable enc: &EncodingParsed) {
    let mutable asm = enc.operands[0].name
    if enc.operands.length() > 1 {
        asm += "  "
        let mutable i = 1
        while i < (enc.operands.length() - 1) {
            asm += enc.operands[i].name + ", "
            i += 1
        }
        asm += enc.operands[i].name
    }
    enc.asm = asm
}

// arm64Opcode sets the arm64 opcode of an encoding.
function (inst: &InstructionParsed).arm64_opcode(mutable enc: &EncodingParsed) {
    if enc.operands.length() == 0 {
        log::fatalf("Miss mnemonic: %v in %s\n", enc, inst.file)
    }
    enc.arm64_op = "A64" + enc.operands[0].name
}

function (enc: &EncodingParsed).class_string() -> string {
    let mutable val = ""
    for d in enc.doc_vars {
        if d.key == "instr-class" {
            val = d.value
            break
        }
    }
    return val
}

function (mutable enc: &EncodingParsed).inst_class() -> boolean {
    let val = enc.class_string()
    when val is {
        "sve" => {
            enc.class = C_SVE
        }
        "sve2" => {
            enc.class = C_SVE2
        }
        _ => {
            return false
        }
    }
    return true
}

function (enc: &EncodingParsed).has_zreg() -> boolean {
    return re_zreg.match_string(enc.asm)
}

function (enc: &EncodingParsed).has_preg() -> boolean {
    return re_preg.match_string(enc.asm)
}

function (enc: &EncodingParsed).go_opcode_prefix(inst: &InstructionParsed) -> string {
    if enc.prefix != "" {
        return enc.prefix
    }
    let mutable prefix = ""
    when enc.class is {
        C_SVE | C_SVE2 => {
            if enc.has_zreg() {
                prefix = "Z"
            } else if enc.has_preg() {
                prefix = "P"
            }
        }
        _ => {
            log::fatalf("unknown instruction class %v in %s\n", enc.class, inst.file)
        }
    }
    return prefix
}

// goOpcode determines the Go opcode representation of an encoding.
function (inst: &InstructionParsed).go_opcode(mutable enc: &EncodingParsed) {
    if enc.operands.length() == 0 {
        log::fatalf("Missing mnemonic: %v in %s\n", enc, inst.file)
    }
    if enc.go_op != "" {
        return
    }
    let (mutable prefix, mutable opcode) = ("A", "")
    prefix += enc.go_opcode_prefix(inst)
    opcode = enc.operands[0].name
    enc.go_op = prefix + opcode
    enc.prefix = prefix
}

// sortOperands reorders the operands of an encoding according to Go assembly syntax.
function (mutable enc: &EncodingParsed).sort_operands() {
    if strings::has_prefix(enc.operands[0].name, "ST") {
        return
    }
    {
        let (mutable i, mutable j) = (1, enc.operands.length() - 1)
        while i < j {
            (enc.operands[i], enc.operands[j]) = (enc.operands[j], enc.operands[i])
            (i, j) = (i + 1, j - 1)
        }
    }
}

function (mutable inst: &InstructionParsed).operand_type(opr: Operand) -> string {
    if opr.typ != "" {
        return opr.typ
    }
    let name = opr.name
    {
        let mutable i = 0
        while i < operand_rules.length() {
            if operand_rules[i].re.match_string(name) {
                return operand_rules[i].class
            }
            i += 1
        }
    }
    inst.parse_error = fmt::sprintf("unrecognized operand type: %s in %s\n", name, inst.file)
    return "AC_NONE"
}

// operandsType classifies all operands of an encoding.
function (inst: &InstructionParsed).operands_type(mutable enc: &EncodingParsed) {
    {
        let mutable i = 1
        while i < enc.operands.length() {
            enc.operands[i].typ = inst.operand_type(enc.operands[i])
            i += 1
        }
    }
}

export function process_xml_files(mutable insts: [&InstructionParsed]) {
    let wg: sync::WaitGroup = sync::WaitGroup {}
    sort::slice(insts, function(i: integer, j: integer) -> boolean {
        if insts[i] == nil {
            return false
        }
        if insts[j] == nil {
            return true
        }
        return insts[i].title < insts[j].title
    })
    for (i_1, inst) in insts {
        if inst == nil {
            insts = insts[..<i_1]
            break
        }
    }
    for inst_1 in insts {
        wg.add(1)
        concurrently { function(inst_2: &InstructionParsed) {
                defer wg.done()
                inst_2.extract_binary()
                inst_2.process_encodings()
            }(inst_1) }
    }
    wg.wait()
    validate(insts)
    debug_info(*debug)
}

// The operand constraints, the value is an example instruction.
let mutable all_op_constraints = ({string: &InstructionParsed})::new()

// The encoding function descriptions with their references to named bit ranges expanded.
// The value is an example instruction.
export let mutable all_encoding_descs = ({string: &InstructionParsed})::new()

// The mapping from encoding function description to encoded-in.
export let mutable encoding_descs_to_encoded_in = ({string: string})::new()

let concated_range_re = regexp::must_compile("\\((.*?) :: (.*?)(?: :: (.*?))?\\)")

let range_index_re = regexp::must_compile("(.*?)\\[(\\d+)\\]")

function (inst: &InstructionParsed).expand_named_bit_ranges(elm: &Element, var_bin: {string: BitRange}) -> string {
    let mutable ranges = ({string: string})::new()
    let mutable text_exp = elm.text_exp
    let (br, mutable ok) = var_bin[elm.encoded_in]
    if not ok {
        {
            let matches = concated_range_re.find_string_submatch(elm.encoded_in)
            if matches.length() > 1 {
                for key in matches[1..] {
                    let (br_1, ok2) = var_bin[key]
                    if ok2 {
                        ranges[key] = fmt::sprintf("[%d:%d)", br_1.lo, br_1.hi)
                    }
                    ok = true
                }
            } else {
                {
                    let matches_1 = range_index_re.find_string_submatch(elm.encoded_in)
                    if matches_1.length() > 2 {
                        let key_1 = matches_1[1]
                        let idx = matches_1[2]
                        let (idx_i, err) = strconv::atoi(idx)
                        if err != nil {
                            log::fatalf("invalid index: %s in %s, available: %v in %s\n", idx, elm.encoded_in, var_bin, inst.file)
                        }
                        let (br_2, ok2_1) = var_bin[key_1]
                        if ok2_1 {
                            ok = true
                            ranges[key_1] = fmt::sprintf("[%d:%d)", br_2.lo + idx_i, br_2.lo + idx_i + 1)
                        }
                    }
                }
            }
        }
    } else {
        ranges[elm.encoded_in] = fmt::sprintf("[%d:%d)", br.lo, br.hi)
    }
    if not ok {
        if (inst.title == "SDOT (4-way, vectors) -- A64") or (inst.title == "UDOT (4-way, vectors) -- A64") {
            ranges["size"] = "[22:23)"
            ok = true
        } else {
            log::printf("unknown bit range: %s in %s, available: %v in %s\n", elm.encoded_in, elm.text_exp, var_bin, inst.file)
        }
    }
    text_exp += "\nbit range mappings:\n"
    let mutable keys = ([string])::with_capacity(ranges.length())
    for k in ranges.keys() {
        keys = keys.appending(k)
    }
    sort::strings(keys)
    for k_1 in keys {
        text_exp += fmt::sprintf("%s: %s\n", k_1, ranges[k_1])
    }
    return text_exp
}

// validate does the following:
// 1. checks if all instruction encodings are unique with regard to this tuple:
//
//	(assembly mnemonic, [operand info])
//
// Note: variable arrangements are not checked, as before we reason about the encoding
// semantics we cannot fully deduplicate them, e.g.:
//
//	SDOT  <Zda>.<T>, <Zn>.<Tb>, <Zm>.<Tb>
//	SDOT  <Zda>.H, <Zn>.B, <Zm>.B
//	SDOT  <Zda>.S, <Zn>.H, <Zm>.H
//
// <T> and <Tb> are specified in the encoding text, that there is a constraint "T = 4*Tb".
// We don't know this fact by looking at the <asmtemplate> solely, without this information
// the first encoding domain entails the rest 2.
// We defer this deduplication to the assembler.
//
// 2. populates the constraints field of each operand.
// 3. bookkeep the encoding function descriptions and operand constraints.
function validate(insts: [&InstructionParsed]) {
    let mutable all_encodings = ({string: [string]})::new()
    for inst in insts {
        for (i, iclass) in inst.classes.iclass {
            for (j, encoding) in iclass.encodings {
                if encoding.parsed == false {
                    continue
                }
                let mutable key = encoding.arm64_op
                for (k, operand) in encoding.operands {
                    key += " " + operand.typ
                    for (l, elem) in operand.elems {
                        let mutable constraints = ([string]) { fmt::sprintf("COP_%s__%d_", operand.typ, l) }
                        if elem.fixed_arng != "" {
                            key += "_(Arng:" + elem.fixed_arng + ")"
                            constraints = constraints.appending("ARNG" + elem.fixed_arng)
                        }
                        if elem.fixed_mod_amt != "" {
                            key += "_(ModAmt:" + elem.fixed_mod_amt + ")"
                            constraints = constraints.appending("MODAMT" + elem.fixed_mod_amt)
                        }
                        if elem.fixed_scalar_width != 0 {
                            key += fmt::sprintf("_(ScalarWidth:%d)", elem.fixed_scalar_width)
                            constraints = constraints.appending(fmt::sprintf("R%d", elem.fixed_scalar_width))
                        }
                        if elem.fixed_lsl != "" {
                            key += "_(LSL:" + elem.fixed_lsl + ")"
                            constraints = constraints.appending("LSL" + elem.fixed_lsl)
                        }
                        if elem.fixed_sxtw {
                            key += "_(SXTW)"
                            constraints = constraints.appending("SXTW")
                        }
                        if elem.fixed_uxtw {
                            key += "_(UXTW)"
                            constraints = constraints.appending("UXTW")
                        }
                        if elem.has_mod {
                            key += "_(mod)"
                        }
                        if elem.is_p {
                            key += "_(P)"
                        }
                        if elem.is_z {
                            key += "_(Z)"
                        }
                        let mutable c_str = "COP_NONE"
                        if constraints.length() > 1 {
                            c_str = strings::join(constraints, "_")
                            all_op_constraints[c_str] = inst
                        }
                        inst.classes.iclass[i].encodings[j].operands[k].constraints = inst.classes.iclass[i].encodings[j].operands[k].constraints.appending(c_str)
                        let text_exp_with_ranges = inst.expand_named_bit_ranges(&elem, iclass.reg_diagram.var_bin)
                        all_encoding_descs[text_exp_with_ranges] = inst
                        {
                            let (existing, ok) = encoding_descs_to_encoded_in[text_exp_with_ranges]
                            if ok and (existing != elem.encoded_in) {
                                log::fatalf("duplicate encoding description for two different encoded-ins: %s for %s and %s in %s\n", text_exp_with_ranges, existing, elem.encoded_in, inst.file)
                            }
                        }
                        encoding_descs_to_encoded_in[text_exp_with_ranges] = elem.encoded_in
                        inst.classes.iclass[i].encodings[j].operands[k].elems[l].text_exp_with_ranges = text_exp_with_ranges
                    }
                    inst.classes.iclass[i].encodings[j].operands[k].resolve_constraints()
                }
                all_encodings[key] = all_encodings[key].appending(encoding.asm)
            }
        }
    }
    let mutable keys = ([string])::with_capacity(all_encodings.length())
    for k_1 in all_encodings.keys() {
        keys = keys.appending(k_1)
    }
    sort::strings(keys)
    for k_2 in keys {
        let v = all_encodings[k_2]
        if v.length() > 1 {
            if strings::has_prefix(k_2, "A64MOV") {
                continue
            }
            if strings::has_prefix(k_2, "A64FMOV") or strings::has_prefix(k_2, "A64COMPACT") {
                continue
            }
            if v.length() == 2 {
                let mutable z2_cnt: integer = 0
                let mutable z4_cnt: integer = 0
                for s in v {
                    if strings::contains(s, "-<Zt2>") or strings::contains(s, "-<Zdn2>") {
                        z2_cnt += 1
                    }
                    if strings::contains(s, "-<Zt4>") or strings::contains(s, "-<Zdn4>") {
                        z4_cnt += 1
                    }
                }
                if (z2_cnt == 1) and (z4_cnt == 1) {
                    continue
                }
            }
            if v.length() == 2 {
                let mutable has_pg_m: boolean = false
                let mutable has_pg_z: boolean = false
                for s_1 in v {
                    if strings::contains(s_1, "/M") {
                        has_pg_m = true
                    }
                    if strings::contains(s_1, "/Z") {
                        has_pg_z = true
                    }
                }
                if has_pg_m and has_pg_z {
                    continue
                }
            }
            sort::strings(v)
            log::printf("%s:\n\t%v\n", k_2, strings::join(v, "\n\t"))
        }
    }
}

// expectedElemCount is the expected number of elements for each
// operand class (AClass in the assembler).
// The comments on the map elems are the GNU mnemonic forms;
// the arrow-bracket enclosed parts are elements.
let expected_elem_count = ({string: integer}) { "AC_ARNG": 2, "AC_PREG": 2, "AC_PREGZM": 2, "AC_ZREG": 2, "AC_ARNGIDX": 3, "AC_ZREGIDX": 3, "AC_PREGIDX": 3, "AC_IMM": 1, "AC_MEMEXT": 6, "AC_MEMOFF": 3, "AC_MEMOFFMULVL": 3, "AC_PREGSEL": 5, "AC_SPZGREG": 2, "AC_VREG": 2, "AC_REGLIST1": 2, "AC_REGLIST2": 4, "AC_REGLIST3": 6, "AC_REGLIST4": 8, "AC_REGLIST_RANGE": 4, "AC_SPECIAL": 1, "AC_PREG_PATTERN": 4, "AC_REG_PATTERN": 4, "AC_ZREG_PATTERN": 4 }

// unresolvedConstraints stores the constraints that are not resolved.
let mutable unresolved_constraints = ({string: struct {}})::new()

let no_op_check = "No-op check, returns true"

// resolveConstraints resolves the constraints for the given operand,
// It understands the logic and expands the constraints to encoding functions
// with proper comments. Resolving constraints is done by replacing the
// constrained element with more elements in place, and adding the constraints
// to the new element's encoding function.
// This function also checks that the operand has the expected number of elements
// after resolving the constraints.
function (mutable op: &Operand).resolve_constraints() {
    let mutable insertion_history = ([integer])::with_length(expected_elem_count[op.typ])
    let insert_elm_at = function(mutable idx: integer, symbol: string, text_exp_with_ranges: string, need_offset: boolean) {
        if need_offset {
            let mutable offset = 0
            for i in 0..<idx + 1 {
                offset += insertion_history[i]
            }
            insertion_history[idx] += 1
            idx += offset
        }
        op.elems = op.elems[..<idx].extend(([Element]) { Element { encoded_in: "nil", text_exp_with_ranges: text_exp_with_ranges, symbol: symbol } }.extend(op.elems[idx..]))
        all_encoding_descs[text_exp_with_ranges] = nil
    }
    for constraint in op.constraints {
        constraint = strings::trim_prefix(constraint, "COP_")
        let parts = strings::split(constraint, "__")
        if parts.length() != 3 {
            if constraint != "NONE" {
                log::printf("Invalid constraint format: %s", constraint)
            }
            continue
        }
        let acl = parts[0]
        let (index, err) = strconv::atoi(parts[1])
        if err != nil {
            log::printf("Invalid constraint format: %s", constraint)
        }
        let constraint_types = strings::split(parts[2], "_")
        for constraint_type in constraint_types {
            when constraint_type is {
                "ARNGB" => {
                    insert_elm_at(index + 1, "B", "Check this is a B arrangement", true)
                }
                "ARNGD" => {
                    insert_elm_at(index + 1, "D", "Check this is a D arrangement", true)
                }
                "ARNGH" => {
                    insert_elm_at(index + 1, "H", "Check this is a H arrangement", true)
                }
                "ARNGQ" => {
                    insert_elm_at(index + 1, "Q", "Check this is a Q arrangement", true)
                }
                "ARNGS" => {
                    insert_elm_at(index + 1, "S", "Check this is a S arrangement", true)
                }
                "R64" => {
                    if acl == "AC_SPZGREG" {
                        insert_elm_at(index, "X", "Check this is a 64-bit scalar register", true)
                    } else {
                        insert_elm_at(index + 1, "nil", no_op_check, true)
                    }
                }
                "R32" => {
                    if acl == "AC_SPZGREG" {
                        insert_elm_at(index, "W", "Check this is a 32-bit scalar register", true)
                    } else {
                        insert_elm_at(index + 1, "nil", no_op_check, true)
                    }
                }
                "LSL1" | "LSL2" | "LSL3" | "LSL4" | "SXTW" | "UXTW" | "MODAMT1" | "MODAMT2" | "MODAMT3" => {
                    if acl == "AC_MEMEXT" {
                        when constraint_type is {
                            "LSL1" | "LSL2" | "LSL3" | "LSL4" => {
                                insert_elm_at(index + 1, "LSL", "Check this is mod and is LSL", true)
                            }
                            "UXTW" => {
                                insert_elm_at(index + 1, "UXTW", "Check this is mod and is UXTW", true)
                            }
                            "SXTW" => {
                                insert_elm_at(index + 1, "SXTW", "Check this is mod and is SXTW", true)
                            }
                        }
                        when constraint_type is {
                            "LSL1" | "MODAMT1" => {
                                insert_elm_at(index + 1, "#1", "Check this is mod amount and is 1", true)
                            }
                            "LSL2" | "MODAMT2" => {
                                insert_elm_at(index + 1, "#2", "Check this is mod amount and is 2", true)
                            }
                            "LSL3" | "MODAMT3" => {
                                insert_elm_at(index + 1, "#3", "Check this is mod amount and is 3", true)
                            }
                            "LSL4" => {
                                insert_elm_at(index + 1, "#4", "Check this is mod amount and is 4", true)
                            }
                        }
                    } else {
                        log::printf("Unknown constraint: %s", constraint)
                    }
                }
                _ => {
                    log::printf("Unknown constraint: %s", constraint)
                }
            }
        }
    }
    {
        let el = expected_elem_count[op.typ]
        if op.elems.length() != el {
            let mutable resolved = false
            when op.name is {
                "#0.0" => {
                    if (el == 1) and (op.elems.length() == 0) {
                        op.elems = ([Element])::with_capacity(1)
                        insert_elm_at(0, "#0.0", "Check this is immediate 0.0", false)
                        resolved = true
                    }
                }
                "#<imm>{, <shift>}" => {
                    if (el == 1) and (op.elems.length() == 2) {
                        insert_elm_at(0, "#<imm>{, <shift>}", op.elems[0].text_exp_with_ranges + "\n" + op.elems[1].text_exp_with_ranges, false)
                        op.elems = op.elems[..<1]
                        resolved = true
                    }
                }
                "<Pd>" | "<Pg>" | "<Pn>" | "<PNg>" | "<Pt>" | "<Pv>" | "<Zd>" | "<Zm>" | "<Zn>" | "<Zt>" => {
                    if (el == 2) and (op.elems.length() == 1) {
                        insert_elm_at(1, "nil", no_op_check, false)
                        resolved = true
                    }
                }
                "<Dd>" => {
                    if (el == 2) and (op.elems.length() == 1) {
                        insert_elm_at(0, "nil", "Check this SIMD vector register is of width 64-bit.", false)
                        resolved = true
                    }
                }
                "<PNg>/Z" | "<Pg>/Z" => {
                    if (el == 2) and (op.elems.length() == 1) {
                        insert_elm_at(1, "Z", "Check this is a zeroing predication", false)
                        resolved = true
                    }
                }
                "<Pg>/M" | "<Pv>/M" => {
                    if (el == 2) and (op.elems.length() == 1) {
                        insert_elm_at(1, "M", "Check this is a merging predication", false)
                        resolved = true
                    }
                }
                "<PNn>[<imm>]" => {
                    if (el == 3) and (op.elems.length() == 2) {
                        insert_elm_at(1, "nil", no_op_check, false)
                        resolved = true
                    }
                }
                "<Pd>.<T>{, <pattern>}" => {
                    if (el == 4) and (op.elems.length() == 3) {
                        insert_elm_at(3, "nil", no_op_check, false)
                        resolved = true
                    }
                }
                "<Zd>{[<imm>]}" | "<Zm>[<index>]" | "<Zn>{[<imm>]}" => {
                    if (el == 3) and (op.elems.length() == 2) {
                        insert_elm_at(1, "nil", no_op_check, false)
                        resolved = true
                    }
                }
                "[<Xn|SP>, <Xm>]" | "[<Xn|SP>, <Zm>.D]" | "[<Xn|SP>{, <Xm>}]" | "[<Zn>.D{, <Xm>}]" | "[<Zn>.S{, <Xm>}]" => {
                    if (el == 6) and (op.elems.length() == 4) {
                        insert_elm_at(4, "nil", "Check that there is no modifier (UXTW, SXTW, LSL)", false)
                        insert_elm_at(5, "nil", "Check that there is no modifier amount", false)
                        resolved = true
                    }
                }
                "[<Xn|SP>, <Zm>.S, <mod>]" | "[<Xn|SP>, <Zm>.D, <mod>]" => {
                    if (el == 6) and (op.elems.length() == 5) {
                        insert_elm_at(5, "nil", "Check that there is no modifier amount", false)
                        resolved = true
                    }
                }
            }
            if not resolved {
                unresolved_constraints[fmt::sprintf("Operand %s has %d elements, expected %d", op.name, op.elems.length(), expected_elem_count[op.typ])] = struct {} {}
            }
        }
    }
}

let no_op_width_desc_interpreter = function(mutable enc: EncodingParsed, non_sve_indices: [integer]) -> [EncodingParsed] {
    for idx_1 in non_sve_indices {
        enc.operands[idx_1].elems[0].text_exp_with_ranges = no_op_check
    }
    return ([EncodingParsed]) { enc }
}

let width_desc_interpreters = ({string: (enc: EncodingParsed, non_sve_indices: [integer]) -> [EncodingParsed]}) { "No-op check, returns true": no_op_width_desc_interpreter, "\n\tIs a width specifier,\n\tsize    <V>\n\t00      B\n\t01      H\n\t10      S\n\t11      D\n\tbit range mappings:\n\tsize: [22:24)": function(enc_1: EncodingParsed, non_sve_indices_1: [integer]) -> [EncodingParsed] {
    let mutable encs = ([EncodingParsed])::with_length(0)
    for (i_1, suffix) in ([string]) { "B", "H", "S", "D" } {
        let mutable new_enc = enc_1
        new_enc.binary |= (i_1 as uint32) << 22
        (new_enc.split_lo, new_enc.split_hi, new_enc.split_values) = (22, 24, ([uint32]) { (i_1 as uint32) })
        new_enc.go_op = enc_1.go_op + suffix
        for idx_2 in non_sve_indices_1 {
            new_enc.operands[idx_2].elems[0].text_exp_with_ranges = no_op_check
        }
        encs = encs.appending(new_enc)
    }
    return encs
}, "\n\tIs a width specifier,\n\tsize    <R>\n\t00      W\n\t01      W\n\t10      W\n\t11      X\n\tbit range mappings:\n\tsize: [22:24)": function(enc_2: EncodingParsed, non_sve_indices_2: [integer]) -> [EncodingParsed] {
    let mutable encs_1 = ([EncodingParsed])::with_length(0)
    for (i_2, suffix_1) in ([string]) { "W", "" } {
        let mutable new_enc_1 = enc_2
        new_enc_1.binary |= ((i_2 * 3) as uint32) << 22
        (new_enc_1.split_lo, new_enc_1.split_hi) = (22, 24)
        if i_2 == 0 {
            new_enc_1.split_values = ([uint32]) { 0, 1, 2 }
        } else {
            new_enc_1.split_values = ([uint32]) { 3 }
        }
        new_enc_1.go_op = enc_2.go_op + suffix_1
        for idx_3 in non_sve_indices_2 {
            new_enc_1.operands[idx_3].elems[0].text_exp_with_ranges = no_op_check
        }
        encs_1 = encs_1.appending(new_enc_1)
    }
    return encs_1
}, "\n\tIs a width specifier,\n\tsz      <R>\n\t0       W\n\t1       X\n\tbit range mappings:\n\tsz: [22:23)": function(enc_3: EncodingParsed, non_sve_indices_3: [integer]) -> [EncodingParsed] {
    let mutable encs_2 = ([EncodingParsed])::with_length(0)
    for (i_3, suffix_2) in ([string]) { "W", "" } {
        let mutable new_enc_2 = enc_3
        new_enc_2.binary |= (i_3 as uint32) << 22
        (new_enc_2.split_lo, new_enc_2.split_hi, new_enc_2.split_values) = (22, 23, ([uint32]) { (i_3 as uint32) })
        new_enc_2.go_op = enc_3.go_op + suffix_2
        for idx_4 in non_sve_indices_3 {
            new_enc_2.operands[idx_4].elems[0].text_exp_with_ranges = no_op_check
        }
        encs_2 = encs_2.appending(new_enc_2)
    }
    return encs_2
}, "\n\tIs a width specifier,\n\tsize    <V>\n\t00      RESERVED\n\t01      H\n\t10      S\n\t11      D\n\tbit range mappings:\n\tsize: [22:24)": function(enc_4: EncodingParsed, non_sve_indices_4: [integer]) -> [EncodingParsed] {
    let mutable encs_3 = ([EncodingParsed])::with_length(0)
    for (i_4, suffix_3) in ([string]) { "H", "S", "D" } {
        let mutable new_enc_3 = enc_4
        new_enc_3.binary |= ((i_4 + 1) as uint32) << 22
        (new_enc_3.split_lo, new_enc_3.split_hi, new_enc_3.split_values) = (22, 24, ([uint32]) { ((i_4 + 1) as uint32) })
        new_enc_3.go_op = enc_4.go_op + suffix_3
        for idx_5 in non_sve_indices_4 {
            new_enc_3.operands[idx_5].elems[0].text_exp_with_ranges = no_op_check
        }
        encs_3 = encs_3.appending(new_enc_3)
    }
    return encs_3
}, "Check this SIMD vector register is of width 64-bit.": function(mutable enc_5: EncodingParsed, non_sve_indices_5: [integer]) -> [EncodingParsed] {
    enc_5.go_op = enc_5.go_op + "D"
    for idx_6 in non_sve_indices_5 {
        enc_5.operands[idx_6].elems[0].text_exp_with_ranges = no_op_check
    }
    return ([EncodingParsed]) { enc_5 }
}, "\n\tIs a width specifier,\n\tsf      <R>\n\t0       W\n\t1       X\n\tbit range mappings:\n\tsf: [12:13)": function(enc_6: EncodingParsed, non_sve_indices_6: [integer]) -> [EncodingParsed] {
    let mutable encs_4 = ([EncodingParsed])::with_length(0)
    for (i_5, suffix_4) in ([string]) { "W", "" } {
        let mutable new_enc_4 = enc_6
        new_enc_4.binary |= (i_5 as uint32) << 12
        (new_enc_4.split_lo, new_enc_4.split_hi, new_enc_4.split_values) = (12, 13, ([uint32]) { (i_5 as uint32) })
        new_enc_4.go_op = enc_6.go_op + suffix_4
        for idx_7 in non_sve_indices_6 {
            new_enc_4.operands[idx_7].elems[0].text_exp_with_ranges = no_op_check
        }
        encs_4 = encs_4.appending(new_enc_4)
    }
    return encs_4
}, "Check this is a 64-bit scalar register": no_op_width_desc_interpreter, "Check this is a 32-bit scalar register": function(mutable enc_7: EncodingParsed, non_sve_indices_7: [integer]) -> [EncodingParsed] {
    enc_7.go_op = enc_7.go_op + "W"
    for idx_8 in non_sve_indices_7 {
        enc_7.operands[idx_8].elems[0].text_exp_with_ranges = no_op_check
    }
    return ([EncodingParsed]) { enc_7 }
} }

// cloneOperands returns a copy of ops with its own Elems.
function clone_operands(ops: [Operand]) -> [Operand] {
    let mutable out = ([Operand])::with_length(ops.length())
    for (i, op) in ops {
        op.elems = (nil as [Element]).extend(op.elems)
        out[i] = op
    }
    return out
}

// SplitInstByRegWidth splits an instruction encoding into multiple instruction
// encodings based on the register width. This takes an instruction encoding that's
// already validated and returns a list of instruction encodings that are split by
// register width. The expected instruction encoding should only contain one elem of
// type AC_SPZGREG, AC_VREG, and the first element is a width specifier.
// The width specifier needs to be understood by this function.
export function split_inst_by_reg_width(mutable enc: EncodingParsed) -> [EncodingParsed] {
    let mutable width_desc = ([string])::with_length(0)
    let mutable non_sve_indices = ([integer])::with_length(0)
    for (i, op) in enc.operands {
        if (op.typ == "AC_SPZGREG") or (op.typ == "AC_VREG") {
            width_desc = width_desc.appending(op.elems[0].text_exp_with_ranges)
            non_sve_indices = non_sve_indices.appending(i)
        }
    }
    if width_desc.length() == 0 {
        return ([EncodingParsed]) { enc }
    }
    if width_desc.length() > 1 {
        when enc.name is {
            "addpl_r_ri_" | "addvl_r_ri_" => {
                return ([EncodingParsed]) { enc }
            }
            "clasta_v_p_z_" | "clasta_r_p_z_" | "clastb_v_p_z_" | "clastb_r_p_z_" | "ctermeq_rr_" | "ctermne_rr_" | "fadda_v_p_z_" | "index_z_rr_" => {
            }
            "sqdecp_r_p_r_sx" | "sqincp_r_p_r_sx" => {
            }
            _ => {
                if not strings::has_prefix(enc.name, "while") {
                    log::printf("Warning: instruction %s has %d width descriptors", enc.name, width_desc.length())
                    return ([EncodingParsed]) { enc }
                }
            }
        }
    }
    enc.operands = clone_operands(enc.operands)
    for known_wd in width_desc_interpreters.keys() {
        if strings::join(strings::fields(width_desc[0]), " ") == strings::join(strings::fields(known_wd), " ") {
            return width_desc_interpreters[known_wd](enc, non_sve_indices)
        }
    }
    log::printf("Warning: unknown width descriptor: %s", width_desc[0])
    return ([EncodingParsed]) { enc }
}

// debugInfo prints all fixed symbols, operand constraints and encoding function descriptions
// in deterministic order.
function debug_info(debug_1: integer) {
    log::printf("len(allFixedSymbols) = %v\n", all_fixed_symbols.length())
    if debug_1 > 0 {
        let mutable keys = ([string])::with_capacity(all_fixed_symbols.length())
        for k in all_fixed_symbols.keys() {
            keys = keys.appending(k)
        }
        sort::strings(keys)
        for k_1 in keys {
            fmt::printf("%s:\n", k_1)
            for v2 in all_fixed_symbols[k_1].keys() {
                fmt::printf("\t%s\n", v2)
                if debug_1 > 1 {
                    fmt::printf("Example Inst at %s\n", all_fixed_symbols[k_1][v2].file)
                }
            }
        }
    }
    log::printf("len(allOpConstraints) = %v\n", all_op_constraints.length())
    if debug_1 > 0 {
        let mutable keys_1 = ([string])::with_capacity(all_op_constraints.length())
        for k_2 in all_op_constraints.keys() {
            keys_1 = keys_1.appending(k_2)
        }
        sort::strings(keys_1)
        for k_3 in keys_1 {
            fmt::printf("%s\n", k_3)
            if debug_1 > 1 {
                fmt::printf("Example Inst at %s\n", all_op_constraints[k_3].file)
            }
        }
    }
    log::printf("len(AllEncodingDescs) = %v\n", all_encoding_descs.length())
    if debug_1 > 0 {
        let mutable keys_2 = ([string])::with_capacity(all_encoding_descs.length())
        for k_4 in all_encoding_descs.keys() {
            keys_2 = keys_2.appending(k_4)
        }
        sort::strings(keys_2)
        for k_5 in keys_2 {
            fmt::printf("%s\n", k_5)
            if debug_1 > 1 {
                fmt::printf("Example Inst at %s\n", all_encoding_descs[k_5].file)
            }
        }
    }
    let mutable keys_3 = ([string])::with_capacity(unresolved_constraints.length())
    for k_6 in unresolved_constraints.keys() {
        keys_3 = keys_3.appending(k_6)
    }
    sort::strings(keys_3)
    for k_7 in keys_3 {
        log::printf("%s\n", k_7)
    }
}
