// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module arm64asm

import fmt
import strings

// The SVE scalable vector registers (Z), predicate registers (P) and
// predicate-as-counter registers (PN).
export const Z0: Reg = V31 + 1 + 0
export const Z1: Reg = V31 + 1 + 1
export const Z2: Reg = V31 + 1 + 2
export const Z3: Reg = V31 + 1 + 3
export const Z4: Reg = V31 + 1 + 4
export const Z5: Reg = V31 + 1 + 5
export const Z6: Reg = V31 + 1 + 6
export const Z7: Reg = V31 + 1 + 7
export const Z8: Reg = V31 + 1 + 8
export const Z9: Reg = V31 + 1 + 9
export const Z10: Reg = V31 + 1 + 10
export const Z11: Reg = V31 + 1 + 11
export const Z12: Reg = V31 + 1 + 12
export const Z13: Reg = V31 + 1 + 13
export const Z14: Reg = V31 + 1 + 14
export const Z15: Reg = V31 + 1 + 15
export const Z16: Reg = V31 + 1 + 16
export const Z17: Reg = V31 + 1 + 17
export const Z18: Reg = V31 + 1 + 18
export const Z19: Reg = V31 + 1 + 19
export const Z20: Reg = V31 + 1 + 20
export const Z21: Reg = V31 + 1 + 21
export const Z22: Reg = V31 + 1 + 22
export const Z23: Reg = V31 + 1 + 23
export const Z24: Reg = V31 + 1 + 24
export const Z25: Reg = V31 + 1 + 25
export const Z26: Reg = V31 + 1 + 26
export const Z27: Reg = V31 + 1 + 27
export const Z28: Reg = V31 + 1 + 28
export const Z29: Reg = V31 + 1 + 29
export const Z30: Reg = V31 + 1 + 30
export const Z31: Reg = V31 + 1 + 31
export const P0: Reg = V31 + 1 + 32
export const P1: Reg = V31 + 1 + 33
export const P2: Reg = V31 + 1 + 34
export const P3: Reg = V31 + 1 + 35
export const P4: Reg = V31 + 1 + 36
export const P5: Reg = V31 + 1 + 37
export const P6: Reg = V31 + 1 + 38
export const P7: Reg = V31 + 1 + 39
export const P8: Reg = V31 + 1 + 40
export const P9: Reg = V31 + 1 + 41
export const P10: Reg = V31 + 1 + 42
export const P11: Reg = V31 + 1 + 43
export const P12: Reg = V31 + 1 + 44
export const P13: Reg = V31 + 1 + 45
export const P14: Reg = V31 + 1 + 46
export const P15: Reg = V31 + 1 + 47
export const PN0: Reg = V31 + 1 + 48
export const PN1: Reg = V31 + 1 + 49
export const PN2: Reg = V31 + 1 + 50
export const PN3: Reg = V31 + 1 + 51
export const PN4: Reg = V31 + 1 + 52
export const PN5: Reg = V31 + 1 + 53
export const PN6: Reg = V31 + 1 + 54
export const PN7: Reg = V31 + 1 + 55
export const PN8: Reg = V31 + 1 + 56
export const PN9: Reg = V31 + 1 + 57
export const PN10: Reg = V31 + 1 + 58
export const PN11: Reg = V31 + 1 + 59
export const PN12: Reg = V31 + 1 + 60
export const PN13: Reg = V31 + 1 + 61
export const PN14: Reg = V31 + 1 + 62
export const PN15: Reg = V31 + 1 + 63

// sveRegString returns the spelling of r if it is one of the SVE register
// files, and "" otherwise.
function sve_reg_string(r: Reg) -> string {
    when {
        ((Z0 <= r) and (r <= Z31)) => {
            return fmt::sprintf("Z%d", ((r - Z0) as integer))
        }
        ((P0 <= r) and (r <= P15)) => {
            return fmt::sprintf("P%d", ((r - P0) as integer))
        }
        ((PN0 <= r) and (r <= PN15)) => {
            return fmt::sprintf("PN%d", ((r - PN0) as integer))
        }
    }
    return ""
}

// fileBase returns the first register of r's register file. Register lists
// wrap within a file, so a list of Z registers must expand from Z0 and not
// from V0.
function file_base(r: Reg) -> Reg {
    when {
        ((Z0 <= r) and (r <= Z31)) => {
            return Z0
        }
        ((P0 <= r) and (r <= P15)) => {
            return P0
        }
        ((PN0 <= r) and (r <= PN15)) => {
            return PN0
        }
    }
    return V0
}

// fileSize returns the number of registers in r's file, which is the modulus
// a register list wraps at.
function file_size(r: Reg) -> uint16 {
    if (P0 <= r) and (r <= PN15) {
        return 16
    }
    return 32
}

// The SVE arrangement qualifiers. SVE also uses eight of the NEON
// arrangements: ".B", ".H", ".S" and ".D" for the elements of a Z register, and
// ".16B", ".8H", ".4S" and ".2D" for the SIMD&FP destination of quadword
// reductions such as ADDQV. ArrangementM and ArrangementZ are the merging and
// zeroing predication qualifiers, which ARM writes "P4/M" and "P4/Z".
// ArrangementQ is the plain quadword element, ".Q"; NEON only has
// Arrangement1Q. The values start at 64 to stay clear of the NEON ones.
export const ARRANGEMENT_M: Arrangement = 64 + 0
export const ARRANGEMENT_Z: Arrangement = 64 + 1
export const ARRANGEMENT_Q: Arrangement = 64 + 2

// sveArrangementString returns the spelling of a if it is an SVE-only
// arrangement, and "" otherwise.
function sve_arrangement_string(a: Arrangement) -> string {
    when a is {
        ARRANGEMENT_M => {
            return "/M"
        }
        ARRANGEMENT_Z => {
            return "/Z"
        }
        ARRANGEMENT_Q => {
            return ".Q"
        }
    }
    return ""
}

// sveRangeBit is set in the cnt field of RegisterWithArrangement and
// RegisterWithArrangementAndIndex, the number of registers in a list, to mark a
// list that the Go assembler spells as a range ([Z22.B-Z23.B]) rather than
// enumerated ([Z22.B, Z23.B]). The count alone cannot tell the two apart at 2.
//
// The marker rides in cnt because both types are built with positional struct
// literals at hundreds of sites in decode.go, so adding a field would touch
// every one of them. NEON never counts above 4, so the top bit is free.
const SVE_RANGE_BIT: uint8 = 0x80

// listCount splits a cnt field into the register count and the range marker.
function list_count(cnt: uint8) -> (uint8, boolean) {
    return (cnt & ~(SVE_RANGE_BIT as uint8), (cnt & SVE_RANGE_BIT) != 0)
}

// sveListString renders a list of cnt registers starting at r in GNU syntax.
//
// The range marker is deliberately not consulted: it distinguishes two
// spellings in Go syntax, and GNU syntax decides by count alone. A pair is
// enumerated, three or more registers are a range, and a group that wraps past
// the end of its file is enumerated again because "z30.b - z0.b" reads as an
// empty range. This is the stock NEON printer's rule and LLVM's, although GNU
// objdump prints a pair of SVE registers as a range.
function sve_list_string(r: Reg, a: Arrangement, cnt: uint8) -> string {
    let (base, size) = (file_base(r), file_size(r))
    let at = function(i: integer) -> string {
        let cur = base + (((((r as uint16) - (base as uint16)) + (i as uint16)) % size) as Reg)
        return cur.string() + a.string()
    }
    if cnt <= 1 {
        return "{ " + at(0) + " }"
    }
    if (cnt > 2) and (((cnt as uint16) + (((r as uint16) - (base as uint16)) % size)) <= size) {
        return "{ " + at(0) + " - " + at((cnt as integer) - 1) + " }"
    }
    let mutable parts = ([string])::with_length(cnt)
    for i_1 in 0..<parts.length() {
        parts[i_1] = at(i_1)
    }
    return "{ " + strings::join(parts, ", ") + " }"
}

// An ImmSigned is a signed immediate operand, printed "#-2". Imm64 always
// renders unsigned, and nothing in the base or NEON sets needs a signed
// immediate that is not a memory offset. SVE does (INDEX, ADDVL, RDVL, CPY).
export type ImmSigned = int64

function (self_recv: ImmSigned).is_arg() {
}

export function (i: ImmSigned).string() -> string {
    return fmt::sprintf("#%d", (i as int64))
}

// A MemScaledVL is a memory reference whose immediate offset is counted in
// multiples of the vector length: [Xn, #imm, MUL VL]. The offset is always
// printed, including zero, because that addressing mode has no bare form.
export struct MemScaledVL {
    export base: RegSP `json:"Base"`,
    export imm: int32 `json:"Imm"`,
}

function (self_recv: MemScaledVL).is_arg() {
}

export function (m: MemScaledVL).string() -> string {
    return fmt::sprintf("[%s, #%d, MUL VL]", m.base, m.imm)
}

// A MemVectorBase is a memory reference whose base is a vector register:
// [Zn.<T>{, #imm}]. MemImmediate.Base is a RegSP, which means "a general
// purpose register where 31 is the stack pointer".
export struct MemVectorBase {
    export base: Reg `json:"Base"`,
    export arr: Arrangement `json:"Arr"`,
    export imm: int32 `json:"Imm"`,
}

function (self_recv: MemVectorBase).is_arg() {
}

export function (m: MemVectorBase).string() -> string {
    if m.imm == 0 {
        return fmt::sprintf("[%s%s]", m.base, m.arr)
    }
    return fmt::sprintf("[%s%s, #%d]", m.base, m.arr, m.imm)
}

// A MemVectorIndex is a memory reference whose index is a vector register,
// with the arrangement on the index: [Xn, Zm.<T>{, <extend> {#amount}}].
// The base may itself be a vector (ADR), so it carries an optional
// arrangement too. Extend is zero when there is no extend or shift, and
// Amount is omitted from the spelling when it is zero.
//
// A general purpose base is spelled as RegSP, so register 31 is SP and not XZR.
export struct MemVectorIndex {
    export base: Reg `json:"Base"`,
    export base_arr: Arrangement `json:"BaseArr"`,
    export index: Reg `json:"Index"`,
    export idx_arr: Arrangement `json:"IdxArr"`,
    export extend: ExtShift `json:"Extend"`,
    export amount: uint8 `json:"Amount"`,
}

function (self_recv: MemVectorIndex).is_arg() {
}

export function (m: MemVectorIndex).string() -> string {
    let mutable base = m.base.string() + m.base_arr.string()
    if m.base <= XZR {
        base = (m.base as RegSP).string()
    }
    let mutable s = fmt::sprintf("[%s, %s%s", base, m.index, m.idx_arr)
    if m.extend != (0 as ExtShift) {
        s += ", " + m.extend.string()
        if m.amount != 0 {
            s += fmt::sprintf(" #%d", m.amount)
        }
    }
    return s + "]"
}

// A VLGroup is the vector group size of a multi-vector instruction, "vlx2" or
// "vlx4".
export type VLGroup = uint8

export const V_LX2: VLGroup = 2
export const V_LX4: VLGroup = 4

function (self_recv: VLGroup).is_arg() {
}

export function (v: VLGroup).string() -> string {
    return fmt::sprintf("vlx%d", (v as uint8))
}
