// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module xeddata

import bytes
import encoding.json
import fmt
import io
import io.ioutil
import path
import reflect
import strings
import testing

// Small database to generate state/xtype/width input files and validate parse results.
//
// Tests should use only those symbols that are defined inside test maps.
// For example, if {"foo"=>"bar"} element is not in statesMap, tests
// can't expect that "foo" get's replaced by "bar".
let states_map = ({string: string}) { "not64": "MODE!=2", "mode64": "MODE=2", "mode32": "MODE=1", "mode16": "MODE=0", "rexw_prefix": "REXW=1 SKIP_OSZ=1", "norexw_prefix": "REXW=0 SKIP_OSZ=1", "W1": "REXW=1 SKIP_OSZ=1", "W0": "REXW=0 SKIP_OSZ=1", "VV1": "VEXVALID=1", "V66": "VEX_PREFIX=1", "VF2": "VEX_PREFIX=2", "VF3": "VEX_PREFIX=3", "V0F": "MAP=1", "V0F38": "MAP=2", "V0F3A": "MAP=3", "VL128": "VL=0", "VL256": "VL=1" }
let xtypes_map = ({string: &Xtype}) { "int": &Xtype { name: "int", base_type: "INT", size: "0" }, "i8": &Xtype { name: "i8", base_type: "INT", size: "8" }, "i64": &Xtype { name: "i64", base_type: "INT", size: "64" }, "i32": &Xtype { name: "i32", base_type: "INT", size: "32" }, "u8": &Xtype { name: "u8", base_type: "UINT", size: "8" }, "f32": &Xtype { name: "f32", base_type: "SIGNLE", size: "32" }, "f64": &Xtype { name: "f64", base_type: "DOUBLE", size: "64" }, "var": &Xtype { name: "var", base_type: "VARIABLE", size: "0" } }
let widths_map = ({string: &Width}) { "q": &Width { xtype: "i64", sizes: ([string; 3]) { "8", "8", "8" } }, "z": &Width { xtype: "int", sizes: ([string; 3]) { "2", "4", "4" } }, "b": &Width { xtype: "u8", sizes: ([string; 3]) { "1", "1", "1" } }, "d": &Width { xtype: "i32", sizes: ([string; 3]) { "4", "4", "4" } }, "ps": &Width { xtype: "f32", sizes: ([string; 3]) { "16", "16", "16" } }, "dq": &Width { xtype: "i32", sizes: ([string; 3]) { "16", "16", "16" } }, "i32": &Width { xtype: "i32", sizes: ([string; 3]) { "4", "4", "4" } }, "i64": &Width { xtype: "i64", sizes: ([string; 3]) { "8", "8", "8" } }, "vv": &Width { xtype: "var", sizes: ([string; 3]) { "0", "0", "0" } }, "mskw": &Width { xtype: "i1", sizes: ([string; 3]) { "64bits", "64bits", "64bits" } }, "zf32": &Width { xtype: "f32", sizes: ([string; 3]) { "512bits", "512bits", "512bits" } }, "zf64": &Width { xtype: "f64", sizes: ([string; 3]) { "512bits", "512bits", "512bits" } }, "mem80real": &Width { xtype: "f80", sizes: ([string; 3]) { "10", "10", "10" } }, "mfpxenv": &Width { xtype: "struct", sizes: ([string; 3]) { "512", "512", "512" } } }
let extra_widths_map = ({string: string}) { "AGEN": "pseudo", "XED_REG_EAX": "d", "GPR32_R()": "d" }

// newStatesSource returns a reader that mocks "all-state.txt" file.
// Input content is generated based on statesMap.
function new_states_source() -> io::Reader {
    let buf: bytes::Buffer = bytes::Buffer {}
    let mutable i = 0
    for (k, v) in states_map {
        buf.write_string("# Line comment\n")
        buf.write_string("#\n\n\n")
        fmt::fprintf(&buf, "\t%-20s%s", k, v)
        if (i % 3) == 0 {
            buf.write_string("\t# Trailing comment")
        }
        buf.write_byte('\n')
        i += 1
    }
    return &buf
}

// newWidthsSource returns a reader that mocks "all-widths.txt" file.
// Input content is generated based on widthsMap.
function new_widths_source() -> io::Reader {
    let buf: bytes::Buffer = bytes::Buffer {}
    let mutable i = 0
    for (name, width) in widths_map {
        buf.write_string("# Line comment\n")
        buf.write_string("#\n\n\n")
        let eq_sizes = (width.sizes[0] == width.sizes[1]) and (width.sizes[0] == width.sizes[2])
        if ((i % 2) == 0) and eq_sizes {
            fmt::fprintf(&buf, "\t%-16s%-12s%-8s", name, width.xtype, width.sizes[0])
        } else {
            fmt::fprintf(&buf, "\t%-16s%-12s%-8s%-8s%-8s", name, width.xtype, width.sizes[0], width.sizes[1], width.sizes[2])
        }
        if (i % 3) == 0 {
            buf.write_string("\t# Trailing comment")
        }
        buf.write_byte('\n')
        i += 1
    }
    return &buf
}

function new_extra_widths_source() -> io::Reader {
    let buf: bytes::Buffer = bytes::Buffer {}
    for (name, width) in extra_widths_map {
        buf.write_string("# Line comment\n")
        buf.write_string("#\n\n\n")
        {
            let (reg, ok) = strings::cut_prefix(name, "XED_REG_")
            if ok {
                fmt::fprintf(&buf, "reg %s %s\n", reg, width)
            } else {
                {
                    let (nt, ok_1) = strings::cut_suffix(name, "()")
                    if ok_1 {
                        fmt::fprintf(&buf, "nt %s %s\n", nt, width)
                    } else {
                        fmt::fprintf(&buf, "imm_const %s %s\n", name, width)
                    }
                }
            }
        }
    }
    return &buf
}

// newXtypesSource returns a reader that mocks "all-element-types.txt" file.
// Input content is generated based on xtypesMap.
function new_xtypes_source() -> io::Reader {
    let buf: bytes::Buffer = bytes::Buffer {}
    let mutable i = 0
    for v in xtypes_map.values() {
        buf.write_string("# Line comment\n")
        buf.write_string("#\n\n\n")
        fmt::fprintf(&buf, "\t%s %s %s", v.name, v.base_type, v.size)
        if (i % 3) == 0 {
            buf.write_string("\t# Trailing comment")
        }
        buf.write_byte('\n')
        i += 1
    }
    return &buf
}

function new_test_database(t: &testing::T) -> &Database {
    let mutable db: Database = Database {}
    let mutable err = db.load_states(new_states_source())
    if err != nil {
        t.fatal(err)
    }
    err = db.load_widths(new_widths_source())
    if err != nil {
        t.fatal(err)
    }
    (db.extra_widths, err) = parse_extra_widths(new_extra_widths_source())
    if err != nil {
        t.fatal(err)
    }
    err = db.load_xtypes(new_xtypes_source())
    if err != nil {
        t.fatal(err)
    }
    return &db
}

export function test_contains_word(t: &testing::T) {
    let tests = ([struct { attrs: string, attr_name: string, output: boolean }]) { struct { attrs: string, attr_name: string, output: boolean } { attrs: "ATT1", attr_name: "ATT1", output: true }, struct { attrs: string, attr_name: string, output: boolean } { attrs: " ATT1", attr_name: "ATT1", output: true }, struct { attrs: string, attr_name: string, output: boolean } { attrs: "ATT1 ", attr_name: "ATT1", output: true }, struct { attrs: string, attr_name: string, output: boolean } { attrs: " ATT1 ", attr_name: "ATT1", output: true }, struct { attrs: string, attr_name: string, output: boolean } { attrs: "ATT1 ATT2 ATT3", attr_name: "ATT1", output: true }, struct { attrs: string, attr_name: string, output: boolean } { attrs: "ATT1 ATT2 ATT3", attr_name: "ATT2", output: true }, struct { attrs: string, attr_name: string, output: boolean } { attrs: "ATT1 ATT2 ATT3", attr_name: "ATT2", output: true }, struct { attrs: string, attr_name: string, output: boolean } { attrs: "ATT1 ATT2 ATT3", attr_name: "ATT4", output: false }, struct { attrs: string, attr_name: string, output: boolean } { attrs: "ATT1ATT1", attr_name: "ATT1", output: false }, struct { attrs: string, attr_name: string, output: boolean } { attrs: ".ATT1", attr_name: "ATT1", output: false }, struct { attrs: string, attr_name: string, output: boolean } { attrs: ".ATT1.", attr_name: "ATT1", output: false }, struct { attrs: string, attr_name: string, output: boolean } { attrs: "ATT1.", attr_name: "ATT1", output: false }, struct { attrs: string, attr_name: string, output: boolean } { attrs: "", attr_name: "ATT1", output: false }, struct { attrs: string, attr_name: string, output: boolean } { attrs: "AT", attr_name: "ATT1", output: false }, struct { attrs: string, attr_name: string, output: boolean } { attrs: "ATT 1", attr_name: "ATT1", output: false }, struct { attrs: string, attr_name: string, output: boolean } { attrs: " ATT1 ", attr_name: "TT", output: false }, struct { attrs: string, attr_name: string, output: boolean } { attrs: " ATT1 ", attr_name: "T1", output: false }, struct { attrs: string, attr_name: string, output: boolean } { attrs: " ATT1 ", attr_name: "AT", output: false } }
    for test in tests {
        let output = contains_word(test.attrs, test.attr_name)
        if output != test.output {
            t.errorf("containsWord(%q, %q)):\nhave: %v\nwant: %v", test.attrs, test.attr_name, output, test.output)
        }
    }
}

export function test_parse_widths(t: &testing::T) {
    let (have, err) = parse_widths(new_widths_source())
    if err != nil {
        t.fatal(err)
    }
    for k in widths_map.keys() {
        if have[k] == nil {
            t.fatalf("missing key %s", k)
        }
        if *have[k] != *widths_map[k] {
            t.fatalf("key %s:\nhave: %#v\nwant: %#v", k, have[k], widths_map[k])
        }
    }
    if not reflect::deep_equal(have, widths_map) {
        t.errorf("widths output mismatch:\nhave: %#v\nwant: %#v", have, widths_map)
    }
}

export function test_parse_states(t: &testing::T) {
    let (have, err) = parse_states(new_states_source())
    if err != nil {
        t.fatal(err)
    }
    let want = states_map
    if not reflect::deep_equal(have, want) {
        t.errorf("states output mismatch:\nhave: %v\nwant: %v", have, want)
    }
}

export function test_parse_xtypes(t: &testing::T) {
    let (have, err) = parse_xtypes(new_xtypes_source())
    if err != nil {
        t.fatal(err)
    }
    for k in xtypes_map.keys() {
        if have[k] == nil {
            t.fatalf("missing key %s", k)
        }
        if *have[k] != *xtypes_map[k] {
            t.fatalf("key %s:\nhave: %#v\nwant: %#v", k, have[k], xtypes_map[k])
        }
    }
    if not reflect::deep_equal(have, xtypes_map) {
        t.fatalf("xtype maps are not equal")
    }
}

export function test_new_operand(t: &testing::T) {
    let tests = ([struct { input: string, op: Operand }]) { struct { input: string, op: Operand } { input: "REG0=XMM_R():r", op: Operand { name: "REG0=XMM_R()", action: "r" } }, struct { input: string, op: Operand } { input: "REG0=XMM_R:w", op: Operand { name: "REG0=XMM_R", action: "w" } }, struct { input: string, op: Operand } { input: "MEM0:rw:q", op: Operand { name: "MEM0", action: "rw", width: "q", xtype: "i64" } }, struct { input: string, op: Operand } { input: "REG0=XMM_R():rcw:ps:f32", op: Operand { name: "REG0=XMM_R()", action: "rcw", width: "ps", xtype: "f32" } }, struct { input: string, op: Operand } { input: "IMM0:r:z", op: Operand { name: "IMM0", action: "r", width: "z", xtype: "int" } }, struct { input: string, op: Operand } { input: "IMM1:cw:b:i8", op: Operand { name: "IMM1", action: "cw", width: "b", xtype: "i8" } }, struct { input: string, op: Operand } { input: "AGEN:r", op: Operand { name: "AGEN", action: "r", width: "pseudo" } }, struct { input: string, op: Operand } { input: "REG0=XED_REG_EAX:r", op: Operand { name: "REG0=XED_REG_EAX", action: "r", width: "d", xtype: "i32" } }, struct { input: string, op: Operand } { input: "REG0=GPR32_R():r", op: Operand { name: "REG0=GPR32_R()", action: "r", width: "d", xtype: "i32" } }, struct { input: string, op: Operand } { input: "REG2:r:EXPL", op: Operand { name: "REG2", action: "r", visibility: VIS_EXPLICIT } }, struct { input: string, op: Operand } { input: "MEM1:w:d:IMPL", op: Operand { name: "MEM1", action: "w", width: "d", xtype: "i32", visibility: VIS_IMPLICIT } }, struct { input: string, op: Operand } { input: "MEM1:w:IMPL:d", op: Operand { name: "MEM1", action: "w", width: "d", xtype: "i32", visibility: VIS_IMPLICIT } }, struct { input: string, op: Operand } { input: "MEM1:w:d:SUPP:f32", op: Operand { name: "MEM1", action: "w", width: "d", visibility: VIS_SUPPRESSED, xtype: "f32" } }, struct { input: string, op: Operand } { input: "MEM1:w:SUPP:d:f32", op: Operand { name: "MEM1", action: "w", width: "d", visibility: VIS_SUPPRESSED, xtype: "f32" } }, struct { input: string, op: Operand } { input: "REG0=XMM_R():w:dq:i64", op: Operand { name: "REG0=XMM_R()", action: "w", width: "dq", xtype: "i64" } }, struct { input: string, op: Operand } { input: "REG1=MASK1():r:mskw:TXT=ZEROSTR", op: Operand { name: "REG1=MASK1()", action: "r", width: "mskw", xtype: "i1", attributes: ({string: boolean}) { "TXT=ZEROSTR": true } } }, struct { input: string, op: Operand } { input: "MEM0:r:vv:f64:TXT=BCASTSTR", op: Operand { name: "MEM0", action: "r", width: "vv", xtype: "f64", attributes: ({string: boolean}) { "TXT=BCASTSTR": true } } }, struct { input: string, op: Operand } { input: "REG0=ZMM_R3():w:zf32:TXT=SAESTR", op: Operand { name: "REG0=ZMM_R3()", action: "w", width: "zf32", xtype: "f32", attributes: ({string: boolean}) { "TXT=SAESTR": true } } }, struct { input: string, op: Operand } { input: "REG0=ZMM_R3():w:zf64:TXT=ROUNDC", op: Operand { name: "REG0=ZMM_R3()", action: "w", width: "zf64", xtype: "f64", attributes: ({string: boolean}) { "TXT=ROUNDC": true } } }, struct { input: string, op: Operand } { input: "REG2=ZMM_N3():r:zf32:MULTISOURCE4", op: Operand { name: "REG2=ZMM_N3()", action: "r", width: "zf32", xtype: "f32", attributes: ({string: boolean}) { "MULTISOURCE4": true } } }, struct { input: string, op: Operand } { input: "REG2=ZMM_N3():r:zf32:MULTISOURCE4:TXT=SAESTR", op: Operand { name: "REG2=ZMM_N3()", action: "r", width: "zf32", xtype: "f32", attributes: ({string: boolean}) { "MULTISOURCE4": true, "TXT=SAESTR": true } } } }
    let db = new_test_database(t)
    for test in tests {
        let (op, err) = new_operand(db, test.input)
        if err != nil {
            t.fatal(err)
        }
        if not reflect::deep_equal(*op, test.op) {
            t.errorf("parse(`%s`): output mismatch\nhave: %#v\nwant: %#v", test.input, op, test.op)
        }
    }
}

export function test_reader(t: &testing::T) {
    struct Test {
        name: string,
        input: string,
        output: string,
    }
    let mutable tests: [Test] = nil
    {
        let (b, mutable err) = ioutil::read_file(path::join("testdata", "xed_objects.txt"))
        if err != nil {
            t.fatal(err)
        }
        let cases = strings::split((b as string), "------")[1..]
        for c in cases {
            let name = c[..<strings::index(c, "\n")]
            let parts = strings::split(c[name.length()..], "====")
            tests = tests.appending(Test { name: strings::trim_space(name), input: strings::trim_space(parts[0]), output: strings::trim_space(parts[1]) })
        }
    }
    for test in tests {
        let r = new_reader(strings::new_reader(test.input))
        let (objects, mutable err_1) = r.read_all()
        if strings::contains(test.name, "INVALID") {
            if err_1 == nil {
                t.errorf("%s: expected non-nil error", test.name)
                continue
            }
            if err_1.error() != test.output {
                t.errorf("%s: error mismatch\nhave: `%s`\nwant: `%s`\n", test.name, err_1.error(), test.output)
            }
            t.logf("PASS: %s", test.name)
            continue
        }
        if err_1 != nil {
            t.fatal(err_1)
        }
        let mutable have: [{string: string}] = nil
        for o in objects {
            for inst in o.insts {
                let result: {string: string} = nil
                let mutable err_2 = json::unmarshal((inst.string() as [byte]), &result)
                if err_2 != nil {
                    t.fatal(err_2)
                }
                have = have.appending(result)
            }
        }
        let want: [{string: string}] = nil
        err_1 = json::unmarshal((test.output as [byte]), &want)
        if err_1 != nil {
            t.fatal(err_1)
        }
        for i in 0..<want.length() {
            for k in want[i].keys() {
                if want[i][k] == have[i][k] {
                    continue
                }
                t.errorf("%s: insts[%d].%s mismatch\nhave: `%s`\nwant: `%s`", test.name, i, k, have[i][k], want[i][k])
            }
        }
        if not t.failed() {
            t.logf("PASS: %s", test.name)
        }
    }
}

export function test_reader_pos(t: &testing::T) {
    const DATA = "# Comment\n{\nICLASS: iclass1\nDISASM: disasm1\n\nPATTERN: pat1 pat1\nOPERANDS: ops1 ops1\n}"
    let r = new_reader(NamedReader { r: strings::new_reader(DATA), name_field: "test" })
    let (objects, err) = r.read_all()
    if err != nil {
        t.fatal(err)
    }
    {
        let want = "test:2"
        if objects[0].pos.string() != want {
            t.errorf("object Pos: got %q, want %q", objects[0].pos, want)
        }
    }
    {
        let want_1 = "test:6"
        if objects[0].insts[0].pos.string() != want_1 {
            t.errorf("inst Pos: got %q, want %q", objects[0].insts[0].pos, want_1)
        }
    }
}

struct NamedReader {
    r: io::Reader,
    name_field: string,
}

export function (n: NamedReader).read(p: [byte]) -> (integer, Error) {
    return n.r.read(p)
}

export function (n: NamedReader).name() -> string {
    return n.name_field
}

export function test_macro_expand(t: &testing::T) {
    let tests = ([struct { input: string, output: string }; 10]) { 0: struct { input: string, output: string } { input: "a not64 b c", output: "a MODE!=2 b c" }, 1: struct { input: string, output: string } { input: "mode16 W0", output: "MODE=0 REXW=0 SKIP_OSZ=1" }, 2: struct { input: string, output: string } { input: "W1 mode32", output: "REXW=1 SKIP_OSZ=1 MODE=1" }, 3: struct { input: string, output: string } { input: "W1 W1", output: "REXW=1 SKIP_OSZ=1 REXW=1 SKIP_OSZ=1" }, 4: struct { input: string, output: string } { input: "W1W1", output: "W1W1" }, 5: struct { input: string, output: string } { input: "mode64 1 2 3 rexw_prefix", output: "MODE=2 1 2 3 REXW=1 SKIP_OSZ=1" }, 6: struct { input: string, output: string } { input: "a  b  c", output: "a b c" }, 7: struct { input: string, output: string } { input: "mode16 mode32 mode16 mode16", output: "MODE=0 MODE=1 MODE=0 MODE=0" }, 8: struct { input: string, output: string } { input: "V0F38 V0FV0F V0FV0F38", output: "MAP=2 V0FV0F V0FV0F38" }, 9: struct { input: string, output: string } { input: "VV1 0x2E V66 V0F38 VL128  norexw_prefix MOD[mm] MOD!=3 REG[rrr] RM[nnn] MODRM()", output: "VEXVALID=1 0x2E VEX_PREFIX=1 MAP=2 VL=0 REXW=0 SKIP_OSZ=1 MOD[mm] MOD!=3 REG[rrr] RM[nnn] MODRM()" } }
    let db = new_test_database(t)
    for (id, test) in tests {
        let have = expand_states(db, test.input)
        if test.output != have {
            t.errorf("test %d: output mismatch:\nhave: `%s`\nwant: `%s`", id, have, test.output)
        }
    }
}
