// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import x.parser
import x.token
import os
import os.exec
import path.filepath
import runtime
import strings
import testing

export function test_encoder_literal(t: &testing::T) {
    let syms = new_symtab()
    let (arng_b, arng_h) = (syms.get("B"), syms.get("H"))
    for c in ([struct { name: string, d: DDesc, want: string }]) { struct { name: string, d: DDesc, want: string } { name: "scaled signed immediate", d: DDesc { fields: ([DField]) { DField { lo: 16, width: 4 } }, signed: true, has_rng: true, min: -32, max: 28, stride: 4, alt_bit: -1, fixed: -1 }, want: "encField{parts: []encPart{{16, 4}}, signed: true, hasRange: true, min: -32, max: 28, stride: 4}" }, struct { name: string, d: DDesc, want: string } { name: "inverted shift", d: DDesc { fields: ([DField]) { DField { lo: 16, width: 3 } }, has_rng: true, min: 1, max: 8, stride: 1, invert: 8, alt_bit: -1, fixed: -1 }, want: "encField{parts: []encPart{{16, 3}}, hasRange: true, min: 1, max: 8, invert: 8}" }, struct { name: string, d: DDesc, want: string } { name: "second of a pair", d: DDesc { role: ROLE_REG, fields: ([DField]) { DField { lo: 0, width: 4 } }, regfile: RF_P, bias: 1, stride: 1, alt_bit: -1, fixed: -1 }, want: "encField{parts: []encPart{{0, 4}}, hasRange: true, min: 1, max: 16, bias: 1}" }, struct { name: string, d: DDesc, want: string } { name: "predicate as counter", d: DDesc { role: ROLE_REG, fields: ([DField]) { DField { lo: 0, width: 3 } }, regfile: RF_PN, has_rng: true, min: 8, max: 15, bias: 8, stride: 1, alt_bit: -1, fixed: -1 }, want: "encField{parts: []encPart{{0, 3}}, hasRange: true, min: 24, max: 31, bias: 24}" }, struct { name: string, d: DDesc, want: string } { name: "optional shift", d: DDesc { fields: ([DField]) { DField { lo: 5, width: 8 } }, has_rng: true, min: 0, max: 255, stride: 1, alt_bit: 13, alt_sh: 8, fixed: -1 }, want: "encField{parts: []encPart{{5, 8}}, hasRange: true, min: 0, max: 255, altBit: 0x2000, altShift: 8}" }, struct { name: string, d: DDesc, want: string } { name: "table", d: DDesc { fields: ([DField]) { DField { lo: 19, width: 2 } }, table: ([DRow]) { DRow { mask: 3, value: 1, sym: arng_b }, DRow { mask: 2, value: 2, sym: arng_h } }, stride: 1, alt_bit: -1, fixed: -1 }, want: "encField{parts: []encPart{{19, 2}}, table: []encRow{{uint32(ARNG_B), 1}, {uint32(ARNG_H), 2}}}" } } {
        let (got, err) = encoder_literal(c.d, syms)
        if err != nil {
            t.errorf("%s: %v", c.name, err)
        } else if got != c.want {
            t.errorf("%s:\ngot  %s\nwant %s", c.name, got, c.want)
        }
    }
}

export function test_encoder_literal_refuses_what_depends_on_the_element_size(t: &testing::T) {
    let d = DDesc { fields: ([DField]) { DField { lo: 16, width: 3 } }, tsz_mode: "tszShiftR", alt_bit: -1, fixed: -1 }
    {
        let (got, err) = encoder_literal(d, new_symtab())
        if err == nil {
            t.errorf("encoderLiteral accepted a descriptor that depends on the element size: %s", got)
        }
    }
}

export function test_encoder_runtime_parses(t: &testing::T) {
    {
        let (_, err) = parser::parse_file(token::new_file_set(), "runtime.go", "package arm64\n" + ENCODER_RUNTIME, 0)
        if err != nil {
            t.fatal(err)
        }
    }
}

// encoderStubs stands in for the parts of package arm64 that encoderRuntime and
// the helpers before it in encodingTmpl refer to. The numbers only have to keep
// the order of the real ones: raw register numbers below obj.RBaseARM64, then
// the R, Z and Z-arrangement ranges, then REG_RSP. The Z ranges start at a
// multiple of 32, as the real ones must, because stripRawZ takes the low 5 bits.
const ENCODER_STUBS = "package arm64\n\nconst (\n\tRBaseARM64    = 1 << 13\n\tREG_R31       = RBaseARM64 + 31\n\tREG_Z0        = RBaseARM64 + 256\n\tREG_Z31       = REG_Z0 + 31\n\tREG_ZARNG     = REG_Z31 + 1\n\tREG_ZARNGELEM = REG_ZARNG + 160\n\tREG_RSP       = (REG_ZARNGELEM + 64) | 0x1f\n)\n"

// encoderCases drive the generated runtime. Each is an encField as the generator
// writes it, a value, and the word or the refusal that the field must give. The
// expected words are worked out by hand.
const ENCODER_CASES = "package arm64\n\nimport \"testing\"\n\nfunc TestEncodeField(t *testing.T) {\n\tfor _, c := range []struct {\n\t\tname string\n\t\tf    encField\n\t\tv    uint32\n\t\twant uint32\n\t\tok   bool\n\t}{\n\t\t{\"field copy\", encField{parts: []encPart{{5, 5}}}, 7, 7 << 5, true},\n\t\t{\"field copy stays in its field\", encField{parts: []encPart{{5, 5}}}, 33, 1 << 5, true},\n\t\t{\"split field, low part first\", encField{parts: []encPart{{5, 3}, {16, 2}}}, 0b10110, 0b110<<5 | 0b10<<16, true},\n\n\t\t{\"scaled signed, most negative\", scaled, ^uint32(31), 8 << 16, true},\n\t\t{\"scaled signed, largest\", scaled, 28, 7 << 16, true},\n\t\t{\"scaled signed, zero\", scaled, 0, 0, true},\n\t\t{\"scaled signed, minus four\", scaled, ^uint32(3), 15 << 16, true},\n\t\t{\"scaled signed, too large\", scaled, 32, 0, false},\n\t\t{\"scaled signed, too small\", scaled, ^uint32(35), 0, false},\n\t\t{\"scaled signed, not a multiple\", scaled, 26, 0, false},\n\t\t{\"scaled signed, negative, not a multiple\", scaled, ^uint32(1), 0, false},\n\n\t\t{\"bias, bottom\", biased, 8, 0, true},\n\t\t{\"bias, top\", biased, 15, 7, true},\n\t\t{\"bias, below\", biased, 7, 0, false},\n\t\t{\"bias, above\", biased, 16, 0, false},\n\n\t\t{\"register plus one, bottom\", plusOne, 1, 0, true},\n\t\t{\"register plus one, top\", plusOne, 16, 15, true},\n\t\t{\"register plus one, below\", plusOne, 0, 0, false},\n\t\t{\"register plus one, above\", plusOne, 17, 0, false},\n\n\t\t{\"modulo wraps below\", encField{parts: []encPart{{0, 5}}, modulo: 32, bias: 1}, 0, 31, true},\n\t\t{\"modulo reduces\", encField{parts: []encPart{{0, 5}}, modulo: 32, bias: 1}, 33, 0, true},\n\n\t\t{\"inverted, middle\", inverted, 6, 2 << 16, true},\n\t\t{\"inverted, bottom of the range\", inverted, 1, 7 << 16, true},\n\t\t{\"inverted, top of the range\", inverted, 8, 0, true},\n\t\t{\"inverted, below\", inverted, 0, 0, false},\n\t\t{\"inverted, above\", inverted, 9, 0, false},\n\n\t\t{\"optional shift, off\", alt, 9, 9 << 5, true},\n\t\t{\"optional shift, on\", alt, 9 << 8, 9<<5 | 0x2000, true},\n\t\t{\"optional shift, not a multiple\", alt, 9<<8 | 1, 0, false},\n\t\t{\"optional shift, too large\", alt, 256 << 8, 0, false},\n\t\t{\"optional shift, signed\", encField{parts: []encPart{{5, 8}}, signed: true, hasRange: true, min: -128, max: 127, altBit: 0x2000, altShift: 8}, ^uint32(255), 0xff<<5 | 0x2000, true},\n\n\t\t{\"table, first row\", table, 100, 1 << 22, true},\n\t\t{\"table, second row\", table, 200, 2 << 22, true},\n\t\t{\"table, no row\", table, 300, 0, false},\n\t\t{\"flags, first\", flags, 1, 0, true},\n\t\t{\"flags, second\", flags, 2, 1 << 14, true},\n\t\t{\"flags, none\", flags, 0, 0, false},\n\t\t{\"flags, others\", flags, 4, 0, false},\n\n\t\t{\"Z, raw number\", encField{parts: []encPart{{5, 5}}, reg: encRegZ}, 3, 3 << 5, true},\n\t\t{\"Z, register\", encField{parts: []encPart{{5, 5}}, reg: encRegZ}, REG_Z0 + 9, 9 << 5, true},\n\t\t{\"Z, last register\", encField{parts: []encPart{{5, 5}}, reg: encRegZ}, REG_Z31, 31 << 5, true},\n\t\t{\"Z, arrangement\", encField{parts: []encPart{{5, 5}}, reg: encRegZ}, REG_ZARNG + 2, 2 << 5, true},\n\t\t{\"Z, not a Z register\", encField{parts: []encPart{{5, 5}}, reg: encRegZ}, REG_R31, 0, false},\n\t\t{\"Z, past the arrangements\", encField{parts: []encPart{{5, 5}}, reg: encRegZ}, REG_ZARNGELEM, 0, false},\n\n\t\t{\"R, raw number\", encField{parts: []encPart{{16, 5}}, reg: encRegR}, 5, 5 << 16, true},\n\t\t{\"R, last register\", encField{parts: []encPart{{16, 5}}, reg: encRegR}, REG_R31, 31 << 16, true},\n\t\t{\"R, not an R register\", encField{parts: []encPart{{16, 5}}, reg: encRegR}, REG_Z0, 0, false},\n\t\t{\"R or SP, register\", encField{parts: []encPart{{16, 5}}, reg: encRegR, sp: true}, RBaseARM64 + 3, 3 << 16, true},\n\t\t{\"R or SP, zero register\", encField{parts: []encPart{{16, 5}}, reg: encRegR, sp: true}, REG_R31, 0, false},\n\t\t{\"R or SP, stack pointer\", encField{parts: []encPart{{16, 5}}, reg: encRegR, sp: true}, REG_RSP, 31 << 16, true},\n\t\t{\"R or ZR, absent\", encField{parts: []encPart{{16, 5}}, reg: encRegR, zr: true}, 0, 31 << 16, true},\n\t\t{\"R or ZR, present\", encField{parts: []encPart{{16, 5}}, reg: encRegR, zr: true}, RBaseARM64 + 7, 7 << 16, true},\n\n\t\t{\"V\", encField{parts: []encPart{{0, 5}}, reg: encRegV}, RBaseARM64 + 37, 5, true},\n\n\t\t{\"predicate counter, bottom\", encField{parts: []encPart{{0, 3}}, hasRange: true, min: 24, max: 31, bias: 24}, 24, 0, true},\n\t\t{\"predicate counter, top\", encField{parts: []encPart{{0, 3}}, hasRange: true, min: 24, max: 31, bias: 24}, 31, 7, true},\n\t\t{\"predicate counter, below\", encField{parts: []encPart{{0, 3}}, hasRange: true, min: 24, max: 31, bias: 24}, 23, 0, false},\n\t\t{\"predicate counter, above\", encField{parts: []encPart{{0, 3}}, hasRange: true, min: 24, max: 31, bias: 24}, 32, 0, false},\n\t} {\n\t\tf := c.f\n\t\tgot, ok := encodeField(&f, c.v)\n\t\tif ok != c.ok || got != c.want {\n\t\t\tt.Errorf(\"%s: encodeField(%#x) = %#x, %v, want %#x, %v\", c.name, c.v, got, ok, c.want, c.ok)\n\t\t}\n\t}\n}\n\nvar (\n\tscaled   = encField{parts: []encPart{{16, 4}}, signed: true, hasRange: true, min: -32, max: 28, stride: 4}\n\tbiased   = encField{parts: []encPart{{0, 3}}, hasRange: true, min: 8, max: 15, bias: 8}\n\tplusOne  = encField{parts: []encPart{{0, 4}}, hasRange: true, min: 1, max: 16, bias: 1}\n\tinverted = encField{parts: []encPart{{16, 3}}, hasRange: true, min: 1, max: 8, invert: 8}\n\talt      = encField{parts: []encPart{{5, 8}}, hasRange: true, min: 0, max: 255, altBit: 0x2000, altShift: 8}\n\ttable    = encField{parts: []encPart{{22, 2}}, table: []encRow{{100, 1}, {200, 2}}}\n\tflags    = encField{parts: []encPart{{14, 1}}, table: []encRow{{1, 0}, {2, 1}}, flags: true}\n)\n"

// TestEncoderRuntime compiles the runtime that is emitted into encoding_gen.go
// with the helpers it calls, and runs encoderCases on it. The runtime is text
// until the assembler is built, so without this nothing in this module would
// notice a mistake in it.
export function test_encoder_runtime(t: &testing::T) {
    let mutable go_tool = filepath::join(runtime::goroot(), "bin", "go")
    {
        let (_, mutable err) = os::stat(go_tool)
        if err != nil {
            let mutable err_1: Error = nil
            {
                (go_tool, err_1) = exec::look_path("go")
                if err_1 != nil {
                    t.skip("no go command to compile the runtime with")
                }
            }
        }
    }
    let i = strings::index(ENCODING_TMPL, "// stripRawZ")
    let j = strings::index(ENCODING_TMPL, "{{.Runtime}}")
    if (i < 0) or (j < i) {
        t.fatal("the helpers are not where this test looks for them in encodingTmpl")
    }
    let helpers = strings::replace_all(ENCODING_TMPL[i..<j], "obj.", "")
    let dir = t.temp_dir()
    for (name, text) in ({string: string}) { "go.mod": "module encoderruntime\n\ngo 1.21\n", "stubs.go": ENCODER_STUBS, "runtime.go": "package arm64\n" + helpers + ENCODER_RUNTIME, "runtime_test.go": ENCODER_CASES } {
        {
            let mutable err_2 = os::write_file(filepath::join(dir, name), (text as [byte]), 0o644)
            if err_2 != nil {
                t.fatal(err_2)
            }
        }
    }
    let mutable cmd = exec::command(go_tool, "test", "-count=1", ".")
    cmd.dir = dir
    cmd.env = os::environ().appending_all(["GOFLAGS=-mod=mod", "GOWORK=off"])
    {
        let (out, mutable err_3) = cmd.combined_output()
        if err_3 != nil {
            t.errorf("the runtime fails its cases: %v\n%s", err_3, out)
        }
    }
}
