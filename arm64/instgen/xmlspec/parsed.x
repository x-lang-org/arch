// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module xmlspec

// InstructionParsed is the parsed Instruction, with additional fields for parsing status.
export struct InstructionParsed {
    export Instruction,
    export parse_error: string `json:"ParseError"`,
    file: string,
}

// bitRange represents a range of bits from lo (inclusive) to hi (exclusive)
struct BitRange {
    lo: integer,
    hi: integer,
}

// EncodingParsed is the parsed Encoding.
export struct EncodingParsed {
    export Encoding,
    export binary: uint32 `json:"Binary"`,
    export go_op: string `json:"GoOp"`,
    export operands: [Operand] `json:"Operands"`,
    export asm: string `json:"Asm"`,
    export alias: boolean `json:"Alias"`,
    export parsed: boolean `json:"Parsed"`,
    mask: uint32,
    arm64_op: string,
    class: Class,
    invalid: boolean,
    prefix: string,
    split_lo: integer,
    split_hi: integer,
    split_values: [uint32],
}

// RegDiagramParsed is the parsed RegDiagram.
export struct RegDiagramParsed {
    export RegDiagram,
    export parsed: boolean `json:"Parsed"`,
    fixed_bin: uint32,
    mask: uint32,
    var_bin: {string: BitRange},
}

// Operand is the parsed operand of the instruction.
export struct Operand {
    export name: string `json:"Name"`,
    export typ: string `json:"Typ"`,
    export elems: [Element] `json:"Elems"`,
    constraints: [string],
}

// Element represents a parsed element of an operand.
export struct Element {
    export text_exp_with_ranges: string `json:"TextExpWithRanges"`,
    encoded_in: string,
    text_exp: string,
    symbol: string,
    fixed_arng: string,
    fixed_lsl: string,
    fixed_sxtw: boolean,
    fixed_uxtw: boolean,
    fixed_mod_amt: string,
    fixed_scalar_width: integer,
    has_mod: boolean,
    is_p: boolean,
    is_z: boolean,
}

type Class = integer

export const C_NONE: Class = 0
export const C_SVE: Class = 1
export const C_SVE2: Class = 2
