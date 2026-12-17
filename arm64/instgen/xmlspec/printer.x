// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module xmlspec

import fmt
import strings

export function (i: &InstructionParsed).string() -> string {
    if i == nil {
        return "Instruction{ <nil> }"
    }
    let sb: strings::Builder = strings::Builder {}
    sb.write_string("Instruction{")
    sb.write_string(indent("Title: " + i.title, 1))
    if i.parse_error != "" {
        sb.write_string(indent("ParseError: " + i.parse_error, 1))
    }
    sb.write_string(indent("Type: " + i.type, 1))
    sb.write_string(indent("Desc:", 1))
    sb.write_string(indent(i.desc.string(), 2))
    sb.write_string(indent("PsSections:", 1))
    for ps in i.ps_sections {
        sb.write_string(indent(ps.string(), 2))
    }
    sb.write_string(indent("DocVars:", 1))
    for dv in i.doc_vars {
        sb.write_string(indent(dv.string(), 2))
    }
    sb.write_string(indent("Classes:", 1))
    sb.write_string(indent(i.classes.string(), 2))
    sb.write_string(indent("Explanations:", 1))
    sb.write_string(indent(i.explanations.string(), 2))
    sb.write_string(indent("file: " + i.file, 1))
    sb.write_string("\n}")
    return sb.string()
}

export function (dv: DocVar).string() -> string {
    let sb: strings::Builder = strings::Builder {}
    sb.write_string("DocVar{")
    sb.write_string(indent("Key: " + dv.key, 1))
    sb.write_string(indent("Value: " + dv.value, 1))
    sb.write_string("\n}")
    return sb.string()
}

export function (c: Classes).string() -> string {
    let sb: strings::Builder = strings::Builder {}
    sb.write_string("Classes{")
    sb.write_string(indent("Classesintro:", 1))
    sb.write_string(indent("Iclass:", 1))
    for ic in c.iclass {
        sb.write_string(indent(ic.string(), 2))
    }
    sb.write_string("\n}")
    return sb.string()
}

export function (ic: Iclass).string() -> string {
    let sb: strings::Builder = strings::Builder {}
    sb.write_string("Iclass{")
    sb.write_string(indent("Name: " + ic.name, 1))
    sb.write_string(indent("DocVars:", 1))
    for dv in ic.doc_vars {
        sb.write_string(indent(dv.string(), 2))
    }
    sb.write_string(indent("PsSection:", 1))
    for ps in ic.ps_section {
        sb.write_string(indent(ps.string(), 2))
    }
    sb.write_string(indent("Regdiagram:", 1))
    sb.write_string(indent(ic.reg_diagram.string(), 2))
    sb.write_string(indent("Encodings:", 1))
    for enc in ic.encodings {
        sb.write_string(indent(enc.string(), 2))
    }
    sb.write_string("\n}")
    return sb.string()
}

export function (rd: RegDiagramParsed).string() -> string {
    let sb: strings::Builder = strings::Builder {}
    sb.write_string("Regdiagram{")
    sb.write_string(indent("PsName: " + rd.ps_name, 1))
    sb.write_string(indent("Boxes:", 1))
    for b in rd.boxes {
        sb.write_string(indent(b.string(), 2))
    }
    sb.write_string(indent("--- Parsed Data ---", 1))
    sb.write_string(indent(fmt::sprintf("fixedBin: 0x%x", rd.fixed_bin), 2))
    sb.write_string(indent(fmt::sprintf("mask: 0x%x", rd.mask), 2))
    sb.write_string(indent("varBin:", 2))
    for (k, v) in rd.var_bin {
        sb.write_string(indent(fmt::sprintf("%s: [%d, %d]", k, v.lo, v.hi), 3))
    }
    sb.write_string(indent(fmt::sprintf("Parsed: %t", rd.parsed), 2))
    sb.write_string(indent("--- Parsed Data ---", 1))
    sb.write_string("\n}")
    return sb.string()
}

export function (b: Box).string() -> string {
    let sb: strings::Builder = strings::Builder {}
    sb.write_string("Box{")
    sb.write_string(indent("HiBit: " + b.hi_bit, 1))
    sb.write_string(indent("Name: " + b.name, 1))
    sb.write_string(indent("Cs:", 1))
    for c in b.cs {
        sb.write_string(indent(c.string(), 2))
    }
    sb.write_string("\n}")
    return sb.string()
}

export function (c: C).string() -> string {
    let sb: strings::Builder = strings::Builder {}
    sb.write_string("C{")
    sb.write_string(indent("Value: " + c.value, 1))
    sb.write_string(indent("ColSpan: " + c.col_span, 1))
    sb.write_string("\n}")
    return sb.string()
}

export function (e: EncodingParsed).string() -> string {
    let sb: strings::Builder = strings::Builder {}
    sb.write_string("Encoding{")
    sb.write_string(indent("Name: " + e.name, 1))
    sb.write_string(indent("DocVars:", 1))
    for dv in e.doc_vars {
        sb.write_string(indent(dv.string(), 2))
    }
    sb.write_string(indent("Boxes:", 1))
    for b in e.boxes {
        sb.write_string(indent(b.string(), 2))
    }
    sb.write_string(indent("Asmtemplate: " + e.asm_template.string(), 1))
    sb.write_string(indent("--- Parsed Data ---", 1))
    sb.write_string(indent(fmt::sprintf("Binary: 0x%x", e.binary), 2))
    sb.write_string(indent(fmt::sprintf("mask: 0x%x", e.mask), 2))
    sb.write_string(indent("Asm: " + e.asm, 2))
    sb.write_string(indent("GoOp: " + e.go_op, 2))
    sb.write_string(indent("arm64Op: " + e.arm64_op, 2))
    sb.write_string(indent("class: " + e.class.string(), 2))
    sb.write_string(indent(fmt::sprintf("invalid: %t", e.invalid), 2))
    sb.write_string(indent(fmt::sprintf("Alias: %t", e.alias), 2))
    sb.write_string(indent("prefix: " + e.prefix, 2))
    sb.write_string(indent("Operands:", 2))
    for op in e.operands {
        sb.write_string(indent(op.string(), 3))
    }
    sb.write_string(indent("Parsed: " + fmt::sprintf("%t", e.parsed), 2))
    sb.write_string(indent("--- Parsed Data ---", 1))
    sb.write_string("\n}")
    return sb.string()
}

export function (at: AsmTemplate).string() -> string {
    let sb: strings::Builder = strings::Builder {}
    sb.write_string("Asmtemplate{")
    sb.write_string(indent("TextA:", 1))
    for ta in at.text_a {
        sb.write_string(indent(ta.string(), 2))
    }
    sb.write_string("\n}")
    return sb.string()
}

export function (op: Operand).string() -> string {
    let sb: strings::Builder = strings::Builder {}
    sb.write_string("Operand{")
    sb.write_string(indent("name: " + op.name, 1))
    sb.write_string(indent("typ: " + op.typ, 1))
    sb.write_string(indent("elems:", 1))
    for elem in op.elems {
        sb.write_string(indent(elem.string(), 2))
    }
    for v in op.constraints {
        sb.write_string(indent(v, 2))
    }
    sb.write_string("\n}")
    return sb.string()
}

export function (e: Element).string() -> string {
    let sb: strings::Builder = strings::Builder {}
    sb.write_string("Element{")
    sb.write_string(indent("encodedIn: " + e.encoded_in, 1))
    sb.write_string(indent("textExp: " + e.text_exp, 1))
    sb.write_string(indent("textExpWithRanges: " + e.text_exp_with_ranges, 1))
    sb.write_string(indent("symbol: " + e.symbol, 1))
    sb.write_string(indent(fmt::sprintf("fixedArng: %s", e.fixed_arng), 1))
    sb.write_string(indent(fmt::sprintf("fixedLSL: %s", e.fixed_lsl), 1))
    sb.write_string(indent(fmt::sprintf("fixedSXTW: %t", e.fixed_sxtw), 1))
    sb.write_string(indent(fmt::sprintf("fixedUXTW: %t", e.fixed_uxtw), 1))
    sb.write_string(indent(fmt::sprintf("fixedModAmt: %s", e.fixed_mod_amt), 1))
    sb.write_string(indent(fmt::sprintf("fixedScalarWidth: %d", e.fixed_scalar_width), 1))
    sb.write_string(indent(fmt::sprintf("hasMod: %t", e.has_mod), 1))
    sb.write_string(indent(fmt::sprintf("isP: %t", e.is_p), 1))
    sb.write_string(indent(fmt::sprintf("isZ: %t", e.is_z), 1))
    sb.write_string("\n}")
    return sb.string()
}

export function (ex: Explanations).string() -> string {
    let sb: strings::Builder = strings::Builder {}
    sb.write_string("Explanations{")
    sb.write_string(indent("Scope: " + ex.scope, 1))
    sb.write_string(indent("Explanations:", 1))
    for e in ex.explanations {
        sb.write_string(indent(e.string(), 2))
    }
    sb.write_string("\n}")
    return sb.string()
}

export function (e: Explanation).string() -> string {
    let sb: strings::Builder = strings::Builder {}
    sb.write_string("Explanation{")
    sb.write_string(indent("Symbol: " + e.symbol.string(), 1))
    sb.write_string(indent("Account: " + e.account.string(), 1))
    sb.write_string(indent("Definition: " + e.definition.string(), 1))
    sb.write_string("\n}")
    return sb.string()
}

export function (s: Symbol).string() -> string {
    let sb: strings::Builder = strings::Builder {}
    sb.write_string("Symbol{")
    sb.write_string(indent("Value: " + s.value, 1))
    sb.write_string(indent("Link: " + s.link, 1))
    sb.write_string("\n}")
    return sb.string()
}

export function (a: Account).string() -> string {
    let sb: strings::Builder = strings::Builder {}
    sb.write_string("Account{")
    sb.write_string(indent("Encodedin: " + a.encodedin, 1))
    sb.write_string(indent("DocVars:", 1))
    for dv in a.doc_vars {
        sb.write_string(indent(dv.string(), 2))
    }
    sb.write_string(indent("Intro: " + a.intro, 1))
    sb.write_string("\n}")
    return sb.string()
}

export function (d: Definition).string() -> string {
    let sb: strings::Builder = strings::Builder {}
    sb.write_string("Definition{")
    sb.write_string(indent("Encodedin: " + d.encodedin, 1))
    sb.write_string(indent("Intro: " + d.intro, 1))
    sb.write_string(indent("Table:", 1))
    sb.write_string(indent(d.table.string(), 2))
    sb.write_string("\n}")
    return sb.string()
}

export function (t: Table).string() -> string {
    let sb: strings::Builder = strings::Builder {}
    sb.write_string("Table{")
    sb.write_string(indent("Class: " + t.class, 1))
    sb.write_string(indent("TGroup:", 1))
    sb.write_string(indent(t.t_group.string(), 2))
    sb.write_string("\n}")
    return sb.string()
}

export function (tg: TGroup).string() -> string {
    let sb: strings::Builder = strings::Builder {}
    sb.write_string("TGroup{")
    sb.write_string(indent("THead:", 1))
    sb.write_string(indent(tg.t_head.string(), 2))
    sb.write_string(indent("TBody:", 1))
    sb.write_string(indent(tg.t_body.string(), 2))
    sb.write_string("\n}")
    return sb.string()
}

export function (th: THead).string() -> string {
    let sb: strings::Builder = strings::Builder {}
    sb.write_string("THead{")
    sb.write_string(indent("Row: " + th.row.string(), 1))
    sb.write_string("\n}")
    return sb.string()
}

export function (tb: TBody).string() -> string {
    let sb: strings::Builder = strings::Builder {}
    sb.write_string("TBody{")
    sb.write_string(indent("Rows:", 1))
    for r in tb.row {
        sb.write_string(indent(r.string(), 2))
    }
    sb.write_string("\n}")
    return sb.string()
}

export function (r: Row).string() -> string {
    let sb: strings::Builder = strings::Builder {}
    sb.write_string("Row{")
    sb.write_string(indent("Entries:", 1))
    for e in r.entries {
        sb.write_string(indent(e.string(), 2))
    }
    sb.write_string("\n}")
    return sb.string()
}

export function (e: Entry).string() -> string {
    let sb: strings::Builder = strings::Builder {}
    sb.write_string("Entry{")
    sb.write_string(indent("Value: " + e.value, 1))
    sb.write_string(indent("Class: " + e.class, 1))
    sb.write_string("\n}")
    return sb.string()
}

export function (c: Class).string() -> string {
    when c is {
        C_NONE => {
            return "C_NONE"
        }
        C_SVE => {
            return "C_SVE"
        }
        C_SVE2 => {
            return "C_SVE2"
        }
    }
    return fmt::sprintf("class(%d)", (c as integer))
}

function indent(s: string, level: integer) -> string {
    let prefix = strings::repeat("  ", level)
    return "\n" + prefix + strings::replace_all(s, "\n", "\n" + prefix)
}

export function (d: Desc).string() -> string {
    let sb: strings::Builder = strings::Builder {}
    sb.write_string("Desc{")
    sb.write_string(indent("Brief:", 1))
    sb.write_string(indent(d.brief.string(), 2))
    sb.write_string(indent("Authored:", 1))
    sb.write_string(indent(d.authored.string(), 2))
    sb.write_string("\n}")
    return sb.string()
}

export function (b: Brief).string() -> string {
    let sb: strings::Builder = strings::Builder {}
    sb.write_string("Brief{")
    sb.write_string(indent("Para:", 1))
    for p in b.para {
        sb.write_string(indent(p.string(), 2))
    }
    sb.write_string("\n}")
    return sb.string()
}

export function (a: Authored).string() -> string {
    let sb: strings::Builder = strings::Builder {}
    sb.write_string("Authored{")
    sb.write_string(indent("Paragraphs:", 1))
    for p in a.paragraphs {
        sb.write_string(indent(p.string(), 2))
    }
    sb.write_string("\n}")
    return sb.string()
}

export function (p: Para).string() -> string {
    let sb: strings::Builder = strings::Builder {}
    sb.write_string("Para{")
    sb.write_string(indent("Text: " + p.text, 1))
    sb.write_string("\n}")
    return sb.string()
}

export function (ps: PsSection).string() -> string {
    let sb: strings::Builder = strings::Builder {}
    sb.write_string("PsSection{")
    sb.write_string(indent("Ps:", 1))
    for p in ps.ps {
        sb.write_string(indent(p.string(), 2))
    }
    sb.write_string("\n}")
    return sb.string()
}

export function (p: Ps).string() -> string {
    let sb: strings::Builder = strings::Builder {}
    sb.write_string("Ps{")
    for t in p.ps_text {
        sb.write_string(indent("PSText: " + t, 1))
    }
    sb.write_string("\n}")
    return sb.string()
}

export function (ta: TextA).string() -> string {
    let sb: strings::Builder = strings::Builder {}
    sb.write_string("TextA{")
    sb.write_string(indent("Value: " + ta.value, 1))
    if ta.link != "" {
        sb.write_string(indent("Link: " + ta.link, 1))
    }
    sb.write_string("\n}")
    return sb.string()
}
