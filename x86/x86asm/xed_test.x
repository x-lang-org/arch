// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module x86asm

import bytes
import strings
import testing

export function test_xed32_manual(t: &testing::T) {
    test_xed32(t, hex_cases(t, xed_manual_tests))
}

export function test_xed32_testdata(t: &testing::T) {
    test_xed32(t, concat(basic_prefixes, testdata_cases(t)))
}

export function test_xed32_mod_rm(t: &testing::T) {
    test_xed32(t, concat(basic_prefixes, enum_mod_rm))
}

export function test_xed32_one_byte(t: &testing::T) {
    test_basic(t, test_xed32)
}

export function test_xed320_f(t: &testing::T) {
    test_basic(t, test_xed32, 0x0F)
}

export function test_xed320_f38(t: &testing::T) {
    test_basic(t, test_xed32, 0x0F, 0x38)
}

export function test_xed320_f3_a(t: &testing::T) {
    test_basic(t, test_xed32, 0x0F, 0x3A)
}

export function test_xed32_prefix(t: &testing::T) {
    test_prefix(t, test_xed32)
}

export function test_xed64_manual(t: &testing::T) {
    test_xed64(t, hex_cases(t, xed_manual_tests))
}

export function test_xed64_testdata(t: &testing::T) {
    test_xed64(t, concat(basic_prefixes, testdata_cases(t)))
}

export function test_xed64_mod_rm(t: &testing::T) {
    test_xed64(t, concat(basic_prefixes, enum_mod_rm))
}

export function test_xed64_one_byte(t: &testing::T) {
    test_basic(t, test_xed64)
}

export function test_xed640_f(t: &testing::T) {
    test_basic(t, test_xed64, 0x0F)
}

export function test_xed640_f38(t: &testing::T) {
    test_basic(t, test_xed64, 0x0F, 0x38)
}

export function test_xed640_f3_a(t: &testing::T) {
    test_basic(t, test_xed64, 0x0F, 0x3A)
}

export function test_xed64_prefix(t: &testing::T) {
    test_prefix(t, test_xed64)
}

export function test_xed64_rex_testdata(t: &testing::T) {
    test_xed64(t, filter(concat3(basic_prefixes, rex_prefixes, testdata_cases(t)), is_valid_rex))
}

export function test_xed64_rex_mod_rm(t: &testing::T) {
    test_xed64(t, concat3(basic_prefixes, rex_prefixes, enum_mod_rm))
}

export function test_xed64_rex_one_byte(t: &testing::T) {
    test_basic_rex(t, test_xed64)
}

export function test_xed64_rex0_f(t: &testing::T) {
    test_basic_rex(t, test_xed64, 0x0F)
}

export function test_xed64_rex0_f38(t: &testing::T) {
    test_basic_rex(t, test_xed64, 0x0F, 0x38)
}

export function test_xed64_rex0_f3_a(t: &testing::T) {
    test_basic_rex(t, test_xed64, 0x0F, 0x3A)
}

export function test_xed64_rex_prefix(t: &testing::T) {
    test_prefix_rex(t, test_xed64)
}

// xedManualTests holds test cases that will be run by TestXedManual32 and TestXedManual64.
// If you are debugging a few cases that turned up in a longer run, it can be useful
// to list them here and then use -run=XedManual, particularly with tracing enabled.
let xed_manual_tests = "\n6690\n"

// allowedMismatchXed reports whether the mismatch between text and dec
// should be allowed by the test.
function allowed_mismatch_xed(text: string, size: integer, inst: &Inst, dec: ExtInst) -> boolean {
    if (contains(text, "error:") or (is_prefix(text) and (size == 1))) and contains(dec.text, "GENERAL_ERROR", "INSTR_TOO_LONG", "BAD_LOCK_PREFIX") {
        return true
    }
    if contains(dec.text, "BAD_LOCK_PREFIX") and (count_exact_prefix(inst, PREFIX_LOCK | PREFIX_INVALID) > 0) {
        return true
    }
    if contains(dec.text, "BAD_LOCK_PREFIX", "GENERAL_ERROR") and (count_exact_prefix(inst, PREFIX_LOCK | PREFIX_IMPLICIT) > 0) {
        return true
    }
    if (text == "lock") and (size == 1) and contains(dec.text, "BAD_LOCK_PREFIX") {
        return true
    }
    if (contains(text, "error:") or (is_prefix(text) and (size == 1))) and contains(dec.text, unsupported...) {
        return true
    }
    if contains(text, xed_unsupported...) and contains(dec.text, "ERROR") {
        return true
    }
    if (contains(text, "error:") or (is_prefix(text) and (size == 1))) and contains(dec.text, "shl ") and (((inst.opcode >> 16) & 0xEC38) == 0xC030) {
        return true
    }
    if (contains(text, "error:") or (is_prefix(text) and (size == 1))) and has_byte(dec.enc[..<dec.nenc], 0x82, 0xC0, 0xC1, 0xD0, 0xD1, 0xD2, 0xD3, 0xF6, 0xF7) {
        return true
    }
    if (((text == "rep") and (dec.enc[0] == 0xF3)) or (((text == "repn") or (text == "repne")) and (dec.enc[0] == 0xF2))) and (not contains(dec.text, "ins", "outs", "movs", "lods", "cmps", "scas") or contains(dec.text, "xmm")) {
        return true
    }
    if contains(text, "rdrand") and contains(dec.text, "vmptrld", "vmxon", "vmclear") {
        return true
    }
    if contains(text, "rdfsbase", "rdgsbase", "wrfsbase", "wrgsbase") and contains(dec.text, "ERROR") {
        return true
    }
    if contains(text, "swapgs") {
        return true
    }
    if contains(text, "cr1", "cr5", "cr6", "cr7", "tr0", "tr1", "tr2", "tr3", "tr4", "tr5", "tr6", "tr7") and contains(dec.text, "ERROR") {
        return true
    }
    if (contains(text, "error:") or (is_prefix(text) and (size == 1))) and contains(dec.text, "nop ") and (((inst.opcode >> 8) & 0xFFFF38) != 0x0F1F00) {
        return true
    }
    if contains(text, "clflush") and contains(dec.text, "clflushopt") {
        return true
    }
    if (text == dec.text) and (size > dec.nenc) and contains(text, " cr", " dr", " tr") {
        return true
    }
    if contains(dec.text, "fence") and has_byte(dec.enc[..<dec.nenc], 0xE9, 0xEA, 0xEB, 0xEC, 0xED, 0xEE, 0xEF, 0xF1, 0xF2, 0xF3, 0xF4, 0xF5, 0xF6, 0xF7, 0xF9, 0xFA, 0xFB, 0xFC, 0xFD, 0xFE, 0xFF) {
        return true
    }
    if (contains(text, "error:") or (is_prefix(text) and (size == 1))) and contains(dec.text, "fxch ") and has_byte(dec.enc[..<dec.nenc], 0xDD, 0xDF) {
        return true
    }
    if (contains(text, "error:") or (is_prefix(text) and (size == 1))) and contains(dec.text, "fcom ") and has_byte(dec.enc[..<dec.nenc], 0xD8, 0xDC) {
        return true
    }
    if (contains(text, "error:") or (is_prefix(text) and (size == 1))) and contains(dec.text, "fcomp ") and has_byte(dec.enc[..<dec.nenc], 0xDC, 0xDE) {
        return true
    }
    if (contains(text, "error:") or (is_prefix(text) and (size == 1))) and contains(dec.text, "fstp ") and has_byte(dec.enc[..<dec.nenc], 0xDF) {
        return true
    }
    return false
}

function count_exact_prefix(inst: &Inst, target: Prefix) -> integer {
    let mutable n = 0
    for p in inst.prefix {
        if p == target {
            n += 1
        }
    }
    return n
}

function has_byte(src: [byte], target: [byte]...) -> boolean {
    for b in target {
        if bytes::index_byte(src, b) >= 0 {
            return true
        }
    }
    return false
}

// Instructions known to us but not to xed.
let xed_unsupported = strings::fields("\n\txrstor\n\txsave\n\txsave\n\tud1\n\txgetbv\n\txsetbv\n\tfxsave\n\tfxrstor\n\tclflush\n\tlfence\n\tmfence\n\tsfence\n\trsqrtps\n\trcpps\n\temms\n\tldmxcsr\n\tstmxcsr\n\tmovhpd\n\tmovnti\n\trdrand\n\tmovbe\n\tmovlpd\n\tsysret\n")
