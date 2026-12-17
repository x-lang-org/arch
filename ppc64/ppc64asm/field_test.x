// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module ppc64asm

import testing

function panic_or_not(f: () -> unit) -> boolean {
    let mutable panicked: boolean = false
    function() {
        defer function() {
            {
                let err = recover()
                if err != nil {
                    panicked = true
                }
            }
        }()
        f()
        panicked = false
        return
    }()
    return panicked
}

export function test_bit_field(t: &testing::T) {
    let tests = ([struct { b: BitField, i: uint32, u: uint32, s: int32, fail: boolean }]) { struct { b: BitField, i: uint32, u: uint32, s: int32, fail: boolean } { b: BitField { offs: 0, bits: 0, word: 0 }, i: 0, u: 0, s: 0, fail: true }, struct { b: BitField, i: uint32, u: uint32, s: int32, fail: boolean } { b: BitField { offs: 31, bits: 2, word: 0 }, i: 0, u: 0, s: 0, fail: true }, struct { b: BitField, i: uint32, u: uint32, s: int32, fail: boolean } { b: BitField { offs: 31, bits: 1, word: 0 }, i: 1, u: 1, s: -1, fail: false }, struct { b: BitField, i: uint32, u: uint32, s: int32, fail: boolean } { b: BitField { offs: 29, bits: 2, word: 0 }, i: 0 << 1, u: 0, s: 0, fail: false }, struct { b: BitField, i: uint32, u: uint32, s: int32, fail: boolean } { b: BitField { offs: 29, bits: 2, word: 0 }, i: 1 << 1, u: 1, s: 1, fail: false }, struct { b: BitField, i: uint32, u: uint32, s: int32, fail: boolean } { b: BitField { offs: 29, bits: 2, word: 0 }, i: 2 << 1, u: 2, s: -2, fail: false }, struct { b: BitField, i: uint32, u: uint32, s: int32, fail: boolean } { b: BitField { offs: 29, bits: 2, word: 0 }, i: 3 << 1, u: 3, s: -1, fail: false }, struct { b: BitField, i: uint32, u: uint32, s: int32, fail: boolean } { b: BitField { offs: 0, bits: 32, word: 0 }, i: (1 << 32) - 1, u: (1 << 32) - 1, s: -1, fail: false }, struct { b: BitField, i: uint32, u: uint32, s: int32, fail: boolean } { b: BitField { offs: 16, bits: 3, word: 0 }, i: 1 << 15, u: 4, s: -4, fail: false } }
    for (i, tst) in tests {
        let mutable ou: uint32 = 0
        let mutable os: int32 = 0
        let failed = panic_or_not(function() {
            ou = tst.b.parse(([uint32; 2]) { tst.i })
            os = tst.b.parse_signed(([uint32; 2]) { tst.i })
        })
        if failed != tst.fail {
            t.errorf("case %d: %v: fail test failed, got %v, expected %v", i, tst.b, failed, tst.fail)
            continue
        }
        if ou != tst.u {
            t.errorf("case %d: %v.Parse(%d) returned %d, expected %d", i, tst.b, tst.i, ou, tst.u)
            continue
        }
        if os != tst.s {
            t.errorf("case %d: %v.ParseSigned(%d) returned %d, expected %d", i, tst.b, tst.i, os, tst.s)
        }
    }
}

export function test_bit_fields(t: &testing::T) {
    let tests = ([struct { b: BitFields, i: [uint32; 2], u: uint64, s: int64, nb: integer, fail: boolean }]) { struct { b: BitFields, i: [uint32; 2], u: uint64, s: int64, nb: integer, fail: boolean } { b: BitFields { BitField { offs: 0, bits: 0, word: 1 } }, i: ([uint32; 2]) { 0, 0 }, u: 0, s: 0, nb: 0, fail: true }, struct { b: BitFields, i: [uint32; 2], u: uint64, s: int64, nb: integer, fail: boolean } { b: BitFields { BitField { offs: 31, bits: 2, word: 1 } }, i: ([uint32; 2]) { 0, 0 }, u: 0, s: 0, nb: 2, fail: true }, struct { b: BitFields, i: [uint32; 2], u: uint64, s: int64, nb: integer, fail: boolean } { b: BitFields { BitField { offs: 31, bits: 1, word: 1 } }, i: ([uint32; 2]) { 0, 1 }, u: 1, s: -1, nb: 1, fail: false }, struct { b: BitFields, i: [uint32; 2], u: uint64, s: int64, nb: integer, fail: boolean } { b: BitFields { BitField { offs: 29, bits: 2, word: 1 } }, i: ([uint32; 2]) { 0, 0 << 1 }, u: 0, s: 0, nb: 2, fail: false }, struct { b: BitFields, i: [uint32; 2], u: uint64, s: int64, nb: integer, fail: boolean } { b: BitFields { BitField { offs: 29, bits: 2, word: 1 } }, i: ([uint32; 2]) { 0, 1 << 1 }, u: 1, s: 1, nb: 2, fail: false }, struct { b: BitFields, i: [uint32; 2], u: uint64, s: int64, nb: integer, fail: boolean } { b: BitFields { BitField { offs: 29, bits: 2, word: 1 } }, i: ([uint32; 2]) { 0, 2 << 1 }, u: 2, s: -2, nb: 2, fail: false }, struct { b: BitFields, i: [uint32; 2], u: uint64, s: int64, nb: integer, fail: boolean } { b: BitFields { BitField { offs: 29, bits: 2, word: 1 } }, i: ([uint32; 2]) { 0, 3 << 1 }, u: 3, s: -1, nb: 2, fail: false }, struct { b: BitFields, i: [uint32; 2], u: uint64, s: int64, nb: integer, fail: boolean } { b: BitFields { BitField { offs: 0, bits: 32, word: 1 } }, i: ([uint32; 2]) { 0, (1 << 32) - 1 }, u: (1 << 32) - 1, s: -1, nb: 32, fail: false }, struct { b: BitFields, i: [uint32; 2], u: uint64, s: int64, nb: integer, fail: boolean } { b: BitFields { BitField { offs: 16, bits: 3, word: 1 } }, i: ([uint32; 2]) { 0, 1 << 15 }, u: 4, s: -4, nb: 3, fail: false }, struct { b: BitFields, i: [uint32; 2], u: uint64, s: int64, nb: integer, fail: boolean } { b: BitFields { BitField { offs: 16, bits: 16, word: 0 }, BitField { offs: 16, bits: 16, word: 1 } }, i: ([uint32; 2]) { 0x8016, 0x32 }, u: 0x80160032, s: -0x7FE9FFCE, nb: 32, fail: false }, struct { b: BitFields, i: [uint32; 2], u: uint64, s: int64, nb: integer, fail: boolean } { b: BitFields { BitField { offs: 14, bits: 18, word: 0 }, BitField { offs: 16, bits: 16, word: 1 } }, i: ([uint32; 2]) { 0x38016, 0x32 }, u: 0x380160032, s: -0x07FE9FFCE, nb: 34, fail: false } }
    for (i, tst) in tests {
        let mutable ou: uint64 = 0
        let mutable os: int64 = 0
        let mutable onb: integer = 0
        let failed = panic_or_not(function() {
            onb = tst.b.num_bits()
            ou = tst.b.parse(tst.i)
            os = tst.b.parse_signed(tst.i)
        })
        if failed != tst.fail {
            t.errorf("case %d: %v: fail test failed, got %v, expected %v", i, tst.b, failed, tst.fail)
            continue
        }
        if ou != tst.u {
            t.errorf("case %d: %v.Parse(%d) returned %d, expected %d", i, tst.b, tst.i, ou, tst.u)
            continue
        }
        if os != tst.s {
            t.errorf("case %d: %v.ParseSigned(%d) returned %d, expected %d", i, tst.b, tst.i, os, tst.s)
        }
        if onb != tst.nb {
            t.errorf("case %d: %v.NumBits() returned %d, expected %d", i, tst.b, onb, tst.nb)
        }
    }
}
