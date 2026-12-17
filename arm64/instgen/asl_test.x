// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import x.parser
import reflect
import strings
import testing
import "golang.org/x/arch/arm64/instgen/xmlspec"

// The fields the tests refer to. They are placed as in the ARM XML's SVE iclasses,
// and none of these tests needs the XML.
let test_fields = ({string: xmlspec::IRField}) { "size": xmlspec::IRField { lo: 22, hi: 24 }, "sh": xmlspec::IRField { lo: 13, hi: 14 }, "tszh": xmlspec::IRField { lo: 22, hi: 23 }, "tszl": xmlspec::IRField { lo: 19, hi: 21 }, "Rm": xmlspec::IRField { lo: 16, hi: 21 }, "tsz": xmlspec::IRField { lo: 16, hi: 21 } }

function compile_test(t: &testing::T, cond: string) -> AslNode {
    t.helper()
    let aliases = ({string: AslBits}) { "tsize": AslBits { 22, 20, 19 } }
    let (n, err) = compile_condition(cond, test_fields, aliases)
    if err != nil {
        t.fatalf("compileCondition(%q): %v", cond, err)
    }
    return n
}

// eval is the meaning of a node, written out separately from the emitter.
function eval(n: AslNode, w: uint32) -> boolean {
    when n is {
        AslConst as n_1 => {
            return (n_1 as boolean)
        }
        AslMatch as n_1 => {
            return ((w & n_1.mask) == n_1.value) != n_1.ne
        }
        AslNot as n_1 => {
            return not eval(n_1.x, w)
        }
        AslAnd as n_1 => {
            for x in n_1 {
                if not eval(x, w) {
                    return false
                }
            }
            return true
        }
        AslOr as n_1 => {
            for x_1 in n_1 {
                if eval(x_1, w) {
                    return true
                }
            }
            return false
        }
    }
    panic("eval")
}

function field(w: uint32, lo: integer, hi: integer) -> uint32 {
    return (w >> (lo as uint)) & ((1 << ((hi - lo) as uint)) - 1)
}

// A condition compiles to a test of the word that agrees with the pseudocode on
// every setting of the bits it names. The reference functions below read the
// fields the way the ARM manual does, as numbers, so this checks the mask and
// value arithmetic, the concatenation order and the slices against something that
// shares none of it.
export function test_condition_meaning(t: &testing::T) {
    let size = function(w: uint32) -> uint32 {
        return field(w, 22, 24)
    }
    let tsize = function(w_1: uint32) -> uint32 {
        return (field(w_1, 22, 23) << 2) | field(w_1, 19, 21)
    }
    let tests = ([struct { cond: string, want: (w: uint32) -> boolean }]) { struct { cond: string, want: (w: uint32) -> boolean } { cond: "size == '00'", want: function(w_2: uint32) -> boolean {
        return size(w_2) == 0
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "size == '11'", want: function(w_3: uint32) -> boolean {
        return size(w_3) == 3
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "size != '11'", want: function(w_4: uint32) -> boolean {
        return size(w_4) != 3
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "size != '10'", want: function(w_5: uint32) -> boolean {
        return size(w_5) != 2
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "size IN {'0x'}", want: function(w_6: uint32) -> boolean {
        return (size(w_6) >> 1) == 0
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "size IN {'1x'}", want: function(w_7: uint32) -> boolean {
        return (size(w_7) >> 1) == 1
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "size IN {'x1'}", want: function(w_8: uint32) -> boolean {
        return (size(w_8) & 1) == 1
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "size[0] == '0'", want: function(w_9: uint32) -> boolean {
        return (size(w_9) & 1) == 0
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "size[1] == '1'", want: function(w_10: uint32) -> boolean {
        return (size(w_10) >> 1) == 1
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "size[1:0] == '10'", want: function(w_11: uint32) -> boolean {
        return size(w_11) == 2
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "Rm == '11111'", want: function(w_12: uint32) -> boolean {
        return field(w_12, 16, 21) == 31
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "tsz == '00000'", want: function(w_13: uint32) -> boolean {
        return field(w_13, 16, 21) == 0
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "size::sh == '001'", want: function(w_14: uint32) -> boolean {
        return ((size(w_14) << 1) | field(w_14, 13, 14)) == 1
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "sh::size == '001'", want: function(w_15: uint32) -> boolean {
        return ((field(w_15, 13, 14) << 2) | size(w_15)) == 1
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "tszh::tszl == '100'", want: function(w_16: uint32) -> boolean {
        return ((field(w_16, 22, 23) << 2) | field(w_16, 19, 21)) == 4
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "tsize == '000'", want: function(w_17: uint32) -> boolean {
        return tsize(w_17) == 0
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "!(tsize IN {'001', '010', '100'})", want: function(w_18: uint32) -> boolean {
        let v = tsize(w_18)
        return not ((v == 1) or (v == 2) or (v == 4))
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "size == '00' || Rm == '11111'", want: function(w_19: uint32) -> boolean {
        return (size(w_19) == 0) or (field(w_19, 16, 21) == 31)
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "size != '00' && Rm != '11111'", want: function(w_20: uint32) -> boolean {
        return (size(w_20) != 0) and (field(w_20, 16, 21) != 31)
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "!(size == '00' || Rm == '11111')", want: function(w_21: uint32) -> boolean {
        return not ((size(w_21) == 0) or (field(w_21, 16, 21) == 31))
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "(size == '00' || size == '11') && sh == '1'", want: function(w_22: uint32) -> boolean {
        return ((size(w_22) == 0) or (size(w_22) == 3)) and (field(w_22, 13, 14) == 1)
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "!IsFeatureImplemented(FEAT_SVE)", want: function(_: uint32) -> boolean {
        return false
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "!IsFeatureImplemented(FEAT_SVE) && !IsFeatureImplemented(FEAT_SME)", want: function(_: uint32) -> boolean {
        return false
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "(!IsFeatureImplemented(FEAT_SVE2) && !IsFeatureImplemented(FEAT_SME2)) || !IsFeatureImplemented(FEAT_FP8)", want: function(_: uint32) -> boolean {
        return false
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "!HaveSVE2FP8FMA()", want: function(_: uint32) -> boolean {
        return false
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "MaxImplementedAnyVL() < 256", want: function(_: uint32) -> boolean {
        return false
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "MaxImplementedAnyVL() < 512", want: function(_: uint32) -> boolean {
        return false
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "MaxImplementedAnyVL() < 1024", want: function(_: uint32) -> boolean {
        return false
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "MaxImplementedAnyVL() >= 512", want: function(_: uint32) -> boolean {
        return true
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "MaxImplementedAnyVL() < 2049", want: function(_: uint32) -> boolean {
        return true
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "MaxImplementedAnyVL() <= 2048", want: function(_: uint32) -> boolean {
        return true
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "MaxImplementedAnyVL() <= 2047", want: function(_: uint32) -> boolean {
        return false
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "MaxImplementedAnyVL() > 2047", want: function(_: uint32) -> boolean {
        return true
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "MaxImplementedAnyVL() > 2048", want: function(_: uint32) -> boolean {
        return false
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "MaxImplementedAnyVL() >= 2049", want: function(_: uint32) -> boolean {
        return false
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "MaxImplementedAnyVL() == 2048", want: function(_: uint32) -> boolean {
        return true
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "MaxImplementedAnyVL() == 512", want: function(_: uint32) -> boolean {
        return false
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "MaxImplementedAnyVL() != 2048", want: function(_: uint32) -> boolean {
        return false
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "MaxImplementedAnyVL() != 512", want: function(_: uint32) -> boolean {
        return true
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "!IsFeatureImplemented(FEAT_SVE) || size == '00'", want: function(w_23: uint32) -> boolean {
        return size(w_23) == 0
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "IsFeatureImplemented(FEAT_SVE) && size == '00'", want: function(w_24: uint32) -> boolean {
        return size(w_24) == 0
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "size == 'xx'", want: function(_: uint32) -> boolean {
        return true
    } }, struct { cond: string, want: (w: uint32) -> boolean } { cond: "size != 'xx'", want: function(_: uint32) -> boolean {
        return false
    } } }
    const BITS = (1 << 23) | (1 << 22) | (0x1f << 16) | (1 << 13)
    let mutable words: [uint32] = nil
    {
        let (mutable w_25, mutable ok) = ((0 as uint32), true)
        while ok {
            words = words.appending(w_25)
            w_25 = (w_25 - BITS) & BITS
            ok = w_25 != 0
        }
    }
    for tc in tests {
        let n = compile_test(t, tc.cond)
        for w_26 in words {
            {
                let (got, want) = (eval(n, w_26), tc.want(w_26))
                if got != want {
                    t.errorf("%s at word %#08x: compiled to %q, which is %v, want %v", tc.cond, w_26, go_expr(n, 0), got, want)
                    break
                }
            }
        }
    }
}

export function test_go_expr(t: &testing::T) {
    let tests = ([struct { cond: string, want: string }]) { struct { cond: string, want: string } { cond: "size == '00'", want: "w&0xc00000 == 0" }, struct { cond: string, want: string } { cond: "size != '11'", want: "w&0xc00000 != 0xc00000" }, struct { cond: string, want: string } { cond: "size IN {'0x'}", want: "w&0x800000 == 0" }, struct { cond: string, want: string } { cond: "size[0] == '0'", want: "w&0x400000 == 0" }, struct { cond: string, want: string } { cond: "size::sh == '001'", want: "w&0xc02000 == 0x2000" }, struct { cond: string, want: string } { cond: "!(tsize IN {'001', '010', '100'})", want: "!(w&0x580000 == 0x80000 || w&0x580000 == 0x100000 || w&0x580000 == 0x400000)" }, struct { cond: string, want: string } { cond: "!(size == '00')", want: "w&0xc00000 != 0" }, struct { cond: string, want: string } { cond: "!!(size == '00')", want: "w&0xc00000 == 0" }, struct { cond: string, want: string } { cond: "(size == '00' || size == '11') && sh == '1'", want: "(w&0xc00000 == 0 || w&0xc00000 == 0xc00000) && w&0x2000 == 0x2000" }, struct { cond: string, want: string } { cond: "size == '00' || (Rm == '11111' && sh == '1')", want: "w&0xc00000 == 0 || w&0x1f0000 == 0x1f0000 && w&0x2000 == 0x2000" }, struct { cond: string, want: string } { cond: "!(size == '00' && sh == '1')", want: "!(w&0xc00000 == 0 && w&0x2000 == 0x2000)" }, struct { cond: string, want: string } { cond: "!(size == '00' || sh == '1')", want: "!(w&0xc00000 == 0 || w&0x2000 == 0x2000)" }, struct { cond: string, want: string } { cond: "!IsFeatureImplemented(FEAT_SVE) || size == '00'", want: "w&0xc00000 == 0" }, struct { cond: string, want: string } { cond: "size == 'xx'", want: "true" } }
    for tc in tests {
        let n = compile_test(t, tc.cond)
        let got = go_expr(n, 0)
        if got != tc.want {
            t.errorf("%s: got %q, want %q", tc.cond, got, tc.want)
        }
        {
            let (_, err) = parser::parse_expr(got)
            if err != nil {
                t.errorf("%s: %q is not a Go expression: %v", tc.cond, got, err)
            }
        }
    }
}

export function test_condition_errors(t: &testing::T) {
    let tests = ([struct { cond: string, why: string }]) { struct { cond: string, why: string } { cond: "nosuch == '00'", why: "unknown field" }, struct { cond: string, why: string } { cond: "size == '000'", why: "pattern" }, struct { cond: string, why: string } { cond: "size == '0'", why: "pattern" }, struct { cond: string, why: string } { cond: "size[3] == '0'", why: "slice" }, struct { cond: string, why: string } { cond: "size[0:1] == '00'", why: "slice" }, struct { cond: string, why: string } { cond: "UInt(size) == 0", why: "unknown function" }, struct { cond: string, why: string } { cond: "IsFeatureImplemented(size)", why: "IsFeatureImplemented" }, struct { cond: string, why: string } { cond: "MaxImplementedAnyVL() < size", why: "MaxImplementedAnyVL" }, struct { cond: string, why: string } { cond: "MaxImplementedAnyVL() foo 3", why: "compared with" }, struct { cond: string, why: string } { cond: "MaxImplementedAnyVL() < 99999999999999999999", why: "compared with" }, struct { cond: string, why: string } { cond: "MaxImplementedAnyVL()", why: "compared with" }, struct { cond: string, why: string } { cond: "size", why: "expected" }, struct { cond: string, why: string } { cond: "size IS {'00'}", why: "expected" }, struct { cond: string, why: string } { cond: "size[2:0] == '00'", why: "slice" }, struct { cond: string, why: string } { cond: "size[x:0] == '00'", why: "slice" }, struct { cond: string, why: string } { cond: "size[1:y] == '00'", why: "slice" }, struct { cond: string, why: string } { cond: "size == '00' size == '11'", why: "after the condition" }, struct { cond: string, why: string } { cond: "size == '00' &&", why: "expected a condition" }, struct { cond: string, why: string } { cond: "(size == '00'", why: "expected \")\"" }, struct { cond: string, why: string } { cond: "size IN {'00'", why: "expected \"}\"" }, struct { cond: string, why: string } { cond: "size IN '00'", why: "expected \"{\"" }, struct { cond: string, why: string } { cond: "size < 3", why: "expected ==, != or IN" }, struct { cond: string, why: string } { cond: "size == 0", why: "expected a bit pattern" }, struct { cond: string, why: string } { cond: "size ?", why: "unexpected" }, struct { cond: string, why: string } { cond: "", why: "expected a condition" } }
    for tc in tests {
        let (_, err) = compile_condition(tc.cond, test_fields, nil)
        if err == nil {
            t.errorf("%q compiled; want an error about %q", tc.cond, tc.why)
        } else if not strings::contains(err.error(), tc.why) {
            t.errorf("%q: error %q does not mention %q", tc.cond, err, tc.why)
        }
    }
}

const TEST_DECODE = "\nif !IsFeatureImplemented(FEAT_SVE) && !IsFeatureImplemented(FEAT_SME) then\n    EndOfDecode(Decode_UNDEF);\nend;\nif size == '00' then EndOfDecode(Decode_UNDEF); end;\nlet tsize : bits(3) = tszh::tszl;\nlet esize : integer{} = 8 << UInt(size);\nlet csize : integer{} = if esize < 64 then 32 else 64;\nif !(tsize IN {'001', '010', '100'}) then\n    EndOfDecode(Decode_UNDEF);\nend;\nif MaxImplementedAnyVL() < 256 then UNDEFINED; end;\nlet n : integer = UInt(Rm);\n"

export function test_reject_conditions(t: &testing::T) {
    let (got, err) = reject_conditions(TEST_DECODE)
    if err != nil {
        t.fatal(err)
    }
    let want = ([string]) { "!IsFeatureImplemented(FEAT_SVE) && !IsFeatureImplemented(FEAT_SME)", "size == '00'", "!(tsize IN {'001', '010', '100'})", "MaxImplementedAnyVL() < 256" }
    if not reflect::deep_equal(got, want) {
        t.errorf("rejectConditions = %q, want %q", got, want)
    }
    for s in ([string]) { "let x = if a then b else c;", "" } {
        {
            let (got_1, err_1) = reject_conditions(s)
            if (err_1 != nil) or (got_1.length() != 0) {
                t.errorf("rejectConditions(%q) = %q, %v, want none", s, got_1, err_1)
            }
        }
    }
}

// A reject that the pattern for "if cond then ... end;" cannot attribute to
// its condition is an error. Dropping it would make the decoder accept words
// that the architecture rejects.
export function test_reject_conditions_unsupported(t: &testing::T) {
    for s in ([string]) { "if a == '1' then x = 1; else EndOfDecode(Decode_UNDEF); end;", "if a == '1' then x = 1; elsif b == '1' then UNDEFINED; end;", "if a == '1' then if b == '1' then UNDEFINED; end; end;", "EndOfDecode(Decode_UNDEF);" } {
        {
            let (got, err) = reject_conditions(s)
            if err == nil {
                t.errorf("rejectConditions(%q) = %q, want an error", s, got)
            }
        }
    }
}

export function test_aliases(t: &testing::T) {
    {
        let mutable got = asl_aliases("let junk : bits(3) = tszh::tszl foo;\nlet bad : bits(3) = tszh::nosuch;\n", test_fields)
        if got.length() != 0 {
            t.errorf("aslAliases accepted %v", got)
        }
    }
    let mutable got_1 = asl_aliases(TEST_DECODE, test_fields)
    {
        let want = (AslBits { 22, 20, 19 })
        if not reflect::deep_equal(got_1["tsize"], want) {
            t.errorf("tsize = %v, want %v", got_1["tsize"], want)
        }
    }
    {
        let (_, ok) = got_1["esize"]
        if ok {
            t.error("esize, an integer, is an alias")
        }
    }
    got_1 = asl_aliases("let a : bits(3) = tszh::tszl;\nlet b : bits(2) = a[1:0];\nlet c : bits(5) = a::sh;", test_fields)
    {
        let want_1 = (AslBits { 20, 19 })
        if not reflect::deep_equal(got_1["b"], want_1) {
            t.errorf("b = %v, want %v", got_1["b"], want_1)
        }
    }
    {
        let want_2 = (AslBits { 22, 20, 19, 13 })
        if not reflect::deep_equal(got_1["c"], want_2) {
            t.errorf("c = %v, want %v", got_1["c"], want_2)
        }
    }
}

export function test_iclass_guards(t: &testing::T) {
    let mutable ic = xmlspec::IRIclass { name: "SVE", fields: test_fields, decode: TEST_DECODE }
    let (gs, st, err) = iclass_guards(ic)
    if err != nil {
        t.fatal(err)
    }
    if st != (AslStats { conditions: 4, emitted: 2, satisfied: 2 }) {
        t.errorf("stats = %+v, want 4 conditions, 2 emitted, 2 satisfied", st)
    }
    if (gs.length() != 2) or (gs[0].asl != "size == '00'") or (gs[1].asl != "!(tsize IN {'001', '010', '100'})") {
        t.errorf("guards = %+v, want the size and tsize conditions in order", gs)
    }
    {
        let (got, want) = (guard_expr(gs), "w&0xc00000 == 0 || !(w&0x580000 == 0x80000 || w&0x580000 == 0x100000 || w&0x580000 == 0x400000)")
        if got != want {
            t.errorf("guardExpr = %q, want %q", got, want)
        }
    }
    {
        let (gs_1, _, err_1) = iclass_guards(xmlspec::IRIclass { fields: test_fields })
        if (gs_1 != nil) or (err_1 != nil) {
            t.errorf("no decode: got %v, %v", gs_1, err_1)
        }
    }
    ic.name = "BAD"
    ic.decode = "if UInt(size) == 0 then EndOfDecode(Decode_UNDEF); end;"
    {
        let (_, _, err_2) = iclass_guards(ic)
        if (err_2 == nil) or not strings::contains(err_2.error(), "BAD") or not strings::contains(err_2.error(), "UInt") {
            t.errorf("an uncompilable condition: err = %v, want one naming the iclass and the condition", err_2)
        }
    }
}

// The same pseudocode names a different place in the word in each iclass, so
// forms may share a case only if their tests of the word are the same too.
export function test_group_guards(t: &testing::T) {
    let g = function(asl: string, cond: string, fields: {string: xmlspec::IRField}) -> [AslGuard] {
        let (n, err) = compile_condition(cond, fields, nil)
        if err != nil {
            t.fatal(err)
        }
        return ([AslGuard]) { AslGuard { asl: asl, expr: n } }
    }
    let high = ({string: xmlspec::IRField}) { "size": xmlspec::IRField { lo: 22, hi: 24 } }
    let low = ({string: xmlspec::IRField}) { "size": xmlspec::IRField { lo: 17, hi: 19 } }
    let per_form = ([[AslGuard]]) { g("size == '00'", "size == '00'", high), nil, g("size == '00'", "size == '00'", low), g("size == '00'", "size == '00'", high), g("size == '11'", "size == '11'", high), g("size == '00'", "size == '00'", low) }
    let got = group_guards(per_form)
    let mutable forms: [[integer]] = nil
    for c in got {
        forms = forms.appending(c.forms)
    }
    {
        let want = ([[integer]]) { ([integer]) { 0, 3 }, ([integer]) { 2, 5 }, ([integer]) { 4 } }
        if not reflect::deep_equal(forms, want) {
            t.errorf("groups = %v, want %v", forms, want)
        }
    }
    {
        let (e0, e2) = (guard_expr(got[0].guards), guard_expr(got[1].guards))
        if e0 == e2 {
            t.errorf("size at bit 22 and at bit 17 gave the same test %q", e0)
        }
    }
}

export function test_render_guards(t: &testing::T) {
    let mutable g = &Gen { syms: new_symtab(), d_idx: ({string: integer})::new(), a_idx: ({string: integer})::new(), l_idx: ({string: integer})::new(), o_idx: ({string: integer})::new(), reasons: ({string: integer})::new() }
    g.cur = &IclassState { ir: xmlspec::IRIclass { name: "SVE", fields: test_fields, decode: TEST_DECODE } }
    let (mutable narrow, mutable wide) = (movprfx(), movprfx())
    (narrow.go_op, narrow.asm) = ("AZMOVPRFX2", "MOVPRFX2  <Zd>, <Zn>")
    (wide.mask, wide.binary) = (0xfffff800, 0x0420b800)
    g.form(narrow)
    g.cur = &IclassState { ir: xmlspec::IRIclass { name: "SVE", fields: test_fields } }
    g.form(wide)
    if g.skipped_forms != 0 {
        t.fatalf("form skipped: %v", g.reasons)
    }
    let (src, err) = g.render()
    if err != nil {
        t.fatalf("generated file does not parse: %v", err)
    }
    let text = (src as string)
    for want in ([string]) { "\t// MOVPRFX2  <Zd>, <Zn>\n\t{mask: 0xfffffc00, value: 0x0420bc00, op: 0, args: 0, reject: 1},\n", "func init() { sveReject = sveRejected }", "func sveRejected(class int, w uint32) bool {", "\tcase 1:\n\t\t// size == '00'\n\t\t// !(tsize IN {'001', '010', '100'})\n\t\treturn w&0xc00000 == 0 || !(w&0x580000 == 0x80000 || ", "1 of the 2 forms" } {
        if not strings::contains(text, want) {
            t.errorf("generated file lacks %q:\n%s", want, text)
        }
    }
    for bad in ([string]) { "IsFeatureImplemented", "MaxImplementedAnyVL", "case 2" } {
        if strings::contains(text, bad) {
            t.errorf("generated file contains %q:\n%s", bad, text)
        }
    }
}
