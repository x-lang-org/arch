// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module arm64asm

import strconv
import strings
import testing

export function test_objdump_arm64_test_decode_gnu_syntaxdata(t: &testing::T) {
    test_objdump_arm64_1(t, testdata_cases(t, "gnu"))
}

export function test_objdump_arm64_test_decode_go_syntaxdata(t: &testing::T) {
    test_objdump_arm64_1(t, testdata_cases(t, "plan9"))
}

export function test_objdump_arm64_manual(t: &testing::T) {
    test_objdump_arm64_1(t, hex_cases(t, objdump_manual_tests))
}

export function test_objdump_arm64_cond(t: &testing::T) {
    test_objdump_arm64_1(t, cond_cases(t))
}

export function test_objdump_arm64(t: &testing::T) {
    test_objdump_arm64_1(t, json_cases(t))
}

// objdumpManualTests holds test cases that will be run by TestObjdumpARMManual.
// If you are debugging a few cases that turned up in a longer run, it can be useful
// to list them here and then use -run=Manual, particularly with tracing enabled.
// Note that these are byte sequences, so they must be reversed from the usual
// word presentation.
let objdump_manual_tests = "\nbf2003d5\n9f2003d5\n7f2003d5\n5f2003d5\n3f2003d5\n1f2003d5\ndf4d03d5\nff4d03d5\n28d91b14\nda6cb530\n15e5e514\nff4603d5\ndf4803d5\nbf4100d5\n9f3f03d5\n9f3e03d5\n9f3d03d5\n9f3b03d5\n9f3a03d5\n9f3903d5\n9f3703d5\n9f3603d5\n9f3503d5\n9f3303d5\n9f3203d5\n9f3103d5\nff4603d5\ndf4803d5\nbf4100d5\na3681b53\n47dc78d3\n0500a012\n0500e092\n0500a052\n0500a0d2\ncd5a206e\ncd5a202e\n743d050e\n743d0a0e\n743d0c0e\n743d084e\n"

// allowedMismatchObjdump reports whether the mismatch between text and dec
// should be allowed by the test.
function allowed_mismatch_objdump(text: string, inst: &Inst, dec: ExtInst) -> boolean {
    if has_prefix(dec.text, todo...) {
        return true
    }
    if ((inst.enc & 0x000003ff) == 0x000003ff) and has_prefix(dec.text, "negs") and has_prefix(text, "cmp") {
        return true
    }
    if strings::has_suffix(dec.text, " nv") and strings::has_suffix(text, " al") {
        return true
    }
    if strings::has_prefix(dec.text, "b.nv") and strings::has_prefix(text, "b.al") {
        return true
    }
    if has_prefix(dec.text, "hint", "mrs", "msr", "bfc", "orr", "mov") {
        return true
    }
    if strings::has_prefix(text, "hint") {
        return true
    }
    if strings::contains(text, "unknown instruction") and has_prefix(dec.text, "fmla", "fmul", "fmulx", "fcvtzs", "fcvtzu", "fmls", "fmov", "scvtf", "ucvtf") {
        return true
    }
    for (k, v) in old_objdump_mismatch {
        if strings::has_prefix(dec.text, k) and (strings::replace(dec.text, k, v, 1) == text) {
            return true
        }
    }
    {
        let (new_form, ok) = new_mnemonics[text]
        if ok and (new_form == dec.text) {
            return true
        }
    }
    let slc_mismatches = ({string: string}) { "pldslckeep": "#0x06", "plislckeep": "#0x0e", "pstslckeep": "#0x16", "pldslcstrm": "#0x07", "plislcstrm": "#0x0f", "pstslcstrm": "#0x17" }
    let mutable dec_text_normalized = dec.text
    for (k_1, v_1) in slc_mismatches {
        dec_text_normalized = strings::replace(dec_text_normalized, k_1, v_1, -1)
    }
    if strings::replace(text, " ", "", -1) == strings::replace(dec_text_normalized, " ", "", -1) {
        return true
    }
    if strings::contains(dec.text, "{") and strings::contains(dec.text, "}") and strings::contains(text, "{") {
        let i1 = strings::index(text, "{")
        let j1 = strings::index(text, "}")
        let i2 = strings::index(dec_text_normalized, "{")
        let j2 = strings::index(dec_text_normalized, "}")
        if (i1 >= 0) and (j1 > i1) and (i2 >= 0) and (j2 > i2) {
            let list1 = strings::replace(text[i1 + 1..<j1], " ", "", -1)
            let list2 = strings::replace(dec_text_normalized[i2 + 1..<j2], " ", "", -1)
            let rest1 = strings::replace(text[..<i1], " ", "", -1) + strings::replace(text[j1 + 1..], " ", "", -1)
            let rest2 = strings::replace(dec_text_normalized[..<i2], " ", "", -1) + strings::replace(dec_text_normalized[j2 + 1..], " ", "", -1)
            if rest1 == rest2 {
                let p1 = strings::split(list1, ",")
                let p2 = strings::fields_func(list2, function(r: character) -> boolean {
                    return (r == ',') or (r == '-')
                })
                if (p1.length() > 0) and (p2.length() > 0) {
                    let parse_reg = function(mutable s: string) -> (integer, string, boolean) {
                        if (s.length() > 1) and (s[0] == 'v') {
                            s = s[1..]
                        }
                        let parts = strings::split(s, ".")
                        if parts.length() == 0 {
                            return (0, "", false)
                        }
                        let (num, err) = strconv::atoi(parts[0])
                        if err != nil {
                            return (0, "", false)
                        }
                        let mutable arr = ""
                        if parts.length() > 1 {
                            arr = parts[1]
                        }
                        return (num, arr, true)
                    }
                    let (start_num, start_arr, ok1) = parse_reg(p2[0])
                    let (end_num, _, ok2) = parse_reg(p2[p2.length() - 1])
                    if ok1 and ok2 {
                        let count = (((end_num - start_num) + 32) % 32) + 1
                        if p1.length() == count {
                            let mutable match = true
                            for (i, reg_str) in p1 {
                                let (reg_num, reg_arr, ok_1) = parse_reg(reg_str)
                                if not ok_1 or (reg_num != ((start_num + i) % 32)) or (reg_arr != start_arr) {
                                    match = false
                                    break
                                }
                            }
                            if match {
                                return true
                            }
                        }
                    }
                }
            }
        }
    }
    return false
}

// TODO: system instruction.
let todo = strings::fields("\n\tsys\n\tat\n\tic\n\thvc\n\tsmc\n")

// Following instructions can't be covered because they are just aliases to another instructions which are always preferred
export let ncover = strings::fields("\n\tsbfm\n\tasrv\n\tbfm\n\tubfm\n\tlslv\n\tlsrv\n\trorv\n\tins\n\tdup\n")

// Some old objdump wrongly decodes following instructions and allow their mismatches to avoid false alarm
let old_objdump_mismatch = ({string: string}) { "ldr": "ldur", "ldrb": "ldurb", "ldrh": "ldurh", "ldrsb": "ldursb", "ldrsh": "ldursh", "ldrsw": "ldursw", "str": "stur", "strb": "sturb", "strh": "sturh", "prfm": "prfum" }

let new_mnemonics = ({string: string}) { "dsb #0x00": "ssbb", "dsb #0x04": "pssbb" }
