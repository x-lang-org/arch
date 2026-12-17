// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module xmlspec

import encoding.xml

// DocVar represents a <docvar> element, storing document metadata like "isa" or "mnemonic".
export struct DocVar {
    export key: string `xml:"key,attr" json:"Key"`,
    export value: string `xml:"value,attr" json:"Value"`,
}

// C represents a <c> element within a register diagram box, specifying bit content or a named field.
export struct C {
    export value: string `xml:",chardata" json:"Value"`,
    export col_span: string `xml:"colspan,attr" json:"ColSpan"`,
}

// Box represents a <box> element in a register diagram, describing a specific bitfield.
export struct Box {
    export hi_bit: string `xml:"hibit,attr" json:"HiBit"`,
    export name: string `xml:"name,attr" json:"Name"`,
    export cs: [C] `xml:"c" json:"Cs"`,
}

// TextA represents a <text> or <a> element within an assembly template.
export struct TextA {
    export value: string `xml:",chardata" json:"Value"`,
    export link: string `xml:"link,attr" json:"Link"`,
}

// AsmTemplate represents an <asmtemplate> element, defining the syntax of the instruction.
export struct AsmTemplate {
    export text_a: [TextA] `xml:",any" json:"TextA"`,
}

// RegDiagram represents a <regdiagram> element, detailing the bit layout of an encoding.
export struct RegDiagram {
    export boxes: [Box] `xml:"box" json:"Boxes"`,
    export ps_name: string `xml:"psname,attr" json:"PsName"`,
}

// Encoding represents an <encoding> element for a specific instruction variant.
export struct Encoding {
    export name: string `xml:"name,attr" json:"Name"`,
    export doc_vars: [DocVar] `xml:"docvars>docvar" json:"DocVars"`,
    export boxes: [Box] `xml:"box" json:"Boxes"`,
    export asm_template: AsmTemplate `xml:"asmtemplate" json:"AsmTemplate"`,
}

export struct ArchVariant {
    export feature: string `xml:"feature,attr" json:"Feature"`,
}

// Iclass represents an <iclass> element, grouping instruction encodings that share a register diagram.
export struct Iclass {
    export name: string `xml:"name,attr" json:"Name"`,
    export doc_vars: [DocVar] `xml:"docvars>docvar" json:"DocVars"`,
    export arch_variants: [ArchVariant] `xml:"arch_variant" json:"ArchVariants"`,
    export reg_diagram: RegDiagramParsed `xml:"regdiagram" json:"RegDiagram"`,
    export encodings: [EncodingParsed] `xml:"encoding" json:"Encodings"`,
    export ps_section: [PsSection] `xml:"ps_section" json:"PsSection"`,
}

// Classes represents a <classes> element, grouping instruction classes.
export struct Classes {
    export iclass: [Iclass] `xml:"iclass" json:"Iclass"`,
}

// Symbol represents a <symbol> element, linking an explanation to an assembly sequence symbol.
export struct Symbol {
    export value: string `xml:",chardata" json:"Value"`,
    export link: string `xml:"link,attr" json:"Link"`,
}

// Account represents an <account> element, providing a textual explanation for a symbol.
export struct Account {
    export encodedin: string `xml:"encodedin,attr" json:"Encodedin"`,
    export doc_vars: [DocVar] `xml:"docvars>docvar" json:"DocVars"`,
    export intro: string `xml:"intro>para" json:"Intro"`,
}

// Entry represents an <entry> element, defining a single cell in a definition table.
export struct Entry {
    export value: string `xml:",chardata" json:"Value"`,
    export class: string `xml:"class,attr" json:"Class"`,
}

// Row represents a <row> element within a table header or body.
export struct Row {
    export entries: [Entry] `xml:"entry" json:"Entries"`,
}

// THead represents a <thead> element, containing the table header.
export struct THead {
    export row: Row `xml:"row" json:"Row"`,
}

// TBody represents a <tbody> element, containing the table body.
export struct TBody {
    export row: [Row] `xml:"row" json:"Row"`,
}

// TGroup represents a <tgroup> element, defining the column and row groups of a table.
export struct TGroup {
    export t_head: THead `xml:"thead" json:"THead"`,
    export t_body: TBody `xml:"tbody" json:"TBody"`,
}

// Table represents a <table> element used to explain symbol encodings.
export struct Table {
    export class: string `xml:"class,attr" json:"Class"`,
    export t_group: TGroup `xml:"tgroup" json:"TGroup"`,
}

// Definition represents a <definition> element, usually containing a table to define symbol values.
export struct Definition {
    export encodedin: string `xml:"encodedin,attr" json:"Encodedin"`,
    export intro: string `xml:"intro" json:"Intro"`,
    export table: Table `xml:"table" json:"Table"`,
}

// Explanation represents an <explanation> element for a symbol used in the assembly template.
export struct Explanation {
    export symbol: Symbol `xml:"symbol" json:"Symbol"`,
    export account: Account `xml:"account" json:"Account"`,
    export definition: Definition `xml:"definition" json:"Definition"`,
}

// Explanations represents an <explanations> element, grouping symbol explanations.
export struct Explanations {
    export scope: string `xml:"scope,attr" json:"Scope"`,
    export explanations: [Explanation] `xml:"explanation" json:"Explanations"`,
}

// Desc represents a <desc> element, containing the description of an instruction.
export struct Desc {
    export brief: Brief `xml:"brief" json:"Brief"`,
    export authored: Authored `xml:"authored" json:"Authored"`,
}

// Brief represents a <brief> element, containing a brief description.
export struct Brief {
    export para: [Para] `xml:"para" json:"Para"`,
}

// Authored represents an <authored> element, containing authored paragraphs.
export struct Authored {
    export paragraphs: [Para] `xml:"para" json:"Paragraphs"`,
}

// Para represents a <para> element, containing paragraph text.
export struct Para {
    export text: string `xml:",innerxml" json:"Text"`,
}

// PsSection represents a <ps_section> element, containing pseudocode sections.
export struct PsSection {
    export ps: [Ps] `xml:"ps" json:"Ps"`,
}

// Ps represents a <ps> element, containing pseudocode text.
export struct Ps {
    export ps_text: [string] `xml:"pstext" json:"PSText"`,
    export raw: string `xml:",innerxml" json:"Raw"`,
}

// Instruction represents the root <instructionsection> element of an instruction XML specification.
export struct Instruction {
    export xml_name: xml::Name `xml:"instructionsection" json:"XMLName"`,
    export title: string `xml:"title,attr" json:"Title"`,
    export desc: Desc `xml:"desc" json:"Desc"`,
    export type: string `xml:"type,attr" json:"Type"`,
    export doc_vars: [DocVar] `xml:"docvars>docvar" json:"DocVars"`,
    export classes: Classes `xml:"classes" json:"Classes"`,
    export explanations: Explanations `xml:"explanations" json:"Explanations"`,
    export ps_sections: [PsSection] `xml:"ps_section" json:"PsSections"`,
}
