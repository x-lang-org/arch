// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import strings
import "golang.org/x/arch/x86/xeddata"

// argument is a describes single instruction operand properties.
struct Argument {
    ytype: string,
    zkind: string,
}

// instruction is decoded XED instruction.
// Used to produce ytabs and optabs in later phases.
struct Instruction {
    opcode: string,
    pset: xeddata::PatternSet,
    enc: &Encoding,
    mask: &Argument,
    args: [&Argument],
    zform: string,
}

// String returns short inst printed representation.
export function (inst: &Instruction).string() -> string {
    return inst.opcode
}

// YtypeListString joins each argument Y-type and returns the result.
export function (inst: &Instruction).ytype_list_string() -> string {
    let mutable parts: [string] = nil
    for arg in inst.args {
        parts = parts.appending(arg.ytype)
    }
    return strings::join(parts, " ")
}

// ArgIndexByZkind returns first argument matching given zkind or -1.
export function (inst: &Instruction).arg_index_by_zkind(zkind: string) -> integer {
    for (i, arg) in inst.args {
        if arg.zkind == zkind {
            return i
        }
    }
    return -1
}
