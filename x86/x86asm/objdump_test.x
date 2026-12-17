// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module x86asm

import bytes
import strings
import testing

export function test_objdump32_manual(t: &testing::T) {
    test_objdump32(t, hex_cases(t, objdump_manual_tests))
}

export function test_objdump32_testdata(t: &testing::T) {
    test_objdump32(t, concat(basic_prefixes, testdata_cases(t)))
}

export function test_objdump32_mod_rm(t: &testing::T) {
    test_objdump32(t, concat(basic_prefixes, enum_mod_rm))
}

export function test_objdump32_one_byte(t: &testing::T) {
    test_basic(t, test_objdump32)
}

export function test_objdump320_f(t: &testing::T) {
    test_basic(t, test_objdump32, 0x0F)
}

export function test_objdump320_f38(t: &testing::T) {
    test_basic(t, test_objdump32, 0x0F, 0x38)
}

export function test_objdump320_f3_a(t: &testing::T) {
    test_basic(t, test_objdump32, 0x0F, 0x3A)
}

export function test_objdump32_prefix(t: &testing::T) {
    test_prefix(t, test_objdump32)
}

export function test_objdump64_manual(t: &testing::T) {
    test_objdump64(t, hex_cases(t, objdump_manual_tests))
}

export function test_objdump64_testdata(t: &testing::T) {
    test_objdump64(t, concat(basic_prefixes, testdata_cases(t)))
}

export function test_objdump64_mod_rm(t: &testing::T) {
    test_objdump64(t, concat(basic_prefixes, enum_mod_rm))
}

export function test_objdump64_one_byte(t: &testing::T) {
    test_basic(t, test_objdump64)
}

export function test_objdump640_f(t: &testing::T) {
    test_basic(t, test_objdump64, 0x0F)
}

export function test_objdump640_f38(t: &testing::T) {
    test_basic(t, test_objdump64, 0x0F, 0x38)
}

export function test_objdump640_f3_a(t: &testing::T) {
    test_basic(t, test_objdump64, 0x0F, 0x3A)
}

export function test_objdump64_prefix(t: &testing::T) {
    test_prefix(t, test_objdump64)
}

export function test_objdump64_rex_testdata(t: &testing::T) {
    test_objdump64(t, filter(concat3(basic_prefixes, rex_prefixes, testdata_cases(t)), is_valid_rex))
}

export function test_objdump64_rex_mod_rm(t: &testing::T) {
    test_objdump64(t, concat3(basic_prefixes, rex_prefixes, enum_mod_rm))
}

export function test_objdump64_rex_one_byte(t: &testing::T) {
    test_basic_rex(t, test_objdump64)
}

export function test_objdump64_rex0_f(t: &testing::T) {
    test_basic_rex(t, test_objdump64, 0x0F)
}

export function test_objdump64_rex0_f38(t: &testing::T) {
    test_basic_rex(t, test_objdump64, 0x0F, 0x38)
}

export function test_objdump64_rex0_f3_a(t: &testing::T) {
    test_basic_rex(t, test_objdump64, 0x0F, 0x3A)
}

export function test_objdump64_rex_prefix(t: &testing::T) {
    test_prefix_rex(t, test_objdump64)
}

// objdumpManualTests holds test cases that will be run by TestObjdumpManual.
// If you are debugging a few cases that turned up in a longer run, it can be useful
// to list them here and then use -run=ObjdumpManual, particularly with tracing enabled.
let objdump_manual_tests = "\n4883FE017413\n488DFC2500000000\n488D3D00000000\n"

// allowedMismatchObjdump reports whether the mismatch between text and dec
// should be allowed by the test.
function allowed_mismatch_objdump(mutable text: string, size: integer, inst: &Inst, mutable dec: ExtInst) -> boolean {
    if (size == 15) and (dec.nenc == 15) and contains(text, "truncated") and contains(dec.text, "(bad)") {
        return true
    }
    {
        let i = strings::last_index(dec.text, " ")
        if is_prefix(dec.text[i + 1..]) and (size == 1) and is_prefix(text) {
            return true
        }
    }
    if (size == dec.nenc) and contains(dec.text, "movupd") and contains(dec.text, "data32") {
        let s = strings::replace(dec.text, "data32 ", "", -1)
        if text == s {
            return true
        }
    }
    if text == "error: unrecognized instruction" {
        text = "BAD"
    }
    if contains(dec.text, "%?", "<internal disassembler error>", "(8087 only)", "(287 only)") {
        dec.text = "(bad)"
    }
    let i_1 = bytes::index_byte(dec.enc[..], 0x0F)
    if contains(dec.text, "nop") and (i_1 >= 0) and ((i_1 + 2) < dec.enc.length()) and ((dec.enc[i_1 + 1] & ~(7 as byte)) == 0x18) and ((dec.enc[i_1 + 1] != 0x1F) or (((dec.enc[i_1 + 2] >> 3) & 7) != 0)) {
        dec.text = "(bad)"
    }
    if (text == "BAD") and contains(dec.text, "(bad)") {
        return true
    }
    if ((text == "BAD") or ((size == 1) and is_prefix(text))) and has_prefix(dec.text, unsupported...) {
        return true
    }
    if (contains(dec.text, "(bad)") or ((dec.nenc == 1) and is_prefix(dec.text))) and has_prefix(text, libopcodes_unsupported...) {
        return true
    }
    if (contains(dec.text, "(bad)") or ((dec.nenc == 1) and is_prefix(dec.text))) and ((inst.opcode >> 24) == 0x90) and (count_prefix(inst, 0xF2) > 0) {
        return true
    }
    if (contains(dec.text, "(bad)") or ((dec.nenc == 1) and is_prefix(dec.text))) and contains(text, "%cr", "%db", "%tr") {
        return true
    }
    if contains(dec.text, "fwait") and (dec.nenc == 1) and (dec.enc[0] != 0x9B) {
        return true
    }
    if ((text == "fwait") or strings::has_suffix(text, " fwait")) and (dec.nenc >= strings::fields(text).length()) and (dec.enc[strings::fields(text).length() - 1] == 0x9B) {
        return true
    }
    if (text == "BAD") and contains(dec.text, "nop/reserved") {
        return true
    }
    if contains(text, "rdrand") and contains(dec.text, "vmptrld", "vmxon", "vmclear") {
        return true
    }
    if (text == "BAD") and contains(dec.text, "fnop") and ((dec.enc[0] != 0xD9) or (dec.enc[1] != 0xD0)) {
        return true
    }
    if contains(text, "nop") and contains(dec.text, "xchg %ax,%ax") {
        return true
    }
    if (size == 1) and (dec.nenc == 1) and (prefix_byte[text] > 0) and (prefix_byte[text] == prefix_byte[dec.text]) {
        return true
    }
    if (size == 1) and (dec.nenc >= 1) and (prefix_byte[text] == dec.enc[0]) and contains(dec.text, "(bad)", "fwait", "fnop") {
        return true
    }
    if contains(text, ".+0x2211", ".+0x11") and contains(dec.text, " .-") {
        return true
    }
    if (count_prefix(inst, 0x66) > 0) and contains(dec.text, "movdq2q", "movq2dq") and not contains(dec.text, "%mm") {
        return true
    }
    if ((text == "BAD") or ((size == 1) and is_prefix(text))) and contains(dec.text, "swapgs", "syscall", "sysret", "rdfsbase", "rdgsbase", "wrfsbase", "wrgsbase") {
        return true
    }
    return false
}

// Instructions known to libopcodes (or xed) but not to us.
// Most of these come from supplementary manuals of one form or another.
let unsupported = strings::fields("\n\tbndc\n\tbndl\n\tbndm\n\tbnds\n\tclac\n\tclgi\n\tfemms\n\tfldln\n\tgetsec\n\tinvlpga\n\tkmov\n\tmontmul\n\tpavg\n\tpf2i\n\tpfacc\n\tpfadd\n\tpfcmp\n\tpfmax\n\tpfmin\n\tpfmul\n\tpfna\n\tpfpnac\n\tpfrc\n\tpfrs\n\tpfsub\n\tphadd\n\tphsub\n\tpi2f\n\tpmulhr\n\tprefetch\n\tpswap\n\tptest\n\trdseed\n\tskinit\n\tstac\n\tstgi\n\tvadd\n\tvand\n\tvcmp\n\tvcomis\n\tvcvt\n\tvcvt\n\tvdiv\n\tvhadd\n\tvhsub\n\tvld\n\tvmax\n\tvmcall\n\tvmfunc\n\tvmin\n\tvmlaunch\n\tvmload\n\tvmmcall\n\tvmov\n\tvmov\n\tvmov\n\tvmptrld\n\tvmptrst\n\tvmread\n\tvmresume\n\tvmrun\n\tvmsave\n\tvmul\n\tvmwrite\n\tvmxoff\n\tvor\n\tvpack\n\tvpadd\n\tvpand\n\tvpavg\n\tvpcmp\n\tvpcmp\n\tvpins\n\tvpmadd\n\tvpmax\n\tvpmin\n\tvpmul\n\tvpmul\n\tvpor\n\tvpsad\n\tvpshuf\n\tvpsll\n\tvpsra\n\tvpsrad\n\tvpsrl\n\tvpsub\n\tvpunp\n\tvpxor\n\tvrcp\n\tvrsqrt\n\tvshuf\n\tvsqrt\n\tvsub\n\tvucomis\n\tvunp\n\tvxor\n\tvzero\n\txcrypt\n\txsha1\n\txsha256\n\txstore-rng\n\tinsertq\n\textrq\n\tvmclear\n\tinvvpid\n\tadox\n\tvmxon\n\tinvept\n\tadcx\n\tvmclear\n\tprefetchwt1\n\tenclu\n\tencls\n\tsalc\n\tfstpnce\n\tfdisi8087_nop\n\tfsetpm287_nop\n\tfeni8087_nop\n\tsyscall\n\tsysret\n")

// Instructions known to us but not to libopcodes (at least in binutils 2.24).
let libopcodes_unsupported = strings::fields("\n\taddsubps\n\taes\n\tblend\n\tcvttpd2dq\n\tdpp\n\textract\n\thaddps\n\thsubps\n\tinsert\n\tinvpcid\n\tlddqu\n\tmovmsk\n\tmovnt\n\tmovq2dq\n\tmps\n\tpack\n\tpblend\n\tpclmul\n\tpcmp\n\tpext\n\tphmin\n\tpins\n\tpmax\n\tpmin\n\tpmov\n\tpmovmsk\n\tpmul\n\tpopcnt\n\tpslld\n\tpsllq\n\tpsllw\n\tpsrad\n\tpsraw\n\tpsrl\n\tptest\n\tpunpck\n\tround\n\txrstor\n\txsavec\n\txsaves\n\tcomis\n\tucomis\n\tmovhps\n\tmovntps\n\trsqrt\n\trcpp\n\tpuncpck\n\tbsf\n\tmovq2dq\n\tcvttpd2dq\n\tmovq\n\thsubpd\n\tmovdqa\n\tmovhpd\n\taddsubpd\n\tmovd\n\thaddpd\n\tcvtps2dq\n\tbsr\n\tcvtdq2ps\n\trdrand\n\tmaskmov\n\tmovq2dq\n\tmovlhps\n\tmovbe\n\tmovlpd\n")
