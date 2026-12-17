// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module arm64asm

import math.rand
import testing

function decode_gnu(w: uint32) -> (string, Error) {
    let (inst, err) = decode(([byte]) { (w as byte), ((w >> 8) as byte), ((w >> 16) as byte), ((w >> 24) as byte) })
    if err != nil {
        return ("", err)
    }
    return (gnu_syntax(inst), nil)
}

// The classes are numbered from 1 and every one of them is some form's.
export function test_sve_guards_classes(t: &testing::T) {
    if sve_reject == nil {
        t.fatal("sveReject is not installed")
    }
    if sve_rejected(0, 0xffffffff) {
        t.error("sveRejected rejects class 0, which means no constraint")
    }
    let mutable n = 0
    for f in sve_forms {
        n = max(n, (f.reject as integer))
    }
    let mutable used = ([boolean])::with_length(n + 1)
    for f_1 in sve_forms {
        used[f_1.reject] = true
    }
    {
        let mutable c = 1
        while c <= n {
            if not used[c] {
                t.errorf("no form has reject class %d", c)
            }
            c += 1
        }
    }
    if n == 0 {
        t.error("no form has a reject class")
    }
}

// Each word below matches the encoding of a form and is declared invalid by the
// decode pseudocode of the ARM manual, for a reason the dispatch table cannot
// see because it is in a variable field. Without the constraints the decoder
// prints it as if it were an instruction.
export function test_sve_guards_reject(t: &testing::T) {
    let tests = ([struct { bad: uint32, good: uint32, good_text: string, why: string }]) { struct { bad: uint32, good: uint32, good_text: string, why: string } { bad: 0x2520e48e, good: 0x2520c48e, good_text: "add z14.b, z14.b, #36", why: "a shifted immediate needs a size above '00'" }, struct { bad: uint32, good: uint32, good_text: string, why: string } { bad: 0x4564a267, good: 0x4524a267, good_text: "histseg z7.b, z19.b, z4.b", why: "HISTSEG has only the byte size: size != '00'" }, struct { bad: uint32, good: uint32, good_text: string, why: string } { bad: 0x45926b0a, good: 0x45126b0a, good_text: "pmullb z10.q, z24.d, z18.d", why: "size[0] == '0' is reserved in PMULLB's <T> form" }, struct { bad: uint32, good: uint32, good_text: string, why: string } { bad: 0x841fde84, good: 0x840fde84, good_text: "prfb pldl3keep, p7, [x20,x15]", why: "Rm == '11111' is reserved in a scalar-plus-scalar prefetch" } }
    for tc in tests {
        {
            let (got, err) = decode_gnu(tc.good)
            if (err != nil) or (got != tc.good_text) {
                t.errorf("Decode(%#08x) = %q, %v; want %q", tc.good, got, err, tc.good_text)
            }
        }
        {
            let (got_1, err_1) = decode_gnu(tc.bad)
            if err_1 == nil {
                t.errorf("Decode(%#08x) = %q, want an error (%s)", tc.bad, got_1, tc.why)
            }
        }
        let old = sve_reject
        sve_reject = nil
        let (_, err_2) = decode_gnu(tc.bad)
        sve_reject = old
        if err_2 != nil {
            t.errorf("Decode(%#08x) without the constraints = %v, want it decoded (%s)", tc.bad, err_2, tc.why)
        }
    }
}

// A constraint takes out some words of a form, not all of them: a form that every
// word is rejected from would be dead, and the oracle would still not see it if
// its pins happened to be absent.
export function test_sve_guards_leave_every_form_alive(t: &testing::T) {
    let rng = rand::new(rand::new_source(1))
    let mutable rejecting = 0
    for (i, f) in sve_forms {
        let (mutable alive, mutable rejects) = (false, false)
        {
            let mutable k = 0
            while (k < 4096) and not (alive and rejects) {
                if (f.reject != 0) and sve_rejected((f.reject as integer), f.value | (rng.uint32() & ~(f.mask as uint32))) {
                    rejects = true
                } else {
                    alive = true
                }
                k += 1
            }
        }
        if not alive {
            t.errorf("form %d (%s) rejects every word it matches", i, sve_op_arm[f.op])
        }
        if rejects {
            rejecting += 1
        }
    }
    if rejecting < 100 {
        t.errorf("only %d forms reject any word; the constraints are not doing their work", rejecting)
    }
}
