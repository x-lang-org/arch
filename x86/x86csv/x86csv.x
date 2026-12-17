// Copyright 2017 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package x86csv provides means to work with "x86.csv".
// Only latest version of "x86.csv" format is supported.
//
// Terminology:
// given "OPCODE [ARGS...]" line;
// Opcode - instruction name/mnemonic/class.
// Args   - instruction operands.
// Syntax - Opcode with Args.

module x86csv

import strings

// An Inst describes single x86 instruction encoding form.
export struct Inst {
    export intel: string `json:"Intel"`,
    export go: string `json:"Go"`,
    export gnu: string `json:"GNU"`,
    export encoding: string `json:"Encoding"`,
    export mode32: string `json:"Mode32"`,
    export mode64: string `json:"Mode64"`,
    export cpuid: string `json:"CPUID"`,
    export tags: string `json:"Tags"`,
    export action: string `json:"Action"`,
    export multisize: string `json:"Multisize"`,
    export data_size: string `json:"DataSize"`,
}

// IntelOpcode returns the opcode in the Intel syntax.
export function (inst: &Inst).intel_opcode() -> string {
    return inst_opcode(inst.intel)
}

// GoOpcode returns the opcode in Go (Plan9) syntax.
export function (inst: &Inst).go_opcode() -> string {
    return inst_opcode(inst.go)
}

// GNUOpcode returns the opcode in GNU binutils (mostly AT&T) syntax.
export function (inst: &Inst).gnu_opcode() -> string {
    return inst_opcode(inst.gnu)
}

// IntelArgs returns the arguments in the Intel syntax.
export function (inst: &Inst).intel_args() -> [string] {
    return inst_args(inst.intel)
}

// GoArgs returns the arguments in Go (Plan9) syntax.
export function (inst: &Inst).go_args() -> [string] {
    return inst_args(inst.go)
}

// GNUArgs returns the arguments in GNU binutils (mostly AT&T) syntax.
export function (inst: &Inst).gnu_args() -> [string] {
    return inst_args(inst.gnu)
}

// HasTag reports whether inst tag list contains the specified tag.
export function (inst: &Inst).has_tag(tag: string) -> boolean {
    let i = strings::index(inst.tags, tag)
    if i == -1 {
        return false
    }
    let left_ok = (i == 0) or (inst.tags[i - 1] == ',')
    let rigth_ok = ((i + tag.length()) == inst.tags.length()) or (inst.tags[i + tag.length()] == ',')
    return left_ok and rigth_ok
}

// instOpcode returns the opcode from an instruction syntax.
function inst_opcode(syntax: string) -> string {
    let i = strings::index(syntax, " ")
    if i == -1 {
        return syntax
    }
    return syntax[..<i]
}

// instArgs returns the arguments from an instruction syntax.
function inst_args(syntax: string) -> [string] {
    let i = strings::index(syntax, " ")
    if i < 0 {
        return nil
    }
    let mutable args = strings::split(syntax[i + 1..], ",")
    for i_1 in 0..<args.length() {
        args[i_1] = strings::trim_space(args[i_1])
    }
    return args
}
