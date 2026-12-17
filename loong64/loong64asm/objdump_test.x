// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module loong64asm

import strconv
import strings
import testing

export function test_objdump_loong64_test_decode_gnu_syntaxdata(t: &testing::T) {
    test_objdump_loong64(t, testdata_cases(t, "gnu"))
}

export function test_objdump_loong64_test_decode_go_syntaxdata(t: &testing::T) {
    test_objdump_loong64(t, testdata_cases(t, "plan9"))
}

export function test_objdump_loong64_manual(t: &testing::T) {
    test_objdump_loong64(t, hex_cases(t, objdump_manual_tests))
}

// objdumpManualTests holds test cases that will be run by TestObjdumpLoong64Manual.
// If you are debugging a few cases that turned up in a longer run, it can be useful
// to list them here and then use -run=Manual, particularly with tracing enabled.
// Note that these are byte sequences, so they must be reversed from the usual
// word presentation.
let objdump_manual_tests = "\n00007238\n00807238\n00004003\n00100050\nac410028\nac41002a\nac41c028\nac414028\nac41402a\nac418028\nac41802a\nac397838\nacb97938\nacb97838\nac397938\nac397a38\nacb97b38\nacb97a38\nac397b38\nac110026\nac110024\nac390038\nac392038\nac390c38\nac390438\nac392438\nac390838\nac392838\nac391600\nac391400\nac391500\nac418003\n"

// allowedMismatchObjdump reports whether the mismatch between text and dec
// should be allowed by the test.
function allowed_mismatch_objdump(text: string, inst: &Inst, dec: ExtInst) -> boolean {
    let dec_text = strings::replace(dec.text, " ", ",", -1)
    let mutable decsp: [string] = strings::split(dec_text, ",")
    let num: integer = decsp.capacity()
    {
        let mutable i = 0
        while i < num {
            let dex = strings::index(decsp[i], "$r")
            let fdex = strings::index(decsp[i], "$f")
            let ddex = strings::index(decsp[i], "(")
            if ddex > 0 {
                decsp[i] = decsp[i][0..<ddex]
            }
            let xdex = strings::index(decsp[i], "0x")
            if dex >= 0 {
                let (reg, _) = strconv::atoi(decsp[i][dex + 2..])
                if (reg >= 12) and (reg <= 20) {
                    decsp[i] = strings::join(([string]) { "t", strconv::itoa(reg - 12) }, "")
                }
                if (reg >= 4) and (reg <= 11) {
                    decsp[i] = strings::join(([string]) { "a", strconv::itoa(reg - 4) }, "")
                }
                if (reg >= 23) and (reg <= 31) {
                    decsp[i] = strings::join(([string]) { "s", strconv::itoa(reg - 23) }, "")
                }
                if reg == 0 {
                    decsp[i] = strings::join(([string]) { "zero" }, "")
                }
                if reg == 1 {
                    decsp[i] = strings::join(([string]) { "ra" }, "")
                }
                if reg == 2 {
                    decsp[i] = strings::join(([string]) { "tp" }, "")
                }
                if reg == 3 {
                    decsp[i] = strings::join(([string]) { "sp" }, "")
                }
                if reg == 21 {
                    decsp[i] = strings::join(([string]) { "x" }, "")
                }
                if reg == 22 {
                    decsp[i] = strings::join(([string]) { "fp" }, "")
                }
            }
            if xdex >= 0 {
                let (parseint, _) = strconv::parse_int(decsp[i][xdex + 2..], 16, 32)
                decsp[i] = strings::join(([string]) { strconv::itoa((parseint as integer)) }, "")
            }
            if (fdex >= 0) and not strings::contains(decsp[i], "$fcc") {
                let (freg, _) = strconv::atoi(decsp[i][fdex + 2..])
                if (freg >= 0) and (freg <= 7) {
                    decsp[i] = strings::join(([string]) { "fa", strconv::itoa(freg - 0) }, "")
                }
                if (freg >= 8) and (freg <= 23) {
                    decsp[i] = strings::join(([string]) { "ft", strconv::itoa(freg - 8) }, "")
                }
                if (freg >= 24) and (freg <= 31) {
                    decsp[i] = strings::join(([string]) { "fs", strconv::itoa(freg - 24) }, "")
                }
            }
            i += 1
        }
    }
    return false
}
