// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module xmlspec

import encoding.xml
import reflect
import testing

// The pseudocode is markup, with its links as elements and its operators
// escaped.
export function test_ir_for_iclass_decode(t: &testing::T) {
    let doc = "<iclass name=\"SVE\"><ps_section howmany=\"1\"><ps name=\"x\" sections=\"1\" secttype=\"noheading\">" + "<pstext mayhavelinks=\"1\" section=\"Decode\">if !IsFeatureImplemented(FEAT_SVE) &amp;&amp; size == '00' then\n    EndOfDecode(<a link=\"enum_Decode_UNDEF\" file=\"shared_pseudocode.xml\">Decode_UNDEF</a>);\nend;\nlet esize : integer{} = 16 &lt;&lt; <a link=\"f\">HighestSetBitNZ</a>(tsize);</pstext>" + "</ps></ps_section></iclass>"
    let ic: Iclass = Iclass {}
    {
        let err = xml::unmarshal((doc as [byte]), &ic)
        if err != nil {
            t.fatal(err)
        }
    }
    let want = "if !IsFeatureImplemented(FEAT_SVE) && size == '00' then\n" + "    EndOfDecode(Decode_UNDEF);\n" + "end;\n" + "let esize : integer{} = 16 << HighestSetBitNZ(tsize);\n"
    let v = ir_for_iclass(ic)
    if v.decode != want {
        t.errorf("Decode = %q, want %q", v.decode, want)
    }
    if v.name != "SVE" {
        t.errorf("Name = %q, want SVE", v.name)
    }
}

export function test_ir_for_iclass_fields(t: &testing::T) {
    let ic = Iclass { name: "x", reg_diagram: RegDiagramParsed { var_bin: ({string: BitRange}) { "size": BitRange { lo: 22, hi: 24 }, "Zn": BitRange { lo: 5, hi: 10 } } } }
    let v = ir_for_iclass(ic)
    let want = ({string: IRField}) { "size": IRField { lo: 22, hi: 24 }, "Zn": IRField { lo: 5, hi: 10 } }
    if not reflect::deep_equal(v.fields, want) {
        t.errorf("Fields = %v, want %v", v.fields, want)
    }
    if v.decode != "" {
        t.errorf("an iclass with no pseudocode has Decode %q", v.decode)
    }
}
