// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module xeddata

import encoding.json
import strings

// An Object is a single "dec/enc-instruction" XED object from datafiles.
//
// Field names and their comments are borrowed from Intel XED
// engineering notes (see "$XED/misc/engineering-notes.txt").
//
// Field values are always trimmed (i.e. no leading/trailing whitespace).
//
// Missing optional members are expressed with an empty string.
//
// Object contains multiple Inst elements that represent concrete
// instruction with encoding pattern and operands description.
export struct Object {
    export pos: Pos `json:"Pos"`,
    export iclass: string `json:"Iclass"`,
    export disasm: string `json:"Disasm"`,
    export disasm_intel: string `json:"DisasmIntel"`,
    export disasm_attsv: string `json:"DisasmATTSV"`,
    export attributes: string `json:"Attributes"`,
    export uname: string `json:"Uname"`,
    export cpl: string `json:"CPL"`,
    export category: string `json:"Category"`,
    export extension: string `json:"Extension"`,
    export exceptions: string `json:"Exceptions"`,
    export isa_set: string `json:"ISASet"`,
    export flags: string `json:"Flags"`,
    export comment: string `json:"Comment"`,
    export version: string `json:"Version"`,
    export real_opcode: string `json:"RealOpcode"`,
    export insts: [&Inst] `json:"Insts"`,
}

// Inst represents a single instruction template.
//
// Some templates contain expandable (macro) pattern and operands
// which tells that there are more than one real instructions
// that are expressed by the template.
export struct Inst {
    export &Object,
    export pos: Pos `json:"Pos"`,
    export index: integer `json:"Index"`,
    export pattern: string `json:"Pattern"`,
    export operands: string `json:"Operands"`,
    export iform: string `json:"Iform"`,
}

// Opcode returns instruction name or empty string,
// if appropriate Object fields are not initialized.
export function (o: &Object).opcode() -> string {
    when {
        (o.iclass != "") => {
            return o.iclass
        }
        (o.disasm != "") => {
            return o.disasm
        }
        (o.disasm_intel != "") => {
            return o.disasm_intel
        }
        (o.disasm_attsv != "") => {
            return o.disasm_attsv
        }
        (o.uname != "") => {
            return o.uname
        }
    }
    return ""
}

// HasAttribute checks that o has attribute with specified name.
// Note that check is done at "word" level, substring names will not match.
export function (o: &Object).has_attribute(name: string) -> boolean {
    return contains_word(o.attributes, name)
}

// String returns pretty-printed inst representation.
//
// Outputs valid JSON string. This property is
// not guaranteed to be preserved.
export function (inst: &Inst).string() -> string {
    struct FlatObject {
        export iclass: string `json:"Iclass"`,
        export disasm: string `json:"Disasm,omitempty"`,
        export disasm_intel: string `json:"DisasmIntel,omitempty"`,
        export disasm_attsv: string `json:"DisasmATTSV,omitempty"`,
        export attributes: string `json:"Attributes,omitempty"`,
        export uname: string `json:"Uname,omitempty"`,
        export cpl: string `json:"CPL"`,
        export category: string `json:"Category"`,
        export extension: string `json:"Extension"`,
        export exceptions: string `json:"Exceptions,omitempty"`,
        export isa_set: string `json:"ISASet,omitempty"`,
        export flags: string `json:"Flags,omitempty"`,
        export comment: string `json:"Comment,omitempty"`,
        export version: string `json:"Version,omitempty"`,
        export real_opcode: string `json:"RealOpcode,omitempty"`,
        export pattern: string `json:"Pattern"`,
        export operands: string `json:"Operands"`,
        export iform: string `json:"Iform,omitempty"`,
    }
    let flat = FlatObject { iclass: inst.iclass, disasm: inst.disasm, disasm_intel: inst.disasm_intel, disasm_attsv: inst.disasm_attsv, attributes: inst.attributes, uname: inst.uname, cpl: inst.cpl, category: inst.category, extension: inst.extension, exceptions: inst.exceptions, isa_set: inst.isa_set, flags: inst.flags, comment: inst.comment, version: inst.version, real_opcode: inst.real_opcode, pattern: inst.pattern, operands: inst.operands, iform: inst.iform }
    let (b, err) = json::marshal_indent(flat, "", "  ")
    if err != nil {
        panic(err)
    }
    return (b as string)
}

// ExpandStates returns a copy of s where all state macros
// are expanded.
// This requires db "states" to be loaded.
export function expand_states(db: &Database, s: string) -> string {
    let substs = db.states
    let mutable parts = strings::fields(s)
    for i in 0..<parts.length() {
        {
            let repl = substs[parts[i]]
            if repl != "" {
                parts[i] = repl
            }
        }
    }
    return strings::join(parts, " ")
}

// containsWord searches for whole word match in s.
function contains_word(s: string, word: string) -> boolean {
    let i = strings::index(s, word)
    if i == -1 {
        return false
    }
    let left_ok = (i == 0) or (s[i - 1] == ' ')
    let rigth_ok = ((i + word.length()) == s.length()) or (s[i + word.length()] == ' ')
    return left_ok and rigth_ok
}
