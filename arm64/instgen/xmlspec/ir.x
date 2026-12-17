// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module xmlspec

import encoding.xml
import strings

// IRElement is the part of an Element that a generator reads.
export struct IRElement {
    export symbol: string `json:"Symbol"`,
    export text_exp_with_ranges: string `json:"TextExpWithRanges"`,
    export fixed_scalar_width: integer `json:"FixedScalarWidth"`,
    export is_p: boolean `json:"IsP"`,
    export is_z: boolean `json:"IsZ"`,
}

// IROperand is an Operand with its elements flattened.
export struct IROperand {
    export name: string `json:"Name"`,
    export typ: string `json:"Typ"`,
    export elems: [IRElement] `json:"Elems"`,
}

// IREncoding is a read-only view of one EncodingParsed.
export struct IREncoding {
    export asm: string `json:"Asm"`,
    export go_op: string `json:"GoOp"`,
    export binary: uint32 `json:"Binary"`,
    export mask: uint32 `json:"Mask"`,
    export split_lo: integer `json:"SplitLo"`,
    export split_hi: integer `json:"SplitHi"`,
    export split_values: [uint32] `json:"SplitValues"`,
    export operands: [IROperand] `json:"Operands"`,
}

// IRFor returns the view of enc.
export function ir_for(enc: EncodingParsed) -> IREncoding {
    let mutable e = IREncoding { asm: enc.asm, go_op: enc.go_op, binary: enc.binary, mask: enc.mask, split_lo: enc.split_lo, split_hi: enc.split_hi, split_values: enc.split_values }
    for op in enc.operands {
        let mutable o = IROperand { name: op.name, typ: op.typ }
        for el in op.elems {
            o.elems = o.elems.appending(IRElement { symbol: el.symbol, text_exp_with_ranges: el.text_exp_with_ranges, fixed_scalar_width: el.fixed_scalar_width, is_p: el.is_p, is_z: el.is_z })
        }
        e.operands = e.operands.appending(o)
    }
    return e
}

// IRField is a named field of a register diagram: bits [Lo, Hi) of the
// instruction word.
export struct IRField {
    export lo: integer `json:"Lo"`,
    export hi: integer `json:"Hi"`,
}

// IRIclass is the part of an Iclass that a decode generator reads: the names the
// register diagram gives to the variable bits, and the decode pseudocode, which
// refers to those bits by name.
export struct IRIclass {
    export name: string `json:"Name"`,
    export fields: {string: IRField} `json:"Fields"`,
    export decode: string `json:"Decode"`,
}

// IRForIclass returns the view of ic.
export function ir_for_iclass(ic: Iclass) -> IRIclass {
    let mutable v = IRIclass { name: ic.name, fields: ({string: IRField})::new() }
    for (name, r) in ic.reg_diagram.var_bin {
        v.fields[name] = IRField { lo: r.lo, hi: r.hi }
    }
    if ic.ps_section.length() > 0 {
        v.decode = ic.ps_section[0].text()
    }
    return v
}

// Text returns the pseudocode of the section as plain text. The pseudocode is
// markup: its function and type names are links, and its operators are escaped.
// Text keeps the characters and drops the elements, so that
//
//	EndOfDecode(<a link="..">Decode_UNDEF</a>) &amp;&amp;
//
// reads EndOfDecode(Decode_UNDEF) &&.
export function (s: PsSection).text() -> string {
    let out: strings::Builder = strings::Builder {}
    for ps in s.ps {
        let d = xml::new_decoder(strings::new_reader("<ps>" + ps.raw + "</ps>"))
        loop {
            let (tok, err) = d.token()
            if err != nil {
                break
            }
            {
                let (c, ok) = try_as<xml::CharData>(tok)
                if ok {
                    out.write(c)
                }
            }
        }
        out.write_byte('\n')
    }
    return out.string()
}
