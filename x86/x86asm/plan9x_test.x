// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module x86asm

import strings
import testing

export function test_plan932_manual(t: &testing::T) {
    test_plan932(t, hex_cases(t, plan9_manual_tests))
}

export function test_plan932_testdata(t: &testing::T) {
    test_plan932(t, concat(basic_prefixes, testdata_cases(t)))
}

export function test_plan932_mod_rm(t: &testing::T) {
    test_plan932(t, concat(basic_prefixes, enum_mod_rm))
}

export function test_plan932_one_byte(t: &testing::T) {
    test_basic(t, test_plan932)
}

export function test_plan9320_f(t: &testing::T) {
    test_basic(t, test_plan932, 0x0F)
}

export function test_plan9320_f38(t: &testing::T) {
    test_basic(t, test_plan932, 0x0F, 0x38)
}

export function test_plan9320_f3_a(t: &testing::T) {
    test_basic(t, test_plan932, 0x0F, 0x3A)
}

export function test_plan932_prefix(t: &testing::T) {
    test_prefix(t, test_plan932)
}

export function test_plan964_manual(t: &testing::T) {
    test_plan964(t, hex_cases(t, plan9_manual_tests))
}

export function test_plan964_testdata(t: &testing::T) {
    test_plan964(t, concat(basic_prefixes, testdata_cases(t)))
}

export function test_plan964_mod_rm(t: &testing::T) {
    test_plan964(t, concat(basic_prefixes, enum_mod_rm))
}

export function test_plan964_one_byte(t: &testing::T) {
    test_basic(t, test_plan964)
}

export function test_plan9640_f(t: &testing::T) {
    test_basic(t, test_plan964, 0x0F)
}

export function test_plan9640_f38(t: &testing::T) {
    test_basic(t, test_plan964, 0x0F, 0x38)
}

export function test_plan9640_f3_a(t: &testing::T) {
    test_basic(t, test_plan964, 0x0F, 0x3A)
}

export function test_plan964_prefix(t: &testing::T) {
    test_prefix(t, test_plan964)
}

export function test_plan964_rex_testdata(t: &testing::T) {
    test_plan964(t, filter(concat3(basic_prefixes, rex_prefixes, testdata_cases(t)), is_valid_rex))
}

export function test_plan964_rex_mod_rm(t: &testing::T) {
    test_plan964(t, concat3(basic_prefixes, rex_prefixes, enum_mod_rm))
}

export function test_plan964_rex_one_byte(t: &testing::T) {
    test_basic_rex(t, test_plan964)
}

export function test_plan964_rex0_f(t: &testing::T) {
    test_basic_rex(t, test_plan964, 0x0F)
}

export function test_plan964_rex0_f38(t: &testing::T) {
    test_basic_rex(t, test_plan964, 0x0F, 0x38)
}

export function test_plan964_rex0_f3_a(t: &testing::T) {
    test_basic_rex(t, test_plan964, 0x0F, 0x3A)
}

export function test_plan964_rex_prefix(t: &testing::T) {
    test_prefix_rex(t, test_plan964)
}

// plan9ManualTests holds test cases that will be run by TestPlan9Manual32 and TestPlan9Manual64.
// If you are debugging a few cases that turned up in a longer run, it can be useful
// to list them here and then use -run=Plan9Manual, particularly with tracing enabled.
let plan9_manual_tests = "\n"

// allowedMismatchPlan9 reports whether the mismatch between text and dec
// should be allowed by the test.
function allowed_mismatch_plan9(text: string, size: integer, inst: &Inst, dec: ExtInst) -> boolean {
    return false
}

// Instructions known to us but not to plan9.
let plan9_unsupported = strings::fields("\n")
