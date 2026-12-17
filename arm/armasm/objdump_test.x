// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module armasm

import encoding.binary
import strings
import testing

export function test_objdump_arm_testdata(t: &testing::T) {
    test_objdump_arm(t, testdata_cases(t))
}

export function test_objdump_arm_manual(t: &testing::T) {
    test_objdump_arm(t, hex_cases(t, objdump_manual_tests))
}

export function test_objdump_arm_cond(t: &testing::T) {
    test_objdump_arm(t, cond_cases(t))
}

export function test_objdump_arm_uncond(t: &testing::T) {
    test_objdump_arm(t, uncond_cases(t))
}

export function test_objdump_armvfp(t: &testing::T) {
    test_objdump_arm(t, vfp_cases(t))
}

// objdumpManualTests holds test cases that will be run by TestObjdumpARMManual.
// If you are debugging a few cases that turned up in a longer run, it can be useful
// to list them here and then use -run=Manual, particularly with tracing enabled.
// Note that these are byte sequences, so they must be reversed from the usual
// word presentation.
let objdump_manual_tests = "\n002a9b1d\n001b9bed\n020b8ded\n003a9b1d\n060b8ded\nfcde1100\nb4de1100\nbc480000\n0b008de7\n0b00ade7\nfdbcfaf7\n"

// allowedMismatchObjdump reports whether the mismatch between text and dec
// should be allowed by the test.
function allowed_mismatch_objdump(text: string, size: integer, inst: &Inst, dec: ExtInst) -> boolean {
    if has_prefix(text, "error:") {
        if has_prefix(dec.text, unsupported...) or strings::contains(dec.text, "invalid:") or strings::has_suffix(dec.text, "^") or strings::contains(dec.text, "f16.f64") or strings::contains(dec.text, "f64.f16") {
            return true
        }
        if has_prefix(dec.text, "nop") and strings::contains(dec.text, "{") {
            return true
        }
    }
    if has_prefix(dec.text, "error:") and (text == "undef") and (inst.enc == 0xf7fabcfd) {
        return true
    }
    if has_prefix(dec.text, "nop") and has_prefix(text, "nop") and (dec.text == (text + " {0}")) {
        return true
    }
    if has_prefix(text, "dsb") and has_prefix(dec.text, "dsb") {
        return true
    }
    if has_prefix(text, "isb") and has_prefix(dec.text, "isb") {
        return true
    }
    if has_prefix(text, "dmb") and has_prefix(dec.text, "dmb") {
        return true
    }
    if has_prefix(text, "stmdb") and has_prefix(dec.text, "push") and strings::contains(text, "{}") and strings::contains(dec.text, "{}") {
        return true
    }
    if has_prefix(text, "ldm") and has_prefix(dec.text, "pop") and strings::contains(text, "{}") and strings::contains(dec.text, "{}") {
        return true
    }
    if (strings::replace(dec.text, "#-0", "#0", -1) == text) or (strings::replace(dec.text, ", #-0", "", -1) == text) {
        return true
    }
    if strings::replace(text, ", #0]!", "]", -1) == strings::replace(dec.text, ", #-0]", "]", -1) {
        return true
    }
    if strings::replace(dec.text, "CPSR", "apsr", -1) == text {
        return true
    }
    if strings::replace(dec.text, ", asr #0", ", asr #32", -1) == text {
        return true
    }
    if dec.enc.length() >= 4 {
        let raw = binary::little_endian.uint32(dec.enc[..<4])
        if ((raw & 0x01200000) == 0x01200000) and (strings::replace(text, "!", "", -1) == dec.text) {
            return true
        }
        if strings::has_prefix(dec.text, "tst") and ((raw & 0x0ff00000) != 0x03100000) and ((raw & 0x0ff00000) != 0x01100000) {
            return true
        }
        if strings::has_prefix(dec.text, "teq") and ((raw & 0x0ff00000) != 0x03300000) and ((raw & 0x0ff00000) != 0x01300000) {
            return true
        }
        if strings::has_prefix(dec.text, "cmp") and ((raw & 0x0ff00000) != 0x03500000) and ((raw & 0x0ff00000) != 0x01500000) {
            return true
        }
        if strings::has_prefix(dec.text, "cmn") and ((raw & 0x0ff00000) != 0x03700000) and ((raw & 0x0ff00000) != 0x01700000) {
            return true
        }
        if strings::has_prefix(dec.text, "str") and (dec.text.length() >= 5) and ((dec.text[3] == ' ') or (dec.text[5] == ' ')) and ((raw & 0x0e500018) != 0x06000000) and ((raw & 0x0e500000) != 0x0400000) {
            return true
        }
        if has_prefix(dec.text, "ldr", "str") and ((raw & 0x01200000) == 0x00200000) {
            return true
        }
        if strings::to_lower(dec.text) == text {
            return true
        }
        if has_prefix(dec.text, "pld") and ((raw & 0xfd000010) != 0xf5000000) {
            return true
        }
        if has_prefix(dec.text, "pli") and ((raw & 0xff000010) != 0xf6000000) {
            return true
        }
    }
    return false
}

// Instructions known to libopcodes (or xed) but not to us.
// Most of these are floating point coprocessor instructions.
let unsupported = strings::fields("\n\tabs\n\tacs\n\tadf\n\taes\n\tasn\n\tatn\n\tcdp\n\tcf\n\tcmf\n\tcnf\n\tcos\n\tcps\n\tcrc32\n\tdvf\n\teret\n\texp\n\tfadd\n\tfcmp\n\tfcpy\n\tfcvt\n\tfdiv\n\tfdv\n\tfix\n\tfld\n\tflt\n\tfmac\n\tfmd\n\tfml\n\tfmr\n\tfms\n\tfmul\n\tfmx\n\tfneg\n\tfnm\n\tfrd\n\tfsit\n\tfsq\n\tfst\n\tfsu\n\tfto\n\tfui\n\thlt\n\thvc\n\tlda\n\tldc\n\tldf\n\tlfm\n\tlgn\n\tlog\n\tmar\n\tmcr\n\tmcrr\n\tmia\n\tmnf\n\tmra\n\tmrc\n\tmrrc\n\tmrs\n\tmsr\n\tmsr\n\tmuf\n\tmvf\n\tnrm\n\tpol\n\tpow\n\trdf\n\trfc\n\trfe\n\trfs\n\trmf\n\trnd\n\trpw\n\trsf\n\tsdiv\n\tsev\n\tsfm\n\tsha1\n\tsha256\n\tsin\n\tsmc\n\tsqt\n\tsrs\n\tstc\n\tstf\n\tstl\n\tsuf\n\ttan\n\tudf\n\tudiv\n\turd\n\tvfma\n\tvfms\n\tvfnma\n\tvfnms\n\tvrint\n\twfc\n\twfs\n")
