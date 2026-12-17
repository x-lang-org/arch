// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module ppc64asm

import fmt
import strings

// A BitField is a bit-field in a 32-bit word.
// Bits are counted from 0 from the MSB to 31 as the LSB.
export struct BitField {
    export offs: uint8 `json:"Offs"`,
    export bits: uint8 `json:"Bits"`,
    export word: uint8 `json:"Word"`,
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
export function (b: BitField).parse(i: [uint32; 2]) -> uint32 {
    if (b.bits > 32) or (b.bits == 0) or (b.offs > 31) or ((b.offs + b.bits) > 32) {
        panic(fmt::sprintf("invalid bitfiled %v", b))
    }
    return (i[b.word] >> (32 - b.offs - b.bits)) & ((1 << b.bits) - 1)
}

// ParseSigned extracts the bitfield b from i, and return it as a signed integer.
// ParseSigned will panic if b is invalid.
export function (b: BitField).parse_signed(i: [uint32; 2]) -> int32 {
    let u = (b.parse(i) as int32)
    return (u << (32 - b.bits)) >> (32 - b.bits)
}

// BitFields is a series of BitFields representing a single number.
export type BitFields = [BitField]

export function (bs: BitFields).string() -> string {
    let mutable ss = ([string])::with_length(bs.length())
    for (i, bf) in bs {
        ss[i] = bf.string()
    }
    return fmt::sprintf("<%s>", strings::join(ss, "|"))
}

export function (bs: &BitFields).append(b: BitField) {
    *bs = (*bs).appending(b)
}

// parse extracts the bitfields from i, concatenate them and return the result
// as an unsigned integer and the total length of all the bitfields.
// parse will panic if any bitfield in b is invalid, but it doesn't check if
// the sequence of bitfields is reasonable.
function (bs: BitFields).parse_1(i: [uint32; 2]) -> (uint64, uint8) {
    let mutable u: uint64 = 0
    _ = u
    let mutable bits: uint8 = 0
    _ = bits
    for b in bs {
        u = (u << b.bits) | (b.parse(i) as uint64)
        bits += b.bits
    }
    return (u, bits)
}

// Parse extracts the bitfields from i, concatenate them and return the result
// as an unsigned integer. Parse will panic if any bitfield in b is invalid.
export function (bs: BitFields).parse(i: [uint32; 2]) -> uint64 {
    let (u, _) = bs.parse_1(i)
    return u
}

// ParseSigned extracts the bitfields from i, concatenate them and return the result
// as a signed integer. Parse will panic if any bitfield in b is invalid.
export function (bs: BitFields).parse_signed(i: [uint32; 2]) -> int64 {
    let (u, l) = bs.parse_1(i)
    return ((u as int64) << (64 - l)) >> (64 - l)
}

// Count the number of bits in the aggregate BitFields
export function (bs: BitFields).num_bits() -> integer {
    let mutable num = 0
    for b in bs {
        num += (b.bits as integer)
    }
    return num
}
