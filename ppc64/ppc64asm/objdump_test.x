// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module ppc64asm

import encoding.binary
import strings
import testing

export function test_objdump_power_testdata(t: &testing::T) {
    test_objdump(t, testdata_cases(t))
}

export function test_objdump_power_manual(t: &testing::T) {
    test_objdump(t, hex_cases(t, objdump_manual_tests))
}

// objdumpManualTests holds test cases that will be run by TestObjdumpPowerManual.
// If you are debugging a few cases that turned up in a longer run, it can be useful
// to list them here and then use -run=Manual, particularly with tracing enabled.
// Note that these are byte sequences, so they must be reversed from the usual
// word presentation.
let objdump_manual_tests = "\n6d746162\n4c040000\n88000017\n"

// allowedMismatchObjdump reports whether the mismatch between text and dec
// should be allowed by the test.
function allowed_mismatch_objdump(text: string, size: integer, inst: &Inst, dec: ExtInst) -> boolean {
    if strings::contains(dec.text, ".long") {
        return true
    }
    when inst.op is {
        BC => {
            return true
        }
        DCBF | DCBT => {
            return true
        }
        MTVSRWA | MTVSRWZ | MFVSRWZ | MFVSRD | MTVSRD => {
            return true
        }
        ISEL => {
            return true
        }
        SYNC | WAIT | RFEBB => {
            return true
        }
        BL => {
            return true
        }
    }
    if dec.enc.length() >= 4 {
        _ = binary::big_endian.uint32(dec.enc[..<4])
    }
    return false
}
