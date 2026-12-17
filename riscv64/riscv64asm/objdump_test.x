// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module riscv64asm

import strconv
import strings
import testing

export function test_objdump_riscv64_test_decode_gnu_syntaxdata(t: &testing::T) {
    test_objdump_riscv64(t, testdata_cases(t, "gnu"))
}

export function test_objdump_riscv64_test_decode_go_syntaxdata(t: &testing::T) {
    test_objdump_riscv64(t, testdata_cases(t, "plan9"))
}

export function test_objdump_riscv64_manual(t: &testing::T) {
    test_objdump_riscv64(t, hex_cases(t, objdump_manual_tests))
}

// objdumpManualTests holds test cases that will be run by TestObjdumpRISCV64Manual.
// If you are debugging a few cases that turned up in a longer run, it can be useful
// to list them here and then use -run=Manual, particularly with tracing enabled.
// Note that these are byte sequences, so they must be reversed from the usual
// word presentation.
let objdump_manual_tests = "\n93020300\n13000000\n9b020300\nafb5b50e\n73b012c0\n73f01fc0\n73a012c0\n73e01fc0\nf3223000\nf3221000\nf3222000\nf3123300\nf3121300\nf3122300\n739012c0\n73d01fc0\n53a01022\n53a01020\n53801022\n53801020\n53901022\n53901020\n67800000\n67800200\nb3026040\nbb026040\n9342f3ff\nf32200c0\nf32200c8\nf32220c0\nf32220c8\nf32210c0\nf32210c8\n"

// allowedMismatchObjdump reports whether the mismatch between text and dec
// should be allowed by the test.
function allowed_mismatch_objdump(text: string, inst: &Inst, dec: ExtInst, version: string) -> boolean {
    let decsp = strings::split(dec.text, ",")
    when inst.op is {
        BEQ | BGE | BGEU | BLT | BLTU | BNE => {
            if assert_as<Simm>(inst.args[2]).string() != decsp[decsp.length() - 1] {
                return true
            }
        }
        JAL => {
            if assert_as<Simm>(inst.args[1]).string() != decsp[decsp.length() - 1] {
                return true
            }
        }
        JALR => {
            if assert_as<RegOffset>(inst.args[1]).ofs.string() != decsp[decsp.length() - 1] {
                return true
            }
        }
    }
    if strings::has_prefix(dec.text, ".insn") and is_zvk_op(inst.op) and not objdump_version_at_least(version, "2.41") {
        return true
    }
    if strings::has_prefix(dec.text, ".insn") and is_zacas_op(inst.op) and not objdump_version_at_least(version, "2.43") {
        return true
    }
    return false
}

function objdump_version_at_least(version: string, m: string) -> boolean {
    let (v, mutable ok) = version_major_minor(version)
    if not ok {
        return false
    }
    let (w, _tmp) = version_major_minor(m)
    ok = _tmp
    return ok and (v >= w)
}

function version_major_minor(s: string) -> (integer, boolean) {
    let (maj, minv, ok) = strings::cut(s, ".")
    if not ok {
        return (0, false)
    }
    let (v, mutable err) = strconv::atoi(maj)
    if err != nil {
        return (0, false)
    }
    let (w, _tmp) = strconv::atoi(minv)
    err = _tmp
    if err != nil {
        return (0, false)
    }
    return ((v * 10000) + w, true)
}

function is_zvk_op(op: Op) -> boolean {
    when op is {
        VAESDF_VV | VAESDF_VS | VAESDM_VV | VAESDM_VS | VAESEF_VV | VAESEF_VS | VAESEM_VV | VAESEM_VS | VAESKF1_VI | VAESKF2_VI | VAESZ_VS | VGHSH_VV | VGMUL_VV | VSHA2_CH_VV | VSHA2_CL_VV | VSHA2_MS_VV | VSM3_C_VI | VSM3_ME_VV | VSM4_K_VI | VSM4_R_VV | VSM4_R_VS => {
            return true
        }
    }
    return false
}

function is_zacas_op(op: Op) -> boolean {
    when op is {
        AMOCAS_D | AMOCAS_D_AQ | AMOCAS_D_AQRL | AMOCAS_D_RL | AMOCAS_Q | AMOCAS_Q_AQ | AMOCAS_Q_AQRL | AMOCAS_Q_RL | AMOCAS_W | AMOCAS_W_AQ | AMOCAS_W_AQRL | AMOCAS_W_RL => {
            return true
        }
    }
    return false
}
