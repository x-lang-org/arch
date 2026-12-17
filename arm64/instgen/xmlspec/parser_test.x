// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module xmlspec

import flag
import regexp
import strings
import testing

let remote_data = flag::bool_val("remote", false, "use remote data")

function get_data(t: &testing::T) -> [&InstructionParsed] {
    if *remote_data {
        let (xml_dir, err) = get_arm64_xml_spec(t.temp_dir(), EXPECTED_URL, EXPECTED_VERSION)
        if err != nil {
            t.fatalf("GetArm64XMLSpec failed: %v", err)
        }
        return parse_xml_files(xml_dir)
    }
    return parse_xml_files("testdata")
}

export function test_parse_xml_files(t: &testing::T) {
    let insts = get_data(t)
    t.logf("Number of instructions: %d\n", insts.length())
}

// SplitInstByRegWidth must leave its argument alone, so that a second call on
// the same encoding splits it the same way as the first.
export function test_split_inst_by_reg_width_keeps_input(t: &testing::T) {
    for key in width_desc_interpreters.keys() {
        let enc = EncodingParsed { go_op: "AX", operands: ([Operand]) { Operand { name: "<V>", typ: "AC_VREG", elems: ([Element]) { Element { text_exp_with_ranges: key } } } } }
        let first = split_inst_by_reg_width(enc)
        {
            let got = enc.operands[0].elems[0].text_exp_with_ranges
            if got != key {
                t.errorf("%q: the call replaced the input's width specifier with %q", key, got)
            }
        }
        let second = split_inst_by_reg_width(enc)
        if first.length() != second.length() {
            t.errorf("%q: first call returned %d encodings, second %d", key, first.length(), second.length())
            continue
        }
        for i in 0..<first.length() {
            if (first[i].go_op != second[i].go_op) or (first[i].binary != second[i].binary) {
                t.errorf("%q: result %d is %s %#x on the first call, %s %#x on the second", key, i, first[i].go_op, first[i].binary, second[i].go_op, second[i].binary)
            }
        }
    }
}

export function test_process_xml_files(t: &testing::T) {
    let insts = get_data(t)
    process_xml_files(insts)
    let special_insts = ({string: boolean}) { "HISTSEG -- A64": true, "REVB, REVH, REVW -- A64": true, "SXTB, SXTH, SXTW -- A64": true, "URECPE -- A64": true, "URSQRTE -- A64": true, "UXTB, UXTH, UXTW -- A64": true }
    label 'outer:
    for inst in insts {
        if inst == nil {
            continue
        }
        if special_insts[inst.title] {
            continue
        }
        let mutable is_alias = false
        for doc in inst.doc_vars {
            if doc.key == "alias_mnemonic" {
                is_alias = true
                break
            }
        }
        if is_alias {
            continue
        }
        for iclass in inst.classes.iclass {
            if not iclass.reg_diagram.parsed {
                continue
            }
            for encoding in iclass.encodings {
                if not encoding.parsed {
                    continue 'outer
                }
            }
            let mutable encoded_boxes = ({string: boolean})::new()
            for encoding_1 in iclass.encodings {
                if encoding_1.alias {
                    continue
                }
                for operand in encoding_1.operands {
                    for elem in operand.elems {
                        let encoded_in = elem.encoded_in
                        encoded_boxes[encoded_in] = true
                        if strings::contains(encoded_in, ":") {
                            let re = regexp::must_compile("\\((.*?) :: (.*?)( :: (.*?))?\\)")
                            let matches = re.find_string_submatch(encoded_in)
                            if matches.length() == 3 {
                                encoded_boxes[matches[1]] = true
                                encoded_boxes[matches[2]] = true
                            } else if matches.length() == 5 {
                                encoded_boxes[matches[1]] = true
                                encoded_boxes[matches[2]] = true
                                encoded_boxes[matches[4]] = true
                            }
                        }
                        if strings::contains(encoded_in, "[") {
                            let re_1 = regexp::must_compile("(.*)\\[.*?\\]")
                            let matches_1 = re_1.find_string_submatch(encoded_in)
                            if matches_1.length() == 2 {
                                encoded_boxes[matches_1[1]] = true
                            }
                        }
                    }
                }
            }
            for name in iclass.reg_diagram.var_bin.keys() {
                if not encoded_boxes[name] {
                    t.errorf("Box %s not encoded in %s", name, inst.file)
                }
            }
        }
    }
}

// TestEncodingMaskCoversBinary checks that every bit set in an encoding's
// Binary is in its mask, so that word&mask == Binary can hold.
export function test_encoding_mask_covers_binary(t: &testing::T) {
    let insts = get_data(t)
    process_xml_files(insts)
    for inst in insts {
        if inst == nil {
            continue
        }
        for iclass in inst.classes.iclass {
            for enc in iclass.encodings {
                if not enc.parsed {
                    continue
                }
                {
                    let extra = enc.binary & ~(enc.mask as uint32)
                    if extra != 0 {
                        t.errorf("%s: %s: Binary %#08x has fixed bits %#08x outside mask %#08x", inst.file, enc.go_op, enc.binary, extra, enc.mask)
                    }
                }
            }
        }
    }
}

// TestSizeFromPseudocode checks the size field that extractBinary fixes, as the
// decode pseudocode says, where the diagram leaves it variable: URECPE and
// URSQRTE by title, the UDIV family by its pseudocode. The mask must hold every
// bit that is fixed, 0 or 1: URECPE needs size = 0b10, so a mask of bit 23 alone
// would also match 0b11.
export function test_size_from_pseudocode(t: &testing::T) {
    for tt in ([struct { title: string, ps: string, mask: uint32, value: uint32 }]) { struct { title: string, ps: string, mask: uint32, value: uint32 } { title: "URECPE -- A64", ps: "if size != '10' then EndOfDecode(); end;", mask: 0b11, value: 0b10 }, struct { title: string, ps: string, mask: uint32, value: uint32 } { title: "URSQRTE -- A64", ps: "if size != '10' then EndOfDecode(); end;", mask: 0b11, value: 0b10 }, struct { title: string, ps: string, mask: uint32, value: uint32 } { title: "UDIV -- A64", ps: "if size IN {'0x'} then EndOfDecode(); end;", mask: 0b10, value: 0b10 } } {
        let mutable inst = &InstructionParsed {}
        inst.title = tt.title
        inst.doc_vars = ([DocVar]) { DocVar { key: "instr-class", value: "sve" } }
        inst.classes.iclass = ([Iclass]) { Iclass { reg_diagram: RegDiagramParsed { RegDiagram: RegDiagram { boxes: ([Box]) { Box { hi_bit: "23", name: "size", cs: ([C]) { C { col_span: "2" } } } } } }, ps_section: ([PsSection]) { PsSection { ps: ([Ps]) { Ps { ps_text: ([string]) { tt.ps } } } } } } }
        inst.extract_binary()
        let rd = &inst.classes.iclass[0].reg_diagram
        {
            let (mask, value) = ((rd.mask >> 22) & 3, (rd.fixed_bin >> 22) & 3)
            if (mask != tt.mask) or (value != tt.value) {
                t.errorf("%s: size has mask %#b and value %#b, want %#b and %#b", tt.title, mask, value, tt.mask, tt.value)
            }
        }
    }
}
