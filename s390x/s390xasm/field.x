// Copyright 2024 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module s390xasm

import fmt

// A BitField is a bit-field in a 64-bit double word.
// Bits are counted from 0 from the MSB to 63 as the LSB.
export struct BitField {
    export offs: uint8 `json:"Offs"`,
    export bits: uint8 `json:"Bits"`,
}

export function (b: BitField).string() -> string {
    if b.bits > 1 {
        return fmt::sprintf("[%d:%d]", b.offs, ((b.offs + b.bits) as integer) - 1)
    } else if b.bits == 1 {
        return fmt::sprintf("[%d]", b.offs)
    } else {
        return fmt::sprintf("[%d, len=0]", b.offs)
    }
}

// Parse extracts the bitfield b from i, and return it as an unsigned integer.
// Parse will panic if b is invalid.
export function (b: BitField).parse(i: uint64) -> uint64 {
    if (b.bits > 64) or (b.bits == 0) or (b.offs > 63) or ((b.offs + b.bits) > 64) {
        panic(fmt::sprintf("invalid bitfiled %v", b))
    }
    if b.bits == 20 {
        return ((((i >> (64 - b.offs - b.bits)) & ((1 << 8) - 1)) << 12) | ((i >> ((64 - b.offs - b.bits) + 8)) & 0xFFF))
    } else {
        return (i >> (64 - b.offs - b.bits)) & ((1 << b.bits) - 1)
    }
}

// ParseSigned extracts the bitfield b from i, and return it as a signed integer.
// ParseSigned will panic if b is invalid.
export function (b: BitField).parse_signed(i: uint64) -> int64 {
    let u = (b.parse(i) as int64)
    return (u << (64 - b.bits)) >> (64 - b.bits)
}
