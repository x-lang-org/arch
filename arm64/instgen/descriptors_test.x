// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import testing
import "golang.org/x/arch/arm64/instgen/xmlspec"

const PROSE_ZD = "Is the name of the destination scalable vector register, encoded in the \"Zd\" field.\nbit range mappings:\nZd: [0:5)\n"
const PROSE8 = "For the \"8-bit\" variant: is the immediate shift amount, in the range 1 to 8, encoded in the \"imm3\" field.\nbit range mappings:\nimm3: [16:19)\n"

export function test_derive_register(t: &testing::T) {
    let (d, err) = derive(xmlspec::IRElement { symbol: "<Zd>", text_exp_with_ranges: PROSE_ZD, is_z: true }, new_symtab(), "AC_ZREG")
    if err != nil {
        t.fatal(err)
    }
    if (d.role != ROLE_REG) or (d.regfile != RF_Z) or (d.fields.length() != 1) or (d.fields[0] != (DField { lo: 0, width: 5 })) {
        t.errorf("derive(Zd) = %+v, want a Z register in bits [0,5)", d)
    }
}

// The 8-bit variant of the narrowing shifts holds esize - shift, which the prose
// does not say.
export function test_derive_inverted_shift(t: &testing::T) {
    let (d, err) = derive(xmlspec::IRElement { symbol: "<const>", text_exp_with_ranges: PROSE8 }, new_symtab(), "AC_IMM")
    if err != nil {
        t.fatal(err)
    }
    if (d.invert != 8) or not d.has_rng or (d.min != 1) or (d.max != 8) {
        t.errorf("derive(imm3) = %+v, want invert 8 over 1..8", d)
    }
    if (d.fields.length() != 1) or (d.fields[0] != (DField { lo: 16, width: 3 })) {
        t.errorf("derive(imm3) fields = %+v, want bits [16,19)", d.fields)
    }
}

// The second destination of a pair of predicates is the first plus one, and
// the prose names only the first in the field.
export function test_derive_second_destination(t: &testing::T) {
    const PROSE = "Is the name of the second destination scalable predicate register, encoded in the \"Pd\" field.\nbit range mappings:\nPd: [0:4)\n"
    let (d, err) = derive(xmlspec::IRElement { symbol: "<Pd2>", text_exp_with_ranges: PROSE, is_p: true }, new_symtab(), "AC_PREG")
    if err != nil {
        t.fatal(err)
    }
    if (d.role != ROLE_REG) or (d.regfile != RF_P) or (d.bias != 1) {
        t.errorf("derive(Pd2) = %+v, want a P register with bias 1", d)
    }
}

export function test_derive_defaults_to_xzr(t: &testing::T) {
    const PROSE = "Is the optional 64-bit name of the general-purpose offset register, defaulting to XZR, encoded in the \"Rm\" field.\nbit range mappings:\nRm: [16:21)\n"
    let (d, err) = derive(xmlspec::IRElement { symbol: "<Xm>", text_exp_with_ranges: PROSE, fixed_scalar_width: 64 }, new_symtab(), "AC_MEM")
    if err != nil {
        t.fatal(err)
    }
    if not d.zr or (d.regfile != RF_R64) {
        t.errorf("derive(Xm) = %+v, want a 64-bit register defaulting to ZR", d)
    }
}

// A header of a value table names a field of the encoding, or a bit or bits of
// one. A name or a slice that the encoding does not have is refused, so that the
// table is not read against the wrong bits.
export function test_header_field(t: &testing::T) {
    let rs = ({string: DField}) { "size": DField { lo: 22, width: 2 }, "Rm": DField { lo: 16, width: 5 } }
    for tt in ([struct { header: string, want: DField, ok: boolean }]) { struct { header: string, want: DField, ok: boolean } { header: "size", want: DField { lo: 22, width: 2 }, ok: true }, struct { header: string, want: DField, ok: boolean } { header: "size[0]", want: DField { lo: 22, width: 1 }, ok: true }, struct { header: string, want: DField, ok: boolean } { header: "size[1]", want: DField { lo: 23, width: 1 }, ok: true }, struct { header: string, want: DField, ok: boolean } { header: "size[1:0]", want: DField { lo: 22, width: 2 }, ok: true }, struct { header: string, want: DField, ok: boolean } { header: "size[1:1]", want: DField { lo: 23, width: 1 }, ok: true }, struct { header: string, want: DField, ok: boolean } { header: "Rm[3:1]", want: DField { lo: 17, width: 3 }, ok: true }, struct { header: string, want: DField, ok: boolean } { header: "Rm[4]", want: DField { lo: 20, width: 1 }, ok: true }, struct { header: string, want: DField, ok: boolean } { header: "size[2]", want: DField {}, ok: false }, struct { header: string, want: DField, ok: boolean } { header: "size[2:0]", want: DField {}, ok: false }, struct { header: string, want: DField, ok: boolean } { header: "size[0:1]", want: DField {}, ok: false }, struct { header: string, want: DField, ok: boolean } { header: "Rm[5]", want: DField {}, ok: false }, struct { header: string, want: DField, ok: boolean } { header: "nosuch[0]", want: DField {}, ok: false }, struct { header: string, want: DField, ok: boolean } { header: "nosuch", want: DField {}, ok: false }, struct { header: string, want: DField, ok: boolean } { header: "size[x]", want: DField {}, ok: false }, struct { header: string, want: DField, ok: boolean } { header: "size[]", want: DField {}, ok: false } } {
        let (got, ok) = header_field(tt.header, rs)
        if (got != tt.want) or (ok != tt.ok) {
            t.errorf("headerField(%q) = %v, %v, want %v, %v", tt.header, got, ok, tt.want, tt.ok)
        }
    }
}
