// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module arm64asm

import encoding.binary
import fmt
import math.bits
import math.rand
import strings
import testing

// sveTables is a complete set of the tables that sverun.go reads.
struct SveTables {
    op_arm: [string],
    op_go: [string],
    syms: [string],
    descs: [SveDesc],
    args: [SveArg],
    arg_lists: [[uint16]],
    forms: [SveForm],
}

// useSVETables installs tab for the rest of the test. The tables are package
// variables, so a test that calls this must not run in parallel.
function use_sve_tables(t: &testing::T, tab: SveTables) {
    t.helper()
    let old = SveTables { op_arm: sve_op_arm, op_go: sve_op_go, syms: sve_syms, descs: sve_descs, args: sve_args, arg_lists: sve_arg_lists, forms: sve_forms }
    let (old_lo, old_hi) = (sve_gate_lo, sve_gate_hi)
    let old_reject = sve_reject
    let set = function(x: SveTables) {
        (sve_op_arm, sve_op_go, sve_syms, sve_descs, sve_args, sve_arg_lists, sve_forms) = (x.op_arm, x.op_go, x.syms, x.descs, x.args, x.arg_lists, x.forms)
    }
    set(tab)
    (sve_gate_lo, sve_gate_hi) = sve_gate_of(tab.forms)
    sve_reject = nil
    t.cleanup(function() {
        set(old)
        (sve_gate_lo, sve_gate_hi) = (old_lo, old_hi)
        sve_reject = old_reject
    })
}

// sveGateOf computes the bitmap of values of bits 31:25 that any of forms can
// match. It is the reference for the generated sveGateLo and sveGateHi.
function sve_gate_of(forms: [SveForm]) -> (uint64, uint64) {
    let mutable lo: uint64 = 0
    _ = lo
    let mutable hi: uint64 = 0
    _ = hi
    {
        let mutable v = (0 as uint32)
        while v < 128 {
            for f in forms {
                if (v & (f.mask >> 25)) == ((f.value >> 25) & (f.mask >> 25)) {
                    if v < 64 {
                        lo |= 1 << v
                    } else {
                        hi |= 1 << (v - 64)
                    }
                    break
                }
            }
            v += 1
        }
    }
    return (lo, hi)
}

// sveTestTables is a hand-maintained table set for 34 SVE forms, chosen so that
// every operand kind, every register file and every knob of sveDesc is used by
// at least one of them (TestSVETestTablesCoverRuntime checks that). Each form's
// comment is the ARM manual's syntax for it. The indexes in the comments are the
// indexes the rows refer to.
let sve_test_tables = SveTables { op_arm: ([string]) { "ADD", "ADDQV", "ADR", "ASR", "CNTP", "CPY", "CTERMEQ", "CTERMEQ", "DUP", "DUPM", "FADD", "FADDV", "FCADD", "FCMEQ", "FCMLA", "FCPY", "INDEX", "LD1B", "LD1RB", "LD1W", "LDNT1W", "LSL", "PEXT", "PRFB", "PRFD", "SADDV", "SQRSHRN", "ST1Q", "ST2B", "UQDECP", "WHILELT" }, op_go: ([string]) { "ZADD", "ZADDQV", "ZADR", "ZASR", "PCNTP", "ZCPY", "CTERMEQW", "CTERMEQ", "ZDUP", "ZDUPM", "ZFADD", "ZFADDVD", "ZFCADD", "ZFCMEQ", "ZFCMLA", "ZFCPY", "ZINDEX", "ZLD1B", "ZLD1RB", "ZLD1W", "ZLDNT1W", "ZLSL", "PPEXT", "ZPRFB", "PPRFD", "ZSADDVD", "ZSQRSHRN", "ZST1Q", "ZST2B", "PUQDECPW", "PWHILELT" }, syms: ([string]) { "B", "H", "S", "D", "M", "Z", "16B", "8H", "4S", "2D", "[absent]", "LSL", "#1", "#2", "#3", "SXTW", "UXTW", "Q", "#90", "#270", "#0", "#180", "VLx2", "VLx4", "#0.5", "#1.0", "#0.0", "PLDL1KEEP", "PLDL1STRM", "PLDL2KEEP", "PLDL2STRM", "PLDL3KEEP", "PLDL3STRM", "#uimm4", "PSTL1KEEP", "PSTL1STRM", "PSTL2KEEP", "PSTL2STRM", "PSTL3KEEP", "PSTL3STRM" }, descs: ([SveDesc]) { SveDesc { role: ROLE_REG, fields: ([SveField]) { SveField { lo: 5, width: 5 } }, regfile: RF_Z, fixed: -1 }, SveDesc { role: ROLE_ARNG, fields: ([SveField]) { SveField { lo: 22, width: 2 } }, fixed: -1, table: ([SveRow]) { SveRow { mask: 0x3, value: 0x0, sym: 0 }, SveRow { mask: 0x3, value: 0x1, sym: 1 }, SveRow { mask: 0x3, value: 0x2, sym: 2 }, SveRow { mask: 0x3, value: 0x3, sym: 3 } } }, SveDesc { role: ROLE_REG, fields: ([SveField]) { SveField { lo: 10, width: 3 } }, has_range: true, min: 0, max: 7, regfile: RF_P, fixed: -1 }, SveDesc { role: ROLE_QUAL, fixed: 4 }, SveDesc { role: ROLE_REG, fields: ([SveField]) { SveField { lo: 0, width: 5 } }, regfile: RF_Z, fixed: -1 }, SveDesc { role: ROLE_QUAL, fixed: 5 }, SveDesc { role: ROLE_REG, fields: ([SveField]) { SveField { lo: 16, width: 5 } }, regfile: RF_Z, fixed: -1 }, SveDesc { role: ROLE_ARNG, fields: ([SveField]) { SveField { lo: 22, width: 1 } }, fixed: -1, table: ([SveRow]) { SveRow { mask: 0x1, value: 0x0, sym: 2 }, SveRow { mask: 0x1, value: 0x1, sym: 3 } } }, SveDesc { role: ROLE_ARNG, fields: ([SveField]) { SveField { lo: 22, width: 2 } }, fixed: -1, table: ([SveRow]) { SveRow { mask: 0x3, value: 0x1, sym: 1 }, SveRow { mask: 0x3, value: 0x2, sym: 2 }, SveRow { mask: 0x3, value: 0x3, sym: 3 } } }, SveDesc { role: ROLE_ARNG, fixed: 3 }, SveDesc { role: ROLE_REG, fields: ([SveField]) { SveField { lo: 0, width: 5 } }, regfile: RF_V, fixed: -1 }, SveDesc { role: ROLE_ARNG, fields: ([SveField]) { SveField { lo: 22, width: 2 } }, fixed: -1, table: ([SveRow]) { SveRow { mask: 0x3, value: 0x0, sym: 6 }, SveRow { mask: 0x3, value: 0x1, sym: 7 }, SveRow { mask: 0x3, value: 0x2, sym: 8 }, SveRow { mask: 0x3, value: 0x3, sym: 9 } } }, SveDesc { role: ROLE_MOD, fields: ([SveField]) { SveField { lo: 10, width: 2 } }, fixed: -1, table: ([SveRow]) { SveRow { mask: 0x3, value: 0x0, sym: 10 }, SveRow { mask: 0x1, value: 0x1, sym: 11 }, SveRow { mask: 0x3, value: 0x2, sym: 11 } } }, SveDesc { role: ROLE_AMOUNT, fields: ([SveField]) { SveField { lo: 10, width: 2 } }, fixed: -1, table: ([SveRow]) { SveRow { mask: 0x3, value: 0x0, sym: 10 }, SveRow { mask: 0x3, value: 0x1, sym: 12 }, SveRow { mask: 0x3, value: 0x2, sym: 13 }, SveRow { mask: 0x3, value: 0x3, sym: 14 } } }, SveDesc { role: ROLE_MOD, fixed: 15 }, SveDesc { role: ROLE_ARNG, fixed: 17 }, SveDesc { role: ROLE_ARNG, fixed: 0 }, SveDesc { role: ROLE_IMM, fields: ([SveField]) { SveField { lo: 5, width: 13 } }, bitmask: true, fixed: -1 }, SveDesc { role: ROLE_ARNG, fields: ([SveField]) { SveField { lo: 5, width: 13 } }, fixed: -1, table: ([SveRow]) { SveRow { mask: 0x1020, value: 0x0, sym: 2 }, SveRow { mask: 0x1030, value: 0x20, sym: 1 }, SveRow { mask: 0x1038, value: 0x30, sym: 0 }, SveRow { mask: 0x103c, value: 0x38, sym: 0 }, SveRow { mask: 0x103e, value: 0x3c, sym: 0 }, SveRow { mask: 0x1000, value: 0x1000, sym: 3 } } }, SveDesc { role: ROLE_REG, fields: ([SveField]) { SveField { lo: 16, width: 4 } }, regfile: RF_P, fixed: -1 }, SveDesc { role: ROLE_REG, fields: ([SveField]) { SveField { lo: 5, width: 4 } }, regfile: RF_P, fixed: -1 }, SveDesc { role: ROLE_REG, fields: ([SveField]) { SveField { lo: 0, width: 4 } }, regfile: RF_P, fixed: -1 }, SveDesc { role: ROLE_IMM, fields: ([SveField]) { SveField { lo: 16, width: 3 }, SveField { lo: 19, width: 2 }, SveField { lo: 22, width: 2 } }, tsz: TSZ_SHIFT_R, fixed: -1 }, SveDesc { role: ROLE_ARNG, fields: ([SveField]) { SveField { lo: 19, width: 2 }, SveField { lo: 22, width: 2 } }, fixed: -1, table: ([SveRow]) { SveRow { mask: 0xf, value: 0x1, sym: 0 }, SveRow { mask: 0xe, value: 0x2, sym: 1 }, SveRow { mask: 0xc, value: 0x4, sym: 2 }, SveRow { mask: 0x8, value: 0x8, sym: 3 } } }, SveDesc { role: ROLE_ARNG, fields: ([SveField]) { SveField { lo: 22, width: 2 } }, fixed: -1, table: ([SveRow]) { SveRow { mask: 0x3, value: 0x0, sym: 0 }, SveRow { mask: 0x3, value: 0x1, sym: 1 }, SveRow { mask: 0x3, value: 0x2, sym: 2 } } }, SveDesc { role: ROLE_ARNG, fixed: 1 }, SveDesc { role: ROLE_ARNG, fixed: 2 }, SveDesc { role: ROLE_REG, fields: ([SveField]) { SveField { lo: 6, width: 4 } }, stride: 2, regfile: RF_Z, fixed: -1 }, SveDesc { role: ROLE_REG, fields: ([SveField]) { SveField { lo: 6, width: 4 } }, stride: 2, bias: 1, regfile: RF_Z, fixed: -1 }, SveDesc { role: ROLE_IMM, fields: ([SveField]) { SveField { lo: 10, width: 2 } }, fixed: -1, table: ([SveRow]) { SveRow { mask: 0x3, value: 0x0, sym: 20 }, SveRow { mask: 0x3, value: 0x1, sym: 18 }, SveRow { mask: 0x3, value: 0x2, sym: 21 }, SveRow { mask: 0x3, value: 0x3, sym: 19 } } }, SveDesc { role: ROLE_REG, fields: ([SveField]) { SveField { lo: 16, width: 4 } }, has_range: true, min: 0, max: 15, regfile: RF_Z, fixed: -1 }, SveDesc { role: ROLE_INDEX, fields: ([SveField]) { SveField { lo: 20, width: 1 } }, has_range: true, min: 0, max: 1, fixed: -1 }, SveDesc { role: ROLE_VL, fields: ([SveField]) { SveField { lo: 10, width: 1 } }, fixed: -1, table: ([SveRow]) { SveRow { mask: 0x1, value: 0x0, sym: 22 }, SveRow { mask: 0x1, value: 0x1, sym: 23 } } }, SveDesc { role: ROLE_REG, fields: ([SveField]) { SveField { lo: 5, width: 4 } }, regfile: RF_PN, fixed: -1 }, SveDesc { role: ROLE_REG, fields: ([SveField]) { SveField { lo: 0, width: 5 } }, regfile: RF_R64, fixed: -1 }, SveDesc { role: ROLE_IMM, fields: ([SveField]) { SveField { lo: 5, width: 8 } }, signed: true, has_range: true, min: -128, max: 127, alt_bit: 13, alt_shift: 8, fixed: -1 }, SveDesc { role: ROLE_REG, fields: ([SveField]) { SveField { lo: 16, width: 5 } }, regfile: RF_RAUTO, fixed: -1 }, SveDesc { role: ROLE_REG, fields: ([SveField]) { SveField { lo: 5, width: 5 } }, regfile: RF_RAUTO, fixed: -1 }, SveDesc { role: ROLE_ARNG, fields: ([SveField]) { SveField { lo: 16, width: 5 } }, fixed: -1, table: ([SveRow]) { SveRow { mask: 0x1, value: 0x1, sym: 0 }, SveRow { mask: 0x3, value: 0x2, sym: 1 }, SveRow { mask: 0x7, value: 0x4, sym: 2 }, SveRow { mask: 0xf, value: 0x8, sym: 3 }, SveRow { mask: 0x1f, value: 0x10, sym: 17 } } }, SveDesc { role: ROLE_INDEX, fields: ([SveField]) { SveField { lo: 16, width: 5 }, SveField { lo: 22, width: 2 } }, tsz: TSZ_INDEX, fixed: -1 }, SveDesc { role: ROLE_IMM, fields: ([SveField]) { SveField { lo: 5, width: 1 } }, fixed: -1, table: ([SveRow]) { SveRow { mask: 0x1, value: 0x0, sym: 24 }, SveRow { mask: 0x1, value: 0x1, sym: 25 } } }, SveDesc { role: ROLE_IMM, fields: ([SveField]) { SveField { lo: 16, width: 1 } }, fixed: -1, table: ([SveRow]) { SveRow { mask: 0x1, value: 0x0, sym: 18 }, SveRow { mask: 0x1, value: 0x1, sym: 19 } } }, SveDesc { role: ROLE_IMM, fixed: 26 }, SveDesc { role: ROLE_IMM, fields: ([SveField]) { SveField { lo: 5, width: 8 } }, fp8: true, fixed: -1 }, SveDesc { role: ROLE_REG, fields: ([SveField]) { SveField { lo: 5, width: 5 } }, regfile: RF_R64, sp: true, fixed: -1 }, SveDesc { role: ROLE_OFF, fields: ([SveField]) { SveField { lo: 16, width: 4 } }, signed: true, has_range: true, min: -16, max: 14, stride: 2, fixed: -1 }, SveDesc { role: ROLE_REG, fields: ([SveField]) { SveField { lo: 16, width: 5 } }, regfile: RF_R64, fixed: -1 }, SveDesc { role: ROLE_MOD, fields: ([SveField]) { SveField { lo: 22, width: 1 } }, fixed: -1, table: ([SveRow]) { SveRow { mask: 0x1, value: 0x0, sym: 16 }, SveRow { mask: 0x1, value: 0x1, sym: 15 } } }, SveDesc { role: ROLE_OFF, fields: ([SveField]) { SveField { lo: 16, width: 5 } }, has_range: true, min: 0, max: 31, fixed: -1 }, SveDesc { role: ROLE_MOD, fixed: 11 }, SveDesc { role: ROLE_AMOUNT, fixed: 14 }, SveDesc { role: ROLE_REG, fields: ([SveField]) { SveField { lo: 16, width: 5 } }, regfile: RF_R64, fixed: -1 }, SveDesc { role: ROLE_OFF, fields: ([SveField]) { SveField { lo: 16, width: 6 } }, has_range: true, min: 0, max: 63, fixed: -1 }, SveDesc { role: ROLE_AMOUNT, fixed: 13 }, SveDesc { role: ROLE_OFF, fields: ([SveField]) { SveField { lo: 16, width: 5 } }, has_range: true, min: 0, max: 124, stride: 4, fixed: -1 }, SveDesc { role: ROLE_REG, fields: ([SveField]) { SveField { lo: 0, width: 5 } }, bias: 1, modulo: 32, regfile: RF_Z, fixed: -1 }, SveDesc { role: ROLE_IMM, fields: ([SveField]) { SveField { lo: 16, width: 3 }, SveField { lo: 19, width: 2 }, SveField { lo: 22, width: 2 } }, tsz: TSZ_SHIFT_L, fixed: -1 }, SveDesc { role: ROLE_REG, fields: ([SveField]) { SveField { lo: 5, width: 3 } }, has_range: true, min: 8, max: 15, bias: 8, regfile: RF_PN, fixed: -1 }, SveDesc { role: ROLE_INDEX, fields: ([SveField]) { SveField { lo: 8, width: 2 } }, has_range: true, min: 0, max: 3, fixed: -1 }, SveDesc { role: ROLE_PRFOP, fields: ([SveField]) { SveField { lo: 0, width: 4 } }, fixed: -1, table: ([SveRow]) { SveRow { mask: 0xf, value: 0x0, sym: 27 }, SveRow { mask: 0xf, value: 0x1, sym: 28 }, SveRow { mask: 0xf, value: 0x2, sym: 29 }, SveRow { mask: 0xf, value: 0x3, sym: 30 }, SveRow { mask: 0xf, value: 0x4, sym: 31 }, SveRow { mask: 0xf, value: 0x5, sym: 32 }, SveRow { mask: 0x6, value: 0x6, sym: 33 }, SveRow { mask: 0xf, value: 0x8, sym: 34 }, SveRow { mask: 0xf, value: 0x9, sym: 35 }, SveRow { mask: 0xf, value: 0xa, sym: 36 }, SveRow { mask: 0xf, value: 0xb, sym: 37 }, SveRow { mask: 0xf, value: 0xc, sym: 38 }, SveRow { mask: 0xf, value: 0xd, sym: 39 } } }, SveDesc { role: ROLE_REG, fields: ([SveField]) { SveField { lo: 0, width: 5 } }, regfile: RF_V, vwidth: 64, fixed: -1 }, SveDesc { role: ROLE_REG, fields: ([SveField]) { SveField { lo: 0, width: 5 } }, regfile: RF_R32, fixed: -1 }, SveDesc { role: ROLE_IMM, fields: ([SveField]) { SveField { lo: 16, width: 4 } }, has_range: true, min: 1, max: 16, invert: 16, fixed: -1 } }, args: ([SveArg]) { SveArg { kind: K_ARNG, descs: ([uint16]) { 0, 1 } }, SveArg { kind: K_PRED_QUAL, descs: ([uint16]) { 2, 3 } }, SveArg { kind: K_ARNG, descs: ([uint16]) { 4, 1 } }, SveArg { kind: K_PRED_QUAL, descs: ([uint16]) { 2, 5 } }, SveArg { kind: K_ARNG, descs: ([uint16]) { 4, 7 } }, SveArg { kind: K_ARNG, descs: ([uint16]) { 0, 8 } }, SveArg { kind: K_ARNG, descs: ([uint16]) { 4, 9 } }, SveArg { kind: K_REG, descs: ([uint16]) { 2 } }, SveArg { kind: K_ARNG, descs: ([uint16]) { 10, 11 } }, SveArg { kind: K_MEM_VEC_INDEX, descs: ([uint16]) { 0, 7, 6, 7, 12, 13 } }, SveArg { kind: K_MEM_VEC_INDEX, descs: ([uint16]) { 0, 9, 6, 9, 14, 13 } }, SveArg { kind: K_IMM, descs: ([uint16]) { 17 } }, SveArg { kind: K_ARNG, descs: ([uint16]) { 4, 18 } }, SveArg { kind: K_REG, descs: ([uint16]) { 10 } }, SveArg { kind: K_IMM, descs: ([uint16]) { 22 } }, SveArg { kind: K_ARNG, descs: ([uint16]) { 0, 23 } }, SveArg { kind: K_ARNG, descs: ([uint16]) { 4, 23 } }, SveArg { kind: K_ARNG, descs: ([uint16]) { 0, 24 } }, SveArg { kind: K_ARNG, descs: ([uint16]) { 4, 25 } }, SveArg { kind: K_ARNG, descs: ([uint16]) { 0, 26 } }, SveArg { kind: K_ARNG, descs: ([uint16]) { 4, 26 } }, SveArg { kind: K_IMM, descs: ([uint16]) { 29 } }, SveArg { kind: K_ARNG_IDX, descs: ([uint16]) { 30, 26, 31 } }, SveArg { kind: K_ARNG, descs: ([uint16]) { 21, 1 } }, SveArg { kind: K_SPECIAL, descs: ([uint16]) { 32 } }, SveArg { kind: K_ARNG, descs: ([uint16]) { 33, 1 } }, SveArg { kind: K_REG, descs: ([uint16]) { 34 } }, SveArg { kind: K_ARNG, descs: ([uint16]) { 20, 1 } }, SveArg { kind: K_IMM, descs: ([uint16]) { 35 } }, SveArg { kind: K_PRED_QUAL, descs: ([uint16]) { 19, 3 } }, SveArg { kind: K_REG, descs: ([uint16]) { 36 } }, SveArg { kind: K_REG, descs: ([uint16]) { 37 } }, SveArg { kind: K_ARNG, descs: ([uint16]) { 4, 8 } }, SveArg { kind: K_ARNG_IDX, descs: ([uint16]) { 0, 38, 39 } }, SveArg { kind: K_ARNG, descs: ([uint16]) { 4, 38 } }, SveArg { kind: K_ARNG, descs: ([uint16]) { 21, 8 } }, SveArg { kind: K_IMM, descs: ([uint16]) { 40 } }, SveArg { kind: K_IMM, descs: ([uint16]) { 41 } }, SveArg { kind: K_IMM, descs: ([uint16]) { 42 } }, SveArg { kind: K_IMM, descs: ([uint16]) { 43 } }, SveArg { kind: K_LIST_RANGE, descs: ([uint16]) { 27, 26, 28, 26 } }, SveArg { kind: K_MEM_MUL_VL, descs: ([uint16]) { 44, 45 } }, SveArg { kind: K_LIST, descs: ([uint16]) { 4, 16 } }, SveArg { kind: K_LIST, descs: ([uint16]) { 4, 26 } }, SveArg { kind: K_MEM_EXT, descs: ([uint16]) { 44, 46 } }, SveArg { kind: K_MEM_VEC_INDEX, descs: ([uint16]) { 44, 6, 26, 47 } }, SveArg { kind: K_MEM_VEC_BASE, descs: ([uint16]) { 0, 26, 48 } }, SveArg { kind: K_LIST, descs: ([uint16]) { 4, 15 } }, SveArg { kind: K_MEM_EXT, descs: ([uint16]) { 44, 46, 49, 50 } }, SveArg { kind: K_MEM_VEC_INDEX, descs: ([uint16]) { 0, 9, 51 } }, SveArg { kind: K_MEM_OFF, descs: ([uint16]) { 44, 52 } }, SveArg { kind: K_MEM_EXT, descs: ([uint16]) { 44, 46, 49, 53 } }, SveArg { kind: K_MEM_VEC_BASE, descs: ([uint16]) { 0, 26, 54 } }, SveArg { kind: K_LIST, descs: ([uint16]) { 4, 16, 55, 16 } }, SveArg { kind: K_IMM, descs: ([uint16]) { 56 } }, SveArg { kind: K_REG_IDX, descs: ([uint16]) { 57, 58 } }, SveArg { kind: K_SPECIAL, descs: ([uint16]) { 59 } }, SveArg { kind: K_REG, descs: ([uint16]) { 60 } }, SveArg { kind: K_REG, descs: ([uint16]) { 61 } }, SveArg { kind: K_IMM, descs: ([uint16]) { 62 } } }, arg_lists: ([[uint16]]) { ([uint16]) { 2, 1, 2, 0 }, ([uint16]) { 8, 7, 0 }, ([uint16]) { 4, 9 }, ([uint16]) { 6, 10 }, ([uint16]) { 16, 15, 14 }, ([uint16]) { 20, 19, 22, 21 }, ([uint16]) { 26, 25, 24 }, ([uint16]) { 2, 29, 28 }, ([uint16]) { 31, 30 }, ([uint16]) { 2, 28 }, ([uint16]) { 34, 33 }, ([uint16]) { 12, 11 }, ([uint16]) { 32, 1, 32, 36 }, ([uint16]) { 13, 7, 5 }, ([uint16]) { 32, 1, 32, 5, 37 }, ([uint16]) { 35, 3, 5, 38 }, ([uint16]) { 32, 29, 39 }, ([uint16]) { 2, 31, 30 }, ([uint16]) { 42, 3, 44 }, ([uint16]) { 43, 3, 45 }, ([uint16]) { 42, 3, 50 }, ([uint16]) { 43, 3, 51 }, ([uint16]) { 43, 3, 52 }, ([uint16]) { 16, 15, 54 }, ([uint16]) { 23, 55 }, ([uint16]) { 56, 7, 46 }, ([uint16]) { 56, 7, 48 }, ([uint16]) { 57, 7, 17 }, ([uint16]) { 18, 40, 59 }, ([uint16]) { 47, 7, 49 }, ([uint16]) { 53, 7, 41 }, ([uint16]) { 58, 27 }, ([uint16]) { 23, 31, 30 } }, forms: ([SveForm]) { SveForm { mask: 0xffe0fc1f, value: 0x25a02000, op: 6, args: 8, gpr: 32 }, SveForm { mask: 0xffe0fc1f, value: 0x25e02000, op: 7, args: 8, gpr: 64 }, SveForm { mask: 0xff3fe3c0, value: 0x65188000, op: 10, args: 12 }, SveForm { mask: 0xff3ffc10, value: 0x25207010, op: 22, args: 24 }, SveForm { mask: 0xff3ffe00, value: 0x252b8800, op: 29, args: 31 }, SveForm { mask: 0xff3ffa00, value: 0x25208200, op: 4, args: 6 }, SveForm { mask: 0xffffe000, value: 0x65c02000, op: 11, args: 13 }, SveForm { mask: 0xfff0fc20, value: 0x45b02800, op: 26, args: 28 }, SveForm { mask: 0xff3fe010, value: 0x65122000, op: 13, args: 15 }, SveForm { mask: 0xff3fe000, value: 0x04000000, op: 0, args: 0 }, SveForm { mask: 0xff3fe000, value: 0x04052000, op: 1, args: 1 }, SveForm { mask: 0xffe0fc00, value: 0x04e04c00, op: 16, args: 17 }, SveForm { mask: 0xff3fe000, value: 0x04002000, op: 25, args: 27 }, SveForm { mask: 0xff3fc000, value: 0x2538c000, op: 8, args: 9 }, SveForm { mask: 0xff3ee000, value: 0x64008000, op: 12, args: 14 }, SveForm { mask: 0xff20fc10, value: 0x25201400, op: 30, args: 32, gpr: 64 }, SveForm { mask: 0xffe0f000, value: 0x0420a000, op: 2, args: 3 }, SveForm { mask: 0xff20fc00, value: 0x04209000, op: 3, args: 4 }, SveForm { mask: 0xff20fc00, value: 0x05202000, op: 8, args: 10 }, SveForm { mask: 0xffe0f000, value: 0x64e01000, op: 14, args: 5 }, SveForm { mask: 0xff20fc00, value: 0x04209c00, op: 21, args: 23 }, SveForm { mask: 0xffe0e010, value: 0x8400e000, op: 23, args: 25 }, SveForm { mask: 0xffe0e010, value: 0x8580c000, op: 24, args: 26 }, SveForm { mask: 0xfff0e000, value: 0xe430e000, op: 28, args: 30 }, SveForm { mask: 0xffa0f000, value: 0x04a0a000, op: 2, args: 2 }, SveForm { mask: 0xfffc0000, value: 0x05c00000, op: 9, args: 11 }, SveForm { mask: 0xffe0e000, value: 0xa4004000, op: 17, args: 18 }, SveForm { mask: 0xffe0e000, value: 0x8520c000, op: 19, args: 22 }, SveForm { mask: 0xffe0e000, value: 0xa500c000, op: 20, args: 21 }, SveForm { mask: 0xffe0e000, value: 0xe4202000, op: 27, args: 29 }, SveForm { mask: 0xff30e000, value: 0x0510c000, op: 15, args: 16 }, SveForm { mask: 0xffa0e000, value: 0x84004000, op: 17, args: 19 }, SveForm { mask: 0xffc0e000, value: 0x84408000, op: 18, args: 20 }, SveForm { mask: 0xff30c000, value: 0x05104000, op: 5, args: 7 } } }

// sveTestWords are decoded through Decode, GNUSyntax and GoSyntax. The GNU
// text is what llvm-mc 22 prints with -M no-aliases. There are two exceptions.
// LLVM prints DUPM with the immediate replicated to 64 bits, so those rows are
// GNU objdump 2.45's.
// And every disassembler spells a floating-point immediate differently (#2.0,
// #2.00000000, #2.000000000000000000e+00), so those rows use the one spelling
// Imm_fp has, which is also what the existing NEON FMOV tests expect. The Go text
// is the testdata line that pins the word in cmd/asm, or for dupm z3.b a line that
// cmd/asm assembles to it. None of it is this decoder's own output. Like
// decode_test.go, the comparison ignores spaces.
let sve_test_words = ([struct { word: uint32, gnu: string, plan9: string }]) { struct { word: uint32, gnu: string, plan9: string } { word: 0x25bf2320, gnu: "ctermeq w25, wzr", plan9: "CTERMEQW ZR, R25" }, struct { word: uint32, gnu: string, plan9: string } { word: 0x25ff2320, gnu: "ctermeq x25, xzr", plan9: "CTERMEQ ZR, R25" }, struct { word: uint32, gnu: string, plan9: string } { word: 0x65d89425, gnu: "fadd z5.d, p5/m, z5.d, #1.000000000000000000e+00", plan9: "ZFADD $(1.0), Z5.D, P5.M, Z5.D" }, struct { word: uint32, gnu: string, plan9: string } { word: 0x25a0717d, gnu: "pext p13.s, pn11[1]", plan9: "PPEXT PN11[1], P13.S" }, struct { word: uint32, gnu: string, plan9: string } { word: 0x25ab89df, gnu: "uqdecp wzr, p14.s", plan9: "PUQDECPW P14.S, ZR" }, struct { word: uint32, gnu: string, plan9: string } { word: 0x25e083a5, gnu: "cntp x5, pn13.d, vlx2", plan9: "PCNTP VLx2, PN13.D, R5" }, struct { word: uint32, gnu: string, plan9: string } { word: 0x65c02d4f, gnu: "faddv d15, p3, z10.d", plan9: "ZFADDVD Z10.D, P3, V15" }, struct { word: uint32, gnu: string, plan9: string } { word: 0x45ba284a, gnu: "sqrshrn z10.h, { z2.s, z3.s }, #6", plan9: "ZSQRSHRN $6, [Z2.S-Z3.S], Z10.H" }, struct { word: uint32, gnu: string, plan9: string } { word: 0x65d230e2, gnu: "fcmeq p2.d, p4/z, z7.d, #0.0", plan9: "ZFCMEQ $(0.0), Z7.D, P4.Z, P2.D" }, struct { word: uint32, gnu: string, plan9: string } { word: 0x04000de0, gnu: "add z0.b, p3/m, z0.b, z15.b", plan9: "ZADD Z15.B, Z0.B, P3.M, Z0.B" }, struct { word: uint32, gnu: string, plan9: string } { word: 0x04852f25, gnu: "addqv v5.4s, p3, z25.s", plan9: "ZADDQV Z25.S, P3, V5.S4" }, struct { word: uint32, gnu: string, plan9: string } { word: 0x04ed4e89, gnu: "index z9.d, x20, x13", plan9: "ZINDEX R13, R20, Z9.D" }, struct { word: uint32, gnu: string, plan9: string } { word: 0x04002cc2, gnu: "saddv d2, p3, z6.b", plan9: "ZSADDVD Z6.B, P3, V2" }, struct { word: uint32, gnu: string, plan9: string } { word: 0x2538c12b, gnu: "dup z11.b, #9", plan9: "ZDUP $9, Z11.B" }, struct { word: uint32, gnu: string, plan9: string } { word: 0x648091a4, gnu: "fcadd z4.s, p4/m, z4.s, z13.s, #90", plan9: "ZFCADD $90, Z13.S, Z4.S, P4.M, Z4.S" }, struct { word: uint32, gnu: string, plan9: string } { word: 0x2562154a, gnu: "whilelt p10.h, x10, x2", plan9: "PWHILELT R2, R10, P10.H" }, struct { word: uint32, gnu: string, plan9: string } { word: 0x0427a8d7, gnu: "adr z23.d, [z6.d, z7.d, sxtw #2]", plan9: "ZADR (Z7.D.SXTW<<2)(Z6.D), Z23.D" }, struct { word: uint32, gnu: string, plan9: string } { word: 0x04fa90f7, gnu: "asr z23.d, z7.d, #6", plan9: "ZASR $6, Z7.D, Z23.D" }, struct { word: uint32, gnu: string, plan9: string } { word: 0x05702379, gnu: "dup z25.q, z27.q[1]", plan9: "ZDUP Z27.Q[1], Z25.Q" }, struct { word: uint32, gnu: string, plan9: string } { word: 0x64e31c57, gnu: "fcmla z23.s, z2.s, z3.s[0], #270", plan9: "ZFCMLA $270, Z3.S[0], Z2.S, Z23.S" }, struct { word: uint32, gnu: string, plan9: string } { word: 0x04a69cf7, gnu: "lsl z23.d, z7.d, #6", plan9: "ZLSL $6, Z7.D, Z23.D" }, struct { word: uint32, gnu: string, plan9: string } { word: 0x8408ed4c, gnu: "prfb pstl3keep, p3, [z10.s, #8]", plan9: "ZPRFB 8(Z10.S), P3, PSTL3KEEP" }, struct { word: uint32, gnu: string, plan9: string } { word: 0x8588cfec, gnu: "prfd pstl3keep, p3, [sp, x8, lsl #3]", plan9: "PPRFD (R8<<3)(RSP), P3, PSTL3KEEP" }, struct { word: uint32, gnu: string, plan9: string } { word: 0xe43fefe8, gnu: "st2b { z8.b, z9.b }, p3, [sp, #-2, mul vl]", plan9: "ZST2B [Z8.B, Z9.B], P3, (-VL*2)(RSP)" }, struct { word: uint32, gnu: string, plan9: string } { word: 0x04b0a18d, gnu: "adr z13.s, [z12.s, z16.s]", plan9: "ZADR (Z16.S)(Z12.S), Z13.S" }, struct { word: uint32, gnu: string, plan9: string } { word: 0x05c00446, gnu: "dupm z6.h, #0x7", plan9: "ZDUPM $7, Z6.H" }, struct { word: uint32, gnu: string, plan9: string } { word: 0x05c00783, gnu: "dupm z3.b, #0x55", plan9: "ZDUPM $85, Z3.B" }, struct { word: uint32, gnu: string, plan9: string } { word: 0xa40651cd, gnu: "ld1b { z13.b }, p4/z, [x14, x6]", plan9: "ZLD1B (R6)(R14), P4.Z, [Z13.B]" }, struct { word: uint32, gnu: string, plan9: string } { word: 0x8523d819, gnu: "ld1w { z25.s }, p6/z, [z0.s, #12]", plan9: "ZLD1W 12(Z0.S), P6.Z, [Z25.S]" }, struct { word: uint32, gnu: string, plan9: string } { word: 0xa506d1cd, gnu: "ldnt1w { z13.s }, p4/z, [x14, x6, lsl #2]", plan9: "ZLDNT1W (R6<<2)(R14), P4.Z, [Z13.S]" }, struct { word: uint32, gnu: string, plan9: string } { word: 0xe4262de8, gnu: "st1q { z8.q }, p3, [z15.d, x6]", plan9: "ZST1Q [Z8.Q], P3, (R6)(Z15.D)" }, struct { word: uint32, gnu: string, plan9: string } { word: 0x0556c017, gnu: "fcpy z23.h, p6/m, #2.000000000000000000e+00", plan9: "ZFCPY $(2.0), P6.M, Z23.H" }, struct { word: uint32, gnu: string, plan9: string } { word: 0x84044c64, gnu: "ld1b { z4.s }, p3/z, [x3, z4.s, uxtw]", plan9: "ZLD1B (Z4.S.UXTW)(R3), P3.Z, [Z4.S]" }, struct { word: uint32, gnu: string, plan9: string } { word: 0x844691cd, gnu: "ld1rb { z13.b }, p4/z, [x14, #6]", plan9: "ZLD1RB 6(R14), P4.Z, [Z13.B]" }, struct { word: uint32, gnu: string, plan9: string } { word: 0x055540c6, gnu: "cpy z6.h, p5/m, #6", plan9: "ZCPY $6, P5.M, Z6.H" } }

function no_space(s: string) -> string {
    return strings::replace_all(s, " ", "")
}

function decode_word(w: uint32) -> (Inst, Error) {
    let b: [byte; 4] = ([byte; 4])::zero()
    binary::little_endian.put_uint32(b[..], w)
    return decode(b[..])
}

export function test_sve_decode_words(t: &testing::T) {
    use_sve_tables(t, sve_test_tables)
    for tt in sve_test_words {
        let (inst, err) = decode_word(tt.word)
        if err != nil {
            t.errorf("Decode(%#08x) = %v, want %q", tt.word, err, tt.gnu)
            continue
        }
        if inst.enc != tt.word {
            t.errorf("Decode(%#08x).Enc = %#08x", tt.word, inst.enc)
        }
        {
            let got = gnu_syntax(inst)
            if no_space(got) != no_space(tt.gnu) {
                t.errorf("Decode(%#08x) in GNU syntax = %q, want %q", tt.word, got, tt.gnu)
            }
        }
        {
            let got_1 = go_syntax(inst, 0, nil, nil)
            if got_1 != tt.plan9 {
                t.errorf("Decode(%#08x) in Go syntax = %q, want %q", tt.word, got_1, tt.plan9)
            }
        }
    }
}

// TestSVESampleTables decodes with the tables in sve_sample_gen_test.go, which
// instgen's TestSampleDecoderTables generates from its own test data, the
// unpredicated SVE ADD. Together the two tests take one instruction from the
// ARM XML to its disassembly.
export function test_sve_sample_tables(t: &testing::T) {
    use_sve_tables(t, SveTables { op_arm: sve_sample_op_arm, op_go: sve_sample_op_go, syms: sve_sample_syms, descs: sve_sample_descs, args: sve_sample_args, arg_lists: sve_sample_arg_lists, forms: sve_sample_forms })
    for tt in ([struct { word: uint32, gnu: string, plan9: string }]) { struct { word: uint32, gnu: string, plan9: string } { word: 0x04e702ed, gnu: "add z13.d, z23.d, z7.d", plan9: "ZADD Z7.D, Z23.D, Z13.D" }, struct { word: uint32, gnu: string, plan9: string } { word: 0x04220020, gnu: "add z0.b, z1.b, z2.b", plan9: "ZADD Z2.B, Z1.B, Z0.B" } } {
        let b: [byte; 4] = ([byte; 4])::zero()
        binary::little_endian.put_uint32(b[..], tt.word)
        let (inst, err) = decode(b[..])
        if err != nil {
            t.errorf("Decode(%#08x): %v", tt.word, err)
            continue
        }
        {
            let got = gnu_syntax(inst)
            if got != tt.gnu {
                t.errorf("Decode(%#08x) in GNU syntax = %q, want %q", tt.word, got, tt.gnu)
            }
        }
        {
            let got_1 = go_syntax(inst, 0, nil, nil)
            if got_1 != tt.plan9 {
                t.errorf("Decode(%#08x) in Go syntax = %q, want %q", tt.word, got_1, tt.plan9)
            }
        }
    }
    for w in ([uint32]) { 0x04000000, 0x04200400 } {
        let b_1: [byte; 4] = ([byte; 4])::zero()
        binary::little_endian.put_uint32(b_1[..], w)
        {
            let (inst_1, err_1) = decode(b_1[..])
            if err_1 == nil {
                t.errorf("Decode(%#08x) = %v, want an error: the sample has only the unpredicated ADD", w, inst_1)
            }
        }
    }
}

// TestSVEDecodeEdges covers spellings that the pinned words do not reach: the
// registers that the Go assembler renames, register 31 as a stack pointer and as
// the zero register, a register list that wraps, and the extremes of an offset.
// The GNU text is llvm-mc 22's with -M no-aliases. The Go text follows the
// pinned words' spelling, with R18 and R28 written as the assembler requires.
export function test_sve_decode_edges(t: &testing::T) {
    use_sve_tables(t, sve_test_tables)
    for tt in ([struct { name: string, word: uint32, gnu: string, plan9: string }]) { struct { name: string, word: uint32, gnu: string, plan9: string } { name: "R18 and R28 are renamed", word: 0x25fc2240, gnu: "ctermeq x18, x28", plan9: "CTERMEQ g, R18_PLATFORM" }, struct { name: string, word: uint32, gnu: string, plan9: string } { name: "31 is the zero register", word: 0x25ff23e0, gnu: "ctermeq xzr, xzr", plan9: "CTERMEQ ZR, ZR" }, struct { name: string, word: uint32, gnu: string, plan9: string } { name: "index is R18", word: 0xa41251cd, gnu: "ld1b { z13.b }, p4/z, [x14, x18]", plan9: "ZLD1B (R18_PLATFORM)(R14), P4.Z, [Z13.B]" }, struct { name: string, word: uint32, gnu: string, plan9: string } { name: "index is R28", word: 0xa41c51cd, gnu: "ld1b { z13.b }, p4/z, [x14, x28]", plan9: "ZLD1B (g)(R14), P4.Z, [Z13.B]" }, struct { name: string, word: uint32, gnu: string, plan9: string } { name: "31 as a base is the stack pointer", word: 0xa40653ed, gnu: "ld1b { z13.b }, p4/z, [sp, x6]", plan9: "ZLD1B (R6)(RSP), P4.Z, [Z13.B]" }, struct { name: string, word: uint32, gnu: string, plan9: string } { name: "negative immediate", word: 0x2538dfeb, gnu: "dup z11.b, #-1", plan9: "ZDUP $-1, Z11.B" }, struct { name: string, word: uint32, gnu: string, plan9: string } { name: "most negative immediate", word: 0x2538d00b, gnu: "dup z11.b, #-128", plan9: "ZDUP $-128, Z11.B" }, struct { name: string, word: uint32, gnu: string, plan9: string } { name: "numeric prefetch operation", word: 0x8588cfe6, gnu: "prfd #6, p3, [sp, x8, lsl #3]", plan9: "PPRFD (R8<<3)(RSP), P3, $6" }, struct { name: string, word: uint32, gnu: string, plan9: string } { name: "last numeric prefetch operation", word: 0x8588cfef, gnu: "prfd #15, p3, [sp, x8, lsl #3]", plan9: "PPRFD (R8<<3)(RSP), P3, $15" }, struct { name: string, word: uint32, gnu: string, plan9: string } { name: "a list wraps from Z31 to Z0", word: 0xe43fefff, gnu: "st2b { z31.b, z0.b }, p3, [sp, #-2, mul vl]", plan9: "ZST2B [Z31.B, Z0.B], P3, (-VL*2)(RSP)" }, struct { name: string, word: uint32, gnu: string, plan9: string } { name: "a list ends at Z31", word: 0xe43feffe, gnu: "st2b { z30.b, z31.b }, p3, [sp, #-2, mul vl]", plan9: "ZST2B [Z30.B, Z31.B], P3, (-VL*2)(RSP)" }, struct { name: string, word: uint32, gnu: string, plan9: string } { name: "largest MUL VL offset", word: 0xe437efe8, gnu: "st2b { z8.b, z9.b }, p3, [sp, #14, mul vl]", plan9: "ZST2B [Z8.B, Z9.B], P3, (VL*14)(RSP)" }, struct { name: string, word: uint32, gnu: string, plan9: string } { name: "smallest MUL VL offset", word: 0xe438efe8, gnu: "st2b { z8.b, z9.b }, p3, [sp, #-16, mul vl]", plan9: "ZST2B [Z8.B, Z9.B], P3, (-VL*16)(RSP)" } } {
        let (inst, err) = decode_word(tt.word)
        if err != nil {
            t.errorf("%s: Decode(%#08x) = %v", tt.name, tt.word, err)
            continue
        }
        {
            let got = gnu_syntax(inst)
            if no_space(got) != no_space(tt.gnu) {
                t.errorf("%s: GNU syntax = %q, want %q", tt.name, got, tt.gnu)
            }
        }
        {
            let got_1 = go_syntax(inst, 0, nil, nil)
            if got_1 != tt.plan9 {
                t.errorf("%s: Go syntax = %q, want %q", tt.name, got_1, tt.plan9)
            }
        }
    }
}

// TestSVEDecodeDeclines checks words that match a form's mask and value but
// that one of its operands cannot resolve. llvm-mc 22 calls each of them an
// invalid encoding. Words that the descriptors accept but the architecture
// forbids, such as a reserved register number, are for sveReject.
export function test_sve_decode_declines(t: &testing::T) {
    use_sve_tables(t, sve_test_tables)
    for tt in ([struct { name: string, word: uint32 }]) { struct { name: string, word: uint32 } { name: "element size field is zero in a shift", word: 0x042290f7 }, struct { name: string, word: uint32 } { name: "element size field is zero in a narrowing shift", word: 0x4522284a }, struct { name: string, word: uint32 } { name: "element size field is zero in a left shift", word: 0x04269cf7 }, struct { name: string, word: uint32 } { name: "logical immediate with all bits set", word: 0x05c3ffe6 } } {
        {
            let (inst, err) = decode_word(tt.word)
            if err == nil {
                t.errorf("%s: Decode(%#08x) = %v, want an error", tt.name, tt.word, inst)
            }
        }
    }
}

// TestSVEDecodeWithoutTables checks that the runtime is inert when no tables are
// installed, so a stripped-down build of the package behaves as the stock
// decoder does.
export function test_sve_decode_without_tables(t: &testing::T) {
    use_sve_tables(t, SveTables {})
    for tt in sve_test_words {
        {
            let (inst, err) = decode_word(tt.word)
            if err != err_unknown {
                t.errorf("Decode(%#08x) = %v, %v, want errUnknown", tt.word, inst, err)
            }
        }
    }
    if sve_is_op(SVE_OP_BASE) {
        t.errorf("sveIsOp(sveOpBase) with no tables")
    }
}

// TestSVEDecodeNeonUnchanged checks that installing SVE tables moves no existing
// answer: stock words decode to the same text with and without them.
export function test_sve_decode_neon_unchanged(t: &testing::T) {
    let words = ([uint32]) { 0x8b020020, 0x4ea18400, 0x4e20d400, 0x0e000400, 0xd503201f, 0xa9bf7bfd }
    let decode_1 = function() -> [string] {
        let mutable out: [string] = nil
        for w in words {
            let (inst, err) = decode_word(w)
            out = out.appending(fmt::sprint(gnu_syntax(inst), "|", go_syntax(inst, 0, nil, nil), "|", err))
        }
        return out
    }
    let want = decode_1()
    use_sve_tables(t, sve_test_tables)
    for (i, got) in decode_1() {
        if got != want[i] {
            t.errorf("Decode(%#08x) with SVE tables = %q, without = %q", words[i], got, want[i])
        }
    }
}

export function test_sve_reject(t: &testing::T) {
    let mutable tables = sve_test_tables
    tables.forms = (nil as [SveForm]).extend(tables.forms)
    for i in 0..<tables.forms.length() {
        if tables.forms[i].op == 0 {
            tables.forms[i].reject = 7
            let mutable later = tables.forms[i]
            later.reject = 0
            tables.forms = tables.forms.appending(later)
        }
    }
    use_sve_tables(t, tables)
    const WORD = 0x04000de0
    {
        let (_, err) = decode_word(WORD)
        if err != nil {
            t.fatalf("Decode(%#08x) = %v", WORD, err)
        }
    }
    let old = sve_reject
    t.cleanup(function() {
        sve_reject = old
    })
    let mutable seen: [integer] = nil
    sve_reject = function(class: integer, w: uint32) -> boolean {
        seen = seen.appending(class)
        return w == WORD
    }
    {
        let (inst, err_1) = decode_word(WORD)
        if err_1 == nil {
            t.errorf("Decode(%#08x) = %v with the form rejected, want an error", WORD, inst)
        }
    }
    if (seen.length() == 0) or (seen[0] != 7) {
        t.errorf("sveReject was called with classes %v, want 7 first", seen)
    }
    {
        let (_, err_2) = decode_word(WORD ^ (1 << 5))
        if err_2 != nil {
            t.errorf("Decode of a different word = %v, want it unaffected", err_2)
        }
    }
}

export function test_sve_ops(t: &testing::T) {
    if SVE_OP_BASE < (opstr.length() as Op) {
        t.fatalf("sveOpBase = %d overlaps the %d stock ops", SVE_OP_BASE, opstr.length())
    }
    use_sve_tables(t, sve_test_tables)
    for (i, name) in sve_test_tables.op_arm {
        let op = SVE_OP_BASE + (i as Op)
        if not sve_is_op(op) {
            t.errorf("sveIsOp(%d) = false", op)
        }
        {
            let got = op.string()
            if got != name {
                t.errorf("Op(%d).String() = %q, want %q", op, got, name)
            }
        }
    }
    let past = SVE_OP_BASE + (sve_test_tables.op_arm.length() as Op)
    if sve_is_op(past) or sve_is_op(SVE_OP_BASE - 1) {
        t.errorf("sveIsOp is true outside the table")
    }
    {
        let (got_1, want) = (past.string(), fmt::sprintf("Op(%d)", (past as integer)))
        if got_1 != want {
            t.errorf("Op(%d).String() = %q, want %q", past, got_1, want)
        }
    }
    {
        let got_2 = ADD.string()
        if got_2 != "ADD" {
            t.errorf("ADD.String() = %q", got_2)
        }
    }
}

// TestSVETestTablesCoverRuntime checks that sveTestTables uses every operand
// kind, every register file and every knob, so that a case added to the runtime
// without a form that reaches it shows up here.
export function test_sve_test_tables_cover_runtime(t: &testing::T) {
    let tab = sve_test_tables
    let mutable kinds = ({Kind: boolean})::new()
    for a in tab.args {
        kinds[a.kind] = true
    }
    {
        let mutable k = K_ARNG
        while k <= K_MEM_VEC_INDEX {
            if not kinds[k] {
                t.errorf("no form uses operand kind %d", k)
            }
            k += 1
        }
    }
    let mutable roles = ({Role: boolean})::new()
    let mutable files = ({Regfile: boolean})::new()
    let mutable tsz = ({TszMode: boolean})::new()
    let mutable knobs = ({string: boolean})::new()
    for d in tab.descs {
        roles[d.role] = true
        files[d.regfile] = true
        tsz[d.tsz] = true
        for (name, used) in ({string: boolean}) { "signed": d.signed, "range": d.has_range, "stride": d.stride != 0, "bias": d.bias != 0, "modulo": d.modulo != 0, "sp": d.sp, "alt": d.alt_bit != 0, "fixed": d.fixed >= 0, "table": d.table.length() != 0, "fp8": d.fp8, "bitmask": d.bitmask, "vwidth": d.vwidth != 0, "invert": d.invert != 0, "multipart": d.fields.length() > 1 } {
            knobs[name] = knobs[name] or used
        }
    }
    {
        let mutable r = ROLE_REG
        while r <= ROLE_PRFOP {
            if not roles[r] {
                t.errorf("no descriptor has role %d", r)
            }
            r += 1
        }
    }
    {
        let mutable f = RF_Z
        while f <= RF_V {
            if not files[f] {
                t.errorf("no descriptor names register file %d", f)
            }
            f += 1
        }
    }
    {
        let mutable m = TSZ_INDEX
        while m <= TSZ_SHIFT_L {
            if not tsz[m] {
                t.errorf("no descriptor uses element-size mode %d", m)
            }
            m += 1
        }
    }
    for name_1 in ([string]) { "signed", "range", "stride", "bias", "modulo", "sp", "alt", "fixed", "table", "fp8", "bitmask", "vwidth", "invert", "multipart" } {
        if not knobs[name_1] {
            t.errorf("no descriptor uses knob %q", name_1)
        }
    }
    for f_1 in tab.forms {
        if strings::has_prefix(tab.op_arm[f_1.op], "ST") {
            return
        }
    }
    t.errorf("no form is a store")
}

export function test_sve_desc_value(t: &testing::T) {
    for tt in ([struct { name: string, d: SveDesc, word: uint32, want: int64, ok: boolean }]) { struct { name: string, d: SveDesc, word: uint32, want: int64, ok: boolean } { name: "plain", d: SveDesc { fields: ([SveField]) { SveField { lo: 5, width: 5 } } }, word: 0x1f << 5, want: 31, ok: true }, struct { name: string, d: SveDesc, word: uint32, want: int64, ok: boolean } { name: "low part first", d: SveDesc { fields: ([SveField]) { SveField { lo: 16, width: 3 }, SveField { lo: 22, width: 2 } } }, word: (5 << 16) | (2 << 22), want: 5 | (2 << 3), ok: true }, struct { name: string, d: SveDesc, word: uint32, want: int64, ok: boolean } { name: "signed negative", d: SveDesc { fields: ([SveField]) { SveField { lo: 5, width: 6 } }, signed: true }, word: 0x3f << 5, want: -1, ok: true }, struct { name: string, d: SveDesc, word: uint32, want: int64, ok: boolean } { name: "signed most negative", d: SveDesc { fields: ([SveField]) { SveField { lo: 5, width: 6 } }, signed: true }, word: 0x20 << 5, want: -32, ok: true }, struct { name: string, d: SveDesc, word: uint32, want: int64, ok: boolean } { name: "signed positive", d: SveDesc { fields: ([SveField]) { SveField { lo: 5, width: 6 } }, signed: true }, word: 0x1f << 5, want: 31, ok: true }, struct { name: string, d: SveDesc, word: uint32, want: int64, ok: boolean } { name: "signed across parts", d: SveDesc { fields: ([SveField]) { SveField { lo: 0, width: 2 }, SveField { lo: 10, width: 2 } }, signed: true }, word: (3 << 10) | 1, want: -3, ok: true }, struct { name: string, d: SveDesc, word: uint32, want: int64, ok: boolean } { name: "stride", d: SveDesc { fields: ([SveField]) { SveField { lo: 16, width: 4 } }, stride: 2 }, word: 3 << 16, want: 6, ok: true }, struct { name: string, d: SveDesc, word: uint32, want: int64, ok: boolean } { name: "stride and bias", d: SveDesc { fields: ([SveField]) { SveField { lo: 1, width: 3 } }, stride: 2, bias: 1 }, word: 3 << 1, want: 7, ok: true }, struct { name: string, d: SveDesc, word: uint32, want: int64, ok: boolean } { name: "bias", d: SveDesc { fields: ([SveField]) { SveField { lo: 0, width: 3 } }, has_range: true, min: 8, max: 15, bias: 8 }, word: 5, want: 13, ok: true }, struct { name: string, d: SveDesc, word: uint32, want: int64, ok: boolean } { name: "modulo wraps", d: SveDesc { fields: ([SveField]) { SveField { lo: 0, width: 5 } }, bias: 1, modulo: 32 }, word: 31, want: 0, ok: true }, struct { name: string, d: SveDesc, word: uint32, want: int64, ok: boolean } { name: "modulo in range", d: SveDesc { fields: ([SveField]) { SveField { lo: 0, width: 5 } }, bias: 1, modulo: 32 }, word: 4, want: 5, ok: true }, struct { name: string, d: SveDesc, word: uint32, want: int64, ok: boolean } { name: "range ok at the top", d: SveDesc { fields: ([SveField]) { SveField { lo: 5, width: 4 } }, has_range: true, max: 14 }, word: 14 << 5, want: 14, ok: true }, struct { name: string, d: SveDesc, word: uint32, want: int64, ok: boolean } { name: "modulo of a negative value", d: SveDesc { fields: ([SveField]) { SveField { lo: 0, width: 3 } }, signed: true, modulo: 8 }, word: 7, want: 7, ok: true }, struct { name: string, d: SveDesc, word: uint32, want: int64, ok: boolean } { name: "range exceeded", d: SveDesc { fields: ([SveField]) { SveField { lo: 5, width: 4 } }, has_range: true, max: 14 }, word: 15 << 5, want: 0, ok: false }, struct { name: string, d: SveDesc, word: uint32, want: int64, ok: boolean } { name: "range below", d: SveDesc { fields: ([SveField]) { SveField { lo: 0, width: 3 } }, has_range: true, min: 2, max: 7 }, word: 1, want: 0, ok: false }, struct { name: string, d: SveDesc, word: uint32, want: int64, ok: boolean } { name: "alternative shift off", d: SveDesc { fields: ([SveField]) { SveField { lo: 5, width: 8 } }, alt_bit: 13, alt_shift: 8 }, word: 9 << 5, want: 9, ok: true }, struct { name: string, d: SveDesc, word: uint32, want: int64, ok: boolean } { name: "alternative shift on", d: SveDesc { fields: ([SveField]) { SveField { lo: 5, width: 8 } }, alt_bit: 13, alt_shift: 8 }, word: (9 << 5) | (1 << 13), want: 9 << 8, ok: true }, struct { name: string, d: SveDesc, word: uint32, want: int64, ok: boolean } { name: "range before alternative shift", d: SveDesc { fields: ([SveField]) { SveField { lo: 5, width: 8 } }, signed: true, has_range: true, min: -128, max: 127, alt_bit: 13, alt_shift: 8 }, word: (0xff << 5) | (1 << 13), want: -1 << 8, ok: true }, struct { name: string, d: SveDesc, word: uint32, want: int64, ok: boolean } { name: "invert", d: SveDesc { fields: ([SveField]) { SveField { lo: 16, width: 4 } }, has_range: true, min: 1, max: 16, invert: 16 }, word: 3 << 16, want: 13, ok: true }, struct { name: string, d: SveDesc, word: uint32, want: int64, ok: boolean } { name: "invert out of range", d: SveDesc { fields: ([SveField]) { SveField { lo: 16, width: 4 } }, has_range: true, min: 1, max: 15, invert: 16 }, word: 0, want: 0, ok: false }, struct { name: string, d: SveDesc, word: uint32, want: int64, ok: boolean } { name: "invert at the top of the range", d: SveDesc { fields: ([SveField]) { SveField { lo: 16, width: 3 } }, has_range: true, min: 1, max: 8, invert: 8 }, word: 0, want: 8, ok: true }, struct { name: string, d: SveDesc, word: uint32, want: int64, ok: boolean } { name: "invert at the bottom of the range", d: SveDesc { fields: ([SveField]) { SveField { lo: 16, width: 3 } }, has_range: true, min: 1, max: 7, invert: 8 }, word: 7 << 16, want: 1, ok: true } } {
        let (got, ok) = tt.d.value(tt.word)
        if (got != tt.want) or (ok != tt.ok) {
            t.errorf("%s: value(%#x) = %d, %v, want %d, %v", tt.name, tt.word, got, ok, tt.want, tt.ok)
        }
    }
}

export function test_sve_desc_esize_value(t: &testing::T) {
    let d = function(m: TszMode) -> &SveDesc {
        return &SveDesc { fields: ([SveField]) { SveField { lo: 0, width: 7 } }, tsz: m }
    }
    for tt in ([struct { name: string, m: TszMode, field: uint32, esize: int64, want: int64, ok: boolean }]) { struct { name: string, m: TszMode, field: uint32, esize: int64, want: int64, ok: boolean } { name: "index in bytes", m: TSZ_INDEX, field: 0b0101011, esize: 8, want: 0b010101, ok: true }, struct { name: string, m: TszMode, field: uint32, esize: int64, want: int64, ok: boolean } { name: "index in halfwords", m: TSZ_INDEX, field: 0b0010110, esize: 16, want: 0b00101, ok: true }, struct { name: string, m: TszMode, field: uint32, esize: int64, want: int64, ok: boolean } { name: "index in words", m: TSZ_INDEX, field: 0b0001100, esize: 32, want: 0b0001, ok: true }, struct { name: string, m: TszMode, field: uint32, esize: int64, want: int64, ok: boolean } { name: "index in doublewords", m: TSZ_INDEX, field: 0b0111000, esize: 64, want: 0b011, ok: true }, struct { name: string, m: TszMode, field: uint32, esize: int64, want: int64, ok: boolean } { name: "index in quadwords", m: TSZ_INDEX, field: 0b1110000, esize: 128, want: 0b11, ok: true }, struct { name: string, m: TszMode, field: uint32, esize: int64, want: int64, ok: boolean } { name: "right shift by one", m: TSZ_SHIFT_R, field: (2 * 16) - 1, esize: 16, want: 1, ok: true }, struct { name: string, m: TszMode, field: uint32, esize: int64, want: int64, ok: boolean } { name: "right shift by esize", m: TSZ_SHIFT_R, field: 16, esize: 16, want: 16, ok: true }, struct { name: string, m: TszMode, field: uint32, esize: int64, want: int64, ok: boolean } { name: "right shift too large", m: TSZ_SHIFT_R, field: 15, esize: 16, want: 0, ok: false }, struct { name: string, m: TszMode, field: uint32, esize: int64, want: int64, ok: boolean } { name: "right shift too small", m: TSZ_SHIFT_R, field: 2 * 16, esize: 16, want: 0, ok: false }, struct { name: string, m: TszMode, field: uint32, esize: int64, want: int64, ok: boolean } { name: "left shift by zero", m: TSZ_SHIFT_L, field: 32, esize: 32, want: 0, ok: true }, struct { name: string, m: TszMode, field: uint32, esize: int64, want: int64, ok: boolean } { name: "left shift by esize-1", m: TSZ_SHIFT_L, field: 63, esize: 32, want: 31, ok: true }, struct { name: string, m: TszMode, field: uint32, esize: int64, want: int64, ok: boolean } { name: "left shift too large", m: TSZ_SHIFT_L, field: 64, esize: 32, want: 0, ok: false }, struct { name: string, m: TszMode, field: uint32, esize: int64, want: int64, ok: boolean } { name: "left shift negative", m: TSZ_SHIFT_L, field: 31, esize: 32, want: 0, ok: false }, struct { name: string, m: TszMode, field: uint32, esize: int64, want: int64, ok: boolean } { name: "no element size", m: TSZ_SHIFT_L, field: 5, esize: 0, want: 0, ok: false } } {
        let (got, ok) = d(tt.m).esize_value(tt.field, tt.esize)
        if (got != tt.want) or (ok != tt.ok) {
            t.errorf("%s: esizeValue(%#b, %d) = %d, %v, want %d, %v", tt.name, tt.field, tt.esize, got, ok, tt.want, tt.ok)
        }
    }
}

export function test_sve_decode_bit_masks(t: &testing::T) {
    for tt in ([struct { n: uint32, immr: uint32, imms: uint32, want: uint64, ok: boolean }]) { struct { n: uint32, immr: uint32, imms: uint32, want: uint64, ok: boolean } { n: 0, immr: 0b000000, imms: 0b111100, want: 0x55, ok: true }, struct { n: uint32, immr: uint32, imms: uint32, want: uint64, ok: boolean } { n: 0, immr: 0b000001, imms: 0b111100, want: 0xaa, ok: true }, struct { n: uint32, immr: uint32, imms: uint32, want: uint64, ok: boolean } { n: 0, immr: 0b111111, imms: 0b111100, want: 0xaa, ok: true }, struct { n: uint32, immr: uint32, imms: uint32, want: uint64, ok: boolean } { n: 0, immr: 0b000000, imms: 0b111000, want: 0x11, ok: true }, struct { n: uint32, immr: uint32, imms: uint32, want: uint64, ok: boolean } { n: 0, immr: 0b000001, imms: 0b111001, want: 0x99, ok: true }, struct { n: uint32, immr: uint32, imms: uint32, want: uint64, ok: boolean } { n: 0, immr: 0b000001, imms: 0b111010, want: 0xbb, ok: true }, struct { n: uint32, immr: uint32, imms: uint32, want: uint64, ok: boolean } { n: 0, immr: 0b000011, imms: 0b111010, want: 0xee, ok: true }, struct { n: uint32, immr: uint32, imms: uint32, want: uint64, ok: boolean } { n: 0, immr: 0b000000, imms: 0b111011, want: 0, ok: false }, struct { n: uint32, immr: uint32, imms: uint32, want: uint64, ok: boolean } { n: 0, immr: 0b000000, imms: 0b110000, want: 0x1, ok: true }, struct { n: uint32, immr: uint32, imms: uint32, want: uint64, ok: boolean } { n: 0, immr: 0b000000, imms: 0b110001, want: 0x3, ok: true }, struct { n: uint32, immr: uint32, imms: uint32, want: uint64, ok: boolean } { n: 0, immr: 0b000010, imms: 0b110011, want: 0xc3, ok: true }, struct { n: uint32, immr: uint32, imms: uint32, want: uint64, ok: boolean } { n: 1, immr: 0b000000, imms: 0b000000, want: 0x1, ok: true }, struct { n: uint32, immr: uint32, imms: uint32, want: uint64, ok: boolean } { n: 1, immr: 0b000001, imms: 0b000000, want: 0x8000000000000000, ok: true }, struct { n: uint32, immr: uint32, imms: uint32, want: uint64, ok: boolean } { n: 1, immr: 0b000000, imms: 0b111110, want: 0x7fffffffffffffff, ok: true }, struct { n: uint32, immr: uint32, imms: uint32, want: uint64, ok: boolean } { n: 1, immr: 0b000000, imms: 0b111111, want: 0, ok: false }, struct { n: uint32, immr: uint32, imms: uint32, want: uint64, ok: boolean } { n: 0, immr: 0b000000, imms: 0b111111, want: 0, ok: false }, struct { n: uint32, immr: uint32, imms: uint32, want: uint64, ok: boolean } { n: 0, immr: 0b000000, imms: 0b000000, want: 0x1, ok: true }, struct { n: uint32, immr: uint32, imms: uint32, want: uint64, ok: boolean } { n: 0, immr: 0b000101, imms: 0b100101, want: 0xf801, ok: true }, struct { n: uint32, immr: uint32, imms: uint32, want: uint64, ok: boolean } { n: 0, immr: 0b000011, imms: 0b001010, want: 0xe00000ff, ok: true }, struct { n: uint32, immr: uint32, imms: uint32, want: uint64, ok: boolean } { n: 0, immr: 0b000000, imms: 0b111110, want: 0, ok: false }, struct { n: uint32, immr: uint32, imms: uint32, want: uint64, ok: boolean } { n: 0, immr: 0b000000, imms: 0b111101, want: 0, ok: false }, struct { n: uint32, immr: uint32, imms: uint32, want: uint64, ok: boolean } { n: 1, immr: 0b111111, imms: 0b000101, want: 0x7e, ok: true }, struct { n: uint32, immr: uint32, imms: uint32, want: uint64, ok: boolean } { n: 0, immr: 0b000100, imms: 0b000111, want: 0xf000000f, ok: true } } {
        let (got, ok) = decode_bit_masks((tt.n << 12) | (tt.immr << 6) | tt.imms)
        if (got != tt.want) or (ok != tt.ok) {
            t.errorf("decodeBitMasks(N=%d immr=%#b imms=%#b) = %#x, %v, want %#x, %v", tt.n, tt.immr, tt.imms, got, ok, tt.want, tt.ok)
        }
    }
}

export function test_sve_desc_reg(t: &testing::T) {
    let d = function(f: Regfile, lo: integer, width: integer) -> &SveDesc {
        return &SveDesc { fields: ([SveField]) { SveField { lo: lo, width: width } }, regfile: f, fixed: -1 }
    }
    for tt in ([struct { name: string, d: &SveDesc, word: uint32, esize: int64, gpr_width: int64, want: Reg, ok: boolean }]) { struct { name: string, d: &SveDesc, word: uint32, esize: int64, gpr_width: int64, want: Reg, ok: boolean } { name: "Z", d: d(RF_Z, 5, 5), word: 31 << 5, esize: 0, gpr_width: 0, want: Z31, ok: true }, struct { name: string, d: &SveDesc, word: uint32, esize: int64, gpr_width: int64, want: Reg, ok: boolean } { name: "P", d: d(RF_P, 10, 4), word: 15 << 10, esize: 0, gpr_width: 0, want: P15, ok: true }, struct { name: string, d: &SveDesc, word: uint32, esize: int64, gpr_width: int64, want: Reg, ok: boolean } { name: "PN", d: d(RF_PN, 5, 4), word: 8 << 5, esize: 0, gpr_width: 0, want: PN8, ok: true }, struct { name: string, d: &SveDesc, word: uint32, esize: int64, gpr_width: int64, want: Reg, ok: boolean } { name: "R32", d: d(RF_R32, 0, 5), word: 30, esize: 0, gpr_width: 0, want: W30, ok: true }, struct { name: string, d: &SveDesc, word: uint32, esize: int64, gpr_width: int64, want: Reg, ok: boolean } { name: "R64", d: d(RF_R64, 0, 5), word: 30, esize: 0, gpr_width: 0, want: X30, ok: true }, struct { name: string, d: &SveDesc, word: uint32, esize: int64, gpr_width: int64, want: Reg, ok: boolean } { name: "R64 register 31 is the zero register", d: d(RF_R64, 0, 5), word: 31, esize: 0, gpr_width: 0, want: XZR, ok: true }, struct { name: string, d: &SveDesc, word: uint32, esize: int64, gpr_width: int64, want: Reg, ok: boolean } { name: "R32 register 31", d: d(RF_R32, 0, 5), word: 31, esize: 0, gpr_width: 0, want: WZR, ok: true }, struct { name: string, d: &SveDesc, word: uint32, esize: int64, gpr_width: int64, want: Reg, ok: boolean } { name: "automatic width from a 64-bit element", d: d(RF_RAUTO, 0, 5), word: 3, esize: 64, gpr_width: 0, want: X3, ok: true }, struct { name: string, d: &SveDesc, word: uint32, esize: int64, gpr_width: int64, want: Reg, ok: boolean } { name: "automatic width from a 32-bit element", d: d(RF_RAUTO, 0, 5), word: 3, esize: 32, gpr_width: 0, want: W3, ok: true }, struct { name: string, d: &SveDesc, word: uint32, esize: int64, gpr_width: int64, want: Reg, ok: boolean } { name: "automatic width from a 16-bit element", d: d(RF_RAUTO, 0, 5), word: 3, esize: 16, gpr_width: 0, want: W3, ok: true }, struct { name: string, d: &SveDesc, word: uint32, esize: int64, gpr_width: int64, want: Reg, ok: boolean } { name: "automatic width pinned to 64", d: d(RF_RAUTO, 0, 5), word: 3, esize: 8, gpr_width: 64, want: X3, ok: true }, struct { name: string, d: &SveDesc, word: uint32, esize: int64, gpr_width: int64, want: Reg, ok: boolean } { name: "automatic width pinned to 32", d: d(RF_RAUTO, 0, 5), word: 3, esize: 64, gpr_width: 32, want: W3, ok: true }, struct { name: string, d: &SveDesc, word: uint32, esize: int64, gpr_width: int64, want: Reg, ok: boolean } { name: "V from a byte element", d: d(RF_V, 0, 5), word: 7, esize: 8, gpr_width: 0, want: B7, ok: true }, struct { name: string, d: &SveDesc, word: uint32, esize: int64, gpr_width: int64, want: Reg, ok: boolean } { name: "V from a halfword element", d: d(RF_V, 0, 5), word: 7, esize: 16, gpr_width: 0, want: H7, ok: true }, struct { name: string, d: &SveDesc, word: uint32, esize: int64, gpr_width: int64, want: Reg, ok: boolean } { name: "V from a word element", d: d(RF_V, 0, 5), word: 7, esize: 32, gpr_width: 0, want: S7, ok: true }, struct { name: string, d: &SveDesc, word: uint32, esize: int64, gpr_width: int64, want: Reg, ok: boolean } { name: "V from a doubleword element", d: d(RF_V, 0, 5), word: 7, esize: 64, gpr_width: 0, want: D7, ok: true }, struct { name: string, d: &SveDesc, word: uint32, esize: int64, gpr_width: int64, want: Reg, ok: boolean } { name: "V from a quadword element", d: d(RF_V, 0, 5), word: 7, esize: 128, gpr_width: 0, want: Q7, ok: true }, struct { name: string, d: &SveDesc, word: uint32, esize: int64, gpr_width: int64, want: Reg, ok: boolean } { name: "V with no element size", d: d(RF_V, 0, 5), word: 7, esize: 0, gpr_width: 0, want: V7, ok: true }, struct { name: string, d: &SveDesc, word: uint32, esize: int64, gpr_width: int64, want: Reg, ok: boolean } { name: "V with a stated width", d: &SveDesc { fields: ([SveField]) { SveField { lo: 0, width: 5 } }, regfile: RF_V, vwidth: 64, fixed: -1 }, word: 7, esize: 8, gpr_width: 0, want: D7, ok: true }, struct { name: string, d: &SveDesc, word: uint32, esize: int64, gpr_width: int64, want: Reg, ok: boolean } { name: "negative", d: &SveDesc { fields: ([SveField]) { SveField { lo: 0, width: 3 } }, signed: true, regfile: RF_Z, fixed: -1 }, word: 7, esize: 0, gpr_width: 0, want: 0, ok: false }, struct { name: string, d: &SveDesc, word: uint32, esize: int64, gpr_width: int64, want: Reg, ok: boolean } { name: "no file", d: d(RF_NONE, 0, 5), word: 7, esize: 0, gpr_width: 0, want: 0, ok: false }, struct { name: string, d: &SveDesc, word: uint32, esize: int64, gpr_width: int64, want: Reg, ok: boolean } { name: "PN15", d: d(RF_PN, 5, 4), word: 15 << 5, esize: 0, gpr_width: 0, want: PN15, ok: true }, struct { name: string, d: &SveDesc, word: uint32, esize: int64, gpr_width: int64, want: Reg, ok: boolean } { name: "V31 as a quadword", d: d(RF_V, 0, 5), word: 31, esize: 128, gpr_width: 0, want: Q31, ok: true }, struct { name: string, d: &SveDesc, word: uint32, esize: int64, gpr_width: int64, want: Reg, ok: boolean } { name: "R64 31", d: d(RF_R64, 0, 5), word: 31, esize: 0, gpr_width: 0, want: XZR, ok: true }, struct { name: string, d: &SveDesc, word: uint32, esize: int64, gpr_width: int64, want: Reg, ok: boolean } { name: "Z32", d: d(RF_Z, 0, 6), word: 32, esize: 0, gpr_width: 0, want: 0, ok: false }, struct { name: string, d: &SveDesc, word: uint32, esize: int64, gpr_width: int64, want: Reg, ok: boolean } { name: "P16", d: d(RF_P, 0, 5), word: 16, esize: 0, gpr_width: 0, want: 0, ok: false }, struct { name: string, d: &SveDesc, word: uint32, esize: int64, gpr_width: int64, want: Reg, ok: boolean } { name: "PN16", d: d(RF_PN, 0, 5), word: 16, esize: 0, gpr_width: 0, want: 0, ok: false }, struct { name: string, d: &SveDesc, word: uint32, esize: int64, gpr_width: int64, want: Reg, ok: boolean } { name: "V32", d: d(RF_V, 0, 6), word: 32, esize: 8, gpr_width: 0, want: 0, ok: false }, struct { name: string, d: &SveDesc, word: uint32, esize: int64, gpr_width: int64, want: Reg, ok: boolean } { name: "R32 32", d: d(RF_R32, 0, 6), word: 32, esize: 0, gpr_width: 0, want: 0, ok: false }, struct { name: string, d: &SveDesc, word: uint32, esize: int64, gpr_width: int64, want: Reg, ok: boolean } { name: "R64 32", d: d(RF_R64, 0, 6), word: 32, esize: 0, gpr_width: 0, want: 0, ok: false }, struct { name: string, d: &SveDesc, word: uint32, esize: int64, gpr_width: int64, want: Reg, ok: boolean } { name: "automatic width 32", d: d(RF_RAUTO, 0, 6), word: 32, esize: 64, gpr_width: 0, want: 0, ok: false } } {
        let (got, ok) = tt.d.reg(tt.word, tt.esize, tt.gpr_width)
        if (got != tt.want) or (ok != tt.ok) {
            t.errorf("%s: reg = %v, %v, want %v, %v", tt.name, got, ok, tt.want, tt.ok)
        }
    }
}

// A descriptor whose role the runtime does not know must make the operand
// fail, not resolve to whatever the other descriptors give.
export function test_sve_resolve_unknown_role(t: &testing::T) {
    use_sve_tables(t, SveTables { descs: ([SveDesc]) { SveDesc { role: ROLE_REG, fields: ([SveField]) { SveField { lo: 0, width: 5 } }, regfile: RF_Z, fixed: -1 }, SveDesc { role: ROLE_SKIP, fixed: -1 }, SveDesc { role: (200 as Role), fixed: -1 } } })
    {
        let (_, ok) = sve_resolve(&SveArg { descs: ([uint16]) { 0 } }, 3, 0, 0)
        if not ok {
            t.fatal("a register descriptor alone does not resolve")
        }
    }
    for di in ([uint16]) { 1, 2 } {
        {
            let (p, ok_1) = sve_resolve(&SveArg { descs: ([uint16]) { 0, di } }, 3, 0, 0)
            if ok_1 {
                t.errorf("a descriptor of role %d resolved: %+v", sve_descs[di].role, p)
            }
        }
    }
}

// A descriptor that cannot read its part of the word fails the whole operand:
// the next check does not have to notice that something is missing.
export function test_sve_resolve_declines(t: &testing::T) {
    use_sve_tables(t, SveTables { syms: ([string]) { "B", "foo", "LSL", "#1" }, descs: ([SveDesc]) { SveDesc { role: ROLE_REG, fields: ([SveField]) { SveField { lo: 0, width: 6 } }, regfile: RF_Z, fixed: -1 }, SveDesc { role: ROLE_ARNG, fields: ([SveField]) { SveField { lo: 22, width: 2 } }, fixed: -1, table: ([SveRow]) { SveRow { mask: 0x3, value: 0x0, sym: 0 } } }, SveDesc { role: ROLE_ARNG, fixed: 1 }, SveDesc { role: ROLE_QUAL, fields: ([SveField]) { SveField { lo: 22, width: 2 } }, fixed: -1, table: ([SveRow]) { SveRow { mask: 0x3, value: 0x0, sym: 0 } } }, SveDesc { role: ROLE_QUAL, fixed: 1 }, SveDesc { role: ROLE_MOD, fields: ([SveField]) { SveField { lo: 22, width: 2 } }, fixed: -1, table: ([SveRow]) { SveRow { mask: 0x3, value: 0x0, sym: 2 } } }, SveDesc { role: ROLE_MOD, fixed: 1 }, SveDesc { role: ROLE_AMOUNT, fields: ([SveField]) { SveField { lo: 22, width: 2 } }, fixed: -1, table: ([SveRow]) { SveRow { mask: 0x3, value: 0x0, sym: 3 } } }, SveDesc { role: ROLE_AMOUNT, fixed: 1 }, SveDesc { role: ROLE_VL, fields: ([SveField]) { SveField { lo: 22, width: 2 } }, fixed: -1, table: ([SveRow]) { SveRow { mask: 0x3, value: 0x0, sym: 3 } } }, SveDesc { role: ROLE_IMM, fields: ([SveField]) { SveField { lo: 22, width: 2 } }, fixed: -1, table: ([SveRow]) { SveRow { mask: 0x3, value: 0x0, sym: 3 } } }, SveDesc { role: ROLE_IMM, fields: ([SveField]) { SveField { lo: 0, width: 3 } }, has_range: true, min: 0, max: 3, fixed: -1 }, SveDesc { role: ROLE_IMM, fields: ([SveField]) { SveField { lo: 0, width: 13 } }, bitmask: true, fixed: -1 }, SveDesc { role: ROLE_IMM, fields: ([SveField]) { SveField { lo: 0, width: 7 } }, tsz: TSZ_SHIFT_R, fixed: -1 }, SveDesc { role: ROLE_INDEX, fields: ([SveField]) { SveField { lo: 0, width: 3 } }, has_range: true, min: 0, max: 3, fixed: -1 } } })
    for tt in ([struct { name: string, desc: uint16, word: uint32, ok: boolean }]) { struct { name: string, desc: uint16, word: uint32, ok: boolean } { name: "register in range", desc: 0, word: 31, ok: true }, struct { name: string, desc: uint16, word: uint32, ok: boolean } { name: "register out of range", desc: 0, word: 32, ok: false }, struct { name: string, desc: uint16, word: uint32, ok: boolean } { name: "arrangement row", desc: 1, word: 0, ok: true }, struct { name: string, desc: uint16, word: uint32, ok: boolean } { name: "arrangement without a row", desc: 1, word: 1 << 22, ok: false }, struct { name: string, desc: uint16, word: uint32, ok: boolean } { name: "arrangement that is not one", desc: 2, word: 0, ok: false }, struct { name: string, desc: uint16, word: uint32, ok: boolean } { name: "qualifier row", desc: 3, word: 0, ok: true }, struct { name: string, desc: uint16, word: uint32, ok: boolean } { name: "qualifier without a row", desc: 3, word: 1 << 22, ok: false }, struct { name: string, desc: uint16, word: uint32, ok: boolean } { name: "qualifier that is not one", desc: 4, word: 0, ok: false }, struct { name: string, desc: uint16, word: uint32, ok: boolean } { name: "modifier row", desc: 5, word: 0, ok: true }, struct { name: string, desc: uint16, word: uint32, ok: boolean } { name: "modifier without a row", desc: 5, word: 1 << 22, ok: false }, struct { name: string, desc: uint16, word: uint32, ok: boolean } { name: "modifier that is not one", desc: 6, word: 0, ok: false }, struct { name: string, desc: uint16, word: uint32, ok: boolean } { name: "amount row", desc: 7, word: 0, ok: true }, struct { name: string, desc: uint16, word: uint32, ok: boolean } { name: "amount without a row", desc: 7, word: 1 << 22, ok: false }, struct { name: string, desc: uint16, word: uint32, ok: boolean } { name: "amount that is not a number", desc: 8, word: 0, ok: false }, struct { name: string, desc: uint16, word: uint32, ok: boolean } { name: "vector length row", desc: 9, word: 0, ok: true }, struct { name: string, desc: uint16, word: uint32, ok: boolean } { name: "vector length without a row", desc: 9, word: 1 << 22, ok: false }, struct { name: string, desc: uint16, word: uint32, ok: boolean } { name: "immediate row", desc: 10, word: 0, ok: true }, struct { name: string, desc: uint16, word: uint32, ok: boolean } { name: "immediate without a row", desc: 10, word: 1 << 22, ok: false }, struct { name: string, desc: uint16, word: uint32, ok: boolean } { name: "immediate in range", desc: 11, word: 3, ok: true }, struct { name: string, desc: uint16, word: uint32, ok: boolean } { name: "immediate out of range", desc: 11, word: 4, ok: false }, struct { name: string, desc: uint16, word: uint32, ok: boolean } { name: "logical immediate", desc: 12, word: 0x3c, ok: true }, struct { name: string, desc: uint16, word: uint32, ok: boolean } { name: "reserved logical immediate", desc: 12, word: 0x1fff, ok: false }, struct { name: string, desc: uint16, word: uint32, ok: boolean } { name: "shift with no element size", desc: 13, word: 0, ok: false }, struct { name: string, desc: uint16, word: uint32, ok: boolean } { name: "index in range", desc: 14, word: 3, ok: true }, struct { name: string, desc: uint16, word: uint32, ok: boolean } { name: "index out of range", desc: 14, word: 4, ok: false } } {
        let (_, ok) = sve_resolve(&SveArg { descs: ([uint16]) { tt.desc } }, tt.word, 8, 0)
        if ok != tt.ok {
            t.errorf("%s: sveResolve ok = %v, want %v", tt.name, ok, tt.ok)
        }
    }
}

// Each kind of operand needs certain parts of its descriptors. An operand that
// lacks one declines; the same kind with all of them builds.
export function test_sve_build_declines(t: &testing::T) {
    use_sve_tables(t, SveTables { syms: ([string]) { "B" }, descs: ([SveDesc]) { SveDesc { role: ROLE_REG, fields: ([SveField]) { SveField { lo: 0, width: 5 } }, regfile: RF_Z, fixed: -1 }, SveDesc { role: ROLE_REG, fields: ([SveField]) { SveField { lo: 5, width: 5 } }, regfile: RF_Z, fixed: -1 }, SveDesc { role: ROLE_ARNG, fixed: 0 }, SveDesc { role: ROLE_QUAL, fixed: 0 }, SveDesc { role: ROLE_IMM, fields: ([SveField]) { SveField { lo: 10, width: 3 } }, fixed: -1 }, SveDesc { role: ROLE_REG, fields: ([SveField]) { SveField { lo: 16, width: 5 } }, regfile: RF_R64, fixed: -1 }, SveDesc { role: ROLE_REG, fields: ([SveField]) { SveField { lo: 0, width: 4 } }, regfile: RF_P, fixed: -1 }, SveDesc { role: ROLE_REG, fields: ([SveField]) { SveField { lo: 0, width: 5 } }, regfile: RF_R64, fixed: -1 } } })
    for tt in ([struct { name: string, kind: Kind, descs: [uint16], ok: boolean }]) { struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "arrangement", kind: K_ARNG, descs: ([uint16]) { 0, 2 }, ok: true }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "arrangement without one", kind: K_ARNG, descs: ([uint16]) { 0 }, ok: false }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "arrangement of two registers", kind: K_ARNG, descs: ([uint16]) { 0, 1, 2 }, ok: false }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "arrangement without a register", kind: K_ARNG, descs: ([uint16]) { 2 }, ok: false }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "register", kind: K_REG, descs: ([uint16]) { 0 }, ok: true }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "register of none", kind: K_REG, descs: nil, ok: false }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "register of two", kind: K_REG, descs: ([uint16]) { 0, 1 }, ok: false }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "predicate with qualifier", kind: K_PRED_QUAL, descs: ([uint16]) { 6, 3 }, ok: true }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "predicate without qualifier", kind: K_PRED_QUAL, descs: ([uint16]) { 6 }, ok: false }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "qualifier without predicate", kind: K_PRED_QUAL, descs: ([uint16]) { 3 }, ok: false }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "predicate of two", kind: K_PRED_QUAL, descs: ([uint16]) { 6, 6, 3 }, ok: false }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "immediate", kind: K_IMM, descs: ([uint16]) { 4 }, ok: true }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "immediate of nothing", kind: K_IMM, descs: nil, ok: false }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "indexed arrangement", kind: K_ARNG_IDX, descs: ([uint16]) { 0, 2, 4 }, ok: true }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "indexed arrangement without one", kind: K_ARNG_IDX, descs: ([uint16]) { 0, 4 }, ok: false }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "indexed arrangement without an index", kind: K_ARNG_IDX, descs: ([uint16]) { 0, 2 }, ok: false }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "indexed arrangement of two registers", kind: K_ARNG_IDX, descs: ([uint16]) { 0, 1, 2, 4 }, ok: false }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "indexed register", kind: K_REG_IDX, descs: ([uint16]) { 0, 4 }, ok: true }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "indexed register without an index", kind: K_REG_IDX, descs: ([uint16]) { 0 }, ok: false }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "indexed register of two", kind: K_REG_IDX, descs: ([uint16]) { 0, 1, 4 }, ok: false }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "indexed register without a register", kind: K_REG_IDX, descs: ([uint16]) { 4 }, ok: false }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "list", kind: K_LIST, descs: ([uint16]) { 0, 1, 2 }, ok: true }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "list without an arrangement", kind: K_LIST, descs: ([uint16]) { 0, 1 }, ok: false }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "list without registers", kind: K_LIST, descs: ([uint16]) { 2 }, ok: false }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "special with a value", kind: K_SPECIAL, descs: ([uint16]) { 4 }, ok: true }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "special with nothing", kind: K_SPECIAL, descs: nil, ok: false }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "memory offset", kind: K_MEM_OFF, descs: ([uint16]) { 5, 4 }, ok: true }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "memory offset without a base", kind: K_MEM_OFF, descs: ([uint16]) { 4 }, ok: false }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "memory offset of two registers", kind: K_MEM_OFF, descs: ([uint16]) { 5, 7, 4 }, ok: false }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "scaled memory offset", kind: K_MEM_MUL_VL, descs: ([uint16]) { 5, 4 }, ok: true }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "scaled memory offset without a base", kind: K_MEM_MUL_VL, descs: ([uint16]) { 4 }, ok: false }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "scaled memory offset of two registers", kind: K_MEM_MUL_VL, descs: ([uint16]) { 5, 7 }, ok: false }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "vector base", kind: K_MEM_VEC_BASE, descs: ([uint16]) { 0, 2, 4 }, ok: true }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "vector base without an arrangement", kind: K_MEM_VEC_BASE, descs: ([uint16]) { 0, 4 }, ok: false }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "vector base of two registers", kind: K_MEM_VEC_BASE, descs: ([uint16]) { 0, 1, 2 }, ok: false }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "extended memory", kind: K_MEM_EXT, descs: ([uint16]) { 5, 7 }, ok: true }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "extended memory with one register", kind: K_MEM_EXT, descs: ([uint16]) { 5 }, ok: false }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "extended memory with three", kind: K_MEM_EXT, descs: ([uint16]) { 5, 7, 0 }, ok: false }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "vector index", kind: K_MEM_VEC_INDEX, descs: ([uint16]) { 5, 0 }, ok: true }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "vector index with one register", kind: K_MEM_VEC_INDEX, descs: ([uint16]) { 5 }, ok: false }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "vector index with three", kind: K_MEM_VEC_INDEX, descs: ([uint16]) { 5, 7, 0 }, ok: false }, struct { name: string, kind: Kind, descs: [uint16], ok: boolean } { name: "unknown kind", kind: (200 as Kind), descs: ([uint16]) { 0 }, ok: false } } {
        {
            let (got, ok) = sve_build(&SveArg { kind: tt.kind, descs: tt.descs }, 0, 0, 0)
            if ok != tt.ok {
                t.errorf("%s: sveBuild = %v, %v, want ok = %v", tt.name, got, ok, tt.ok)
            }
        }
    }
}

// asVector and goReg fold the whole B0..Q31 range, including both ends.
export function test_sve_scalar_file_names(t: &testing::T) {
    for tt in ([struct { r: Reg, vec: Reg, go_nm: string }]) { struct { r: Reg, vec: Reg, go_nm: string } { r: B0, vec: V0, go_nm: "V0" }, struct { r: Reg, vec: Reg, go_nm: string } { r: H5, vec: V5, go_nm: "V5" }, struct { r: Reg, vec: Reg, go_nm: string } { r: S9, vec: V9, go_nm: "V9" }, struct { r: Reg, vec: Reg, go_nm: string } { r: D17, vec: V17, go_nm: "V17" }, struct { r: Reg, vec: Reg, go_nm: string } { r: Q31, vec: V31, go_nm: "V31" }, struct { r: Reg, vec: Reg, go_nm: string } { r: Z31, vec: Z31, go_nm: "Z31" }, struct { r: Reg, vec: Reg, go_nm: string } { r: P15, vec: P15, go_nm: "P15" } } {
        {
            let got = as_vector(tt.r)
            if got != tt.vec {
                t.errorf("asVector(%v) = %v, want %v", tt.r, got, tt.vec)
            }
        }
        {
            let got_1 = go_reg(tt.r)
            if got_1 != tt.go_nm {
                t.errorf("goReg(%v) = %q, want %q", tt.r, got_1, tt.go_nm)
            }
        }
    }
}

export function test_sve_symbol(t: &testing::T) {
    use_sve_tables(t, SveTables { syms: ([string]) { "B", "H", "S", "D" } })
    let pinned = &SveDesc { fixed: 2 }
    {
        let (s, ok) = pinned.symbol(0xffffffff)
        if (s != "S") or not ok {
            t.errorf("pinned symbol = %q, %v, want S", s, ok)
        }
    }
    let tab = &SveDesc { fields: ([SveField]) { SveField { lo: 4, width: 2 } }, fixed: -1, table: ([SveRow]) { SveRow { mask: 0x3, value: 0x0, sym: 0 }, SveRow { mask: 0x2, value: 0x2, sym: 3 } } }
    for tt in ([struct { field: uint32, want: string, ok: boolean }]) { struct { field: uint32, want: string, ok: boolean } { field: 0, want: "B", ok: true }, struct { field: uint32, want: string, ok: boolean } { field: 1, want: "", ok: false }, struct { field: uint32, want: string, ok: boolean } { field: 2, want: "D", ok: true }, struct { field: uint32, want: string, ok: boolean } { field: 3, want: "D", ok: true } } {
        {
            let (s_1, ok_1) = tab.symbol(tt.field << 4)
            if (s_1 != tt.want) or (ok_1 != tt.ok) {
                t.errorf("symbol(%d) = %q, %v, want %q, %v", tt.field, s_1, ok_1, tt.want, tt.ok)
            }
        }
    }
}

export function test_sve_go_arrangement(t: &testing::T) {
    for tt in ([struct { a: Arrangement, want: string }]) { struct { a: Arrangement, want: string } { a: ARRANGEMENT_B, want: ".B" }, struct { a: Arrangement, want: string } { a: ARRANGEMENT_Q, want: ".Q" }, struct { a: Arrangement, want: string } { a: ARRANGEMENT_M, want: ".M" }, struct { a: Arrangement, want: string } { a: ARRANGEMENT_Z, want: ".Z" }, struct { a: Arrangement, want: string } { a: ARRANGEMENT8_B, want: ".B8" }, struct { a: Arrangement, want: string } { a: ARRANGEMENT16_B, want: ".B16" }, struct { a: Arrangement, want: string } { a: ARRANGEMENT4_H, want: ".H4" }, struct { a: Arrangement, want: string } { a: ARRANGEMENT2_D, want: ".D2" }, struct { a: Arrangement, want: string } { a: ARRANGEMENT1_Q, want: ".Q1" }, struct { a: Arrangement, want: string } { a: 0, want: "" } } {
        {
            let got = go_arrangement(tt.a)
            if got != tt.want {
                t.errorf("goArrangement(%v) = %q, want %q", tt.a, got, tt.want)
            }
        }
    }
}

export function test_svefp_imm(t: &testing::T) {
    for tt in ([struct { in: string, want: string }]) { struct { in: string, want: string } { in: "0.0", want: "$(0.0)" }, struct { in: string, want: string } { in: "0.5", want: "$(0.5)" }, struct { in: string, want: string } { in: "1.0", want: "$(1.0)" }, struct { in: string, want: string } { in: "2.0", want: "$(2.0)" } } {
        let (arg, ok) = sve_fp_imm(tt.in)
        if not ok {
            t.errorf("sveFPImm(%q) failed", tt.in)
            continue
        }
        {
            let got = sve_go_arg(arg)
            if got != tt.want {
                t.errorf("sveFPImm(%q) in Go syntax = %q, want %q", tt.in, got, tt.want)
            }
        }
    }
    {
        let (_, ok_1) = sve_fp_imm("3.0")
        if ok_1 {
            t.errorf("sveFPImm(3.0) succeeded")
        }
    }
}

export function test_sve_symbol_spellings(t: &testing::T) {
    for tt in ([struct { s: string, want: Arrangement }]) { struct { s: string, want: Arrangement } { s: "B", want: ARRANGEMENT_B }, struct { s: string, want: Arrangement } { s: "H", want: ARRANGEMENT_H }, struct { s: string, want: Arrangement } { s: "S", want: ARRANGEMENT_S }, struct { s: string, want: Arrangement } { s: "D", want: ARRANGEMENT_D }, struct { s: string, want: Arrangement } { s: "Q", want: ARRANGEMENT_Q }, struct { s: string, want: Arrangement } { s: "M", want: ARRANGEMENT_M }, struct { s: string, want: Arrangement } { s: "Z", want: ARRANGEMENT_Z }, struct { s: string, want: Arrangement } { s: "16B", want: ARRANGEMENT16_B }, struct { s: string, want: Arrangement } { s: "8H", want: ARRANGEMENT8_H }, struct { s: string, want: Arrangement } { s: "4S", want: ARRANGEMENT4_S }, struct { s: string, want: Arrangement } { s: "2D", want: ARRANGEMENT2_D } } {
        {
            let (got, ok) = sve_arrangement(tt.s)
            if not ok or (got != tt.want) {
                t.errorf("sveArrangement(%q) = %v, %v, want %v", tt.s, got, ok, tt.want)
            }
        }
    }
    {
        let (_, ok_1) = sve_arrangement("8B")
        if ok_1 {
            t.errorf("sveArrangement(8B) succeeded")
        }
    }
    for tt_1 in ([struct { s: string, want: ExtShift }]) { struct { s: string, want: ExtShift } { s: "LSL", want: LSL_1 }, struct { s: string, want: ExtShift } { s: "UXTW", want: UXTW }, struct { s: string, want: ExtShift } { s: "SXTW", want: SXTW_1 }, struct { s: string, want: ExtShift } { s: "[absent]", want: 0 } } {
        {
            let (got_1, ok_2) = sve_ext_shift(tt_1.s)
            if not ok_2 or (got_1 != tt_1.want) {
                t.errorf("sveExtShift(%q) = %v, %v, want %v", tt_1.s, got_1, ok_2, tt_1.want)
            }
        }
    }
    {
        let (_, ok_3) = sve_ext_shift("SXTX")
        if ok_3 {
            t.errorf("sveExtShift(SXTX) succeeded")
        }
    }
    for tt_2 in ([struct { s: string, want: int64 }]) { struct { s: string, want: int64 } { s: "B", want: 8 }, struct { s: string, want: int64 } { s: "16B", want: 8 }, struct { s: string, want: int64 } { s: "H", want: 16 }, struct { s: string, want: int64 } { s: "4H", want: 16 }, struct { s: string, want: int64 } { s: "S", want: 32 }, struct { s: string, want: int64 } { s: "D", want: 64 }, struct { s: string, want: int64 } { s: "1D", want: 64 }, struct { s: string, want: int64 } { s: "Q", want: 128 }, struct { s: string, want: int64 } { s: "M", want: 0 }, struct { s: string, want: int64 } { s: "", want: 0 } } {
        {
            let got_2 = arng_e_size(tt_2.s)
            if got_2 != tt_2.want {
                t.errorf("arngESize(%q) = %d, want %d", tt_2.s, got_2, tt_2.want)
            }
        }
    }
}

// TestSVEGate checks the generated gate against the forms it gates. For every
// value of bits 31:25 the bit is set exactly when some form can match it, so the
// gate removes work and never a decoding.
export function test_sve_gate(t: &testing::T) {
    if sve_forms.length() < 1000 {
        t.skip("generated SVE tables are not installed")
    }
    let (lo, hi) = sve_gate_of(sve_forms)
    if (lo != sve_gate_lo) or (hi != sve_gate_hi) {
        t.errorf("gate = %#016x %#016x, want %#016x %#016x from the forms", sve_gate_lo, sve_gate_hi, lo, hi)
    }
}

// TestSVEGateKeepsEveryDecoding compares sveDecode, which has the gate, with
// sveScan, which does not, on the words that matter: the pinned and edge-case
// words, two words for each value of bits 31:25 (every other bit set, and
// clear), and 300,000 random words.
export function test_sve_gate_keeps_every_decoding(t: &testing::T) {
    if sve_forms.length() < 1000 {
        t.skip("generated SVE tables are not installed")
    }
    let mutable words: [uint32] = nil
    for c in load_sve_cases(t, "plan9") {
        words = words.appending(binary::little_endian.uint32(c.enc))
    }
    let known = words.length()
    {
        let mutable v = (0 as uint32)
        while v < 128 {
            words = words.appending_all([v << 25, (v << 25) | 0x1ffffff])
            v += 1
        }
    }
    let r = rand::new(rand::new_source(98))
    {
        let mutable i = 0
        while i < 300000 {
            words = words.appending(r.uint32())
            i += 1
        }
    }
    let mutable decoded: integer = 0
    for w in words {
        let (got, ok) = sve_decode(w)
        let (want, want_ok) = sve_scan(w)
        if (ok != want_ok) or (ok and (got.string() != want.string())) {
            t.fatalf("%#08x: gated %v, %v; ungated %v, %v", w, got, ok, want, want_ok)
        }
        if ok {
            decoded += 1
        }
    }
    if decoded < known {
        t.errorf("only %d of %d words decode; the pinned and edge-case words alone are %d", decoded, words.length(), known)
    }
}

// sveOrderClash returns a pair of forms, i before j, that both match some word
// although i is not more specific than j: its mask has no more bits set.
function sve_order_clash(forms: [SveForm]) -> (integer, integer, boolean) {
    for i_1 in 0..<forms.length() {
        {
            let mutable j_1 = i_1 + 1
            while j_1 < forms.length() {
                let (fi, fj) = (&forms[i_1], &forms[j_1])
                if (((fi.value ^ fj.value) & fi.mask & fj.mask) == 0) and (bits::ones_count32(fi.mask) <= bits::ones_count32(fj.mask)) {
                    return (i_1, j_1, true)
                }
                j_1 += 1
            }
        }
    }
    return (0, 0, false)
}

// TestSVEFormOrder checks that sveScan tries the more specific of any two forms
// that match the same word first. The generator sorts the forms by the number of
// mask bits and leaves a tie in the order of the XML, so two such forms with as
// many bits would decode by an accident of that order.
export function test_sve_form_order(t: &testing::T) {
    if sve_forms.length() < 1000 {
        t.skip("generated SVE tables are not installed")
    }
    {
        let (i, j, ok) = sve_order_clash(sve_forms)
        if ok {
            let (fi, fj) = (sve_forms[i], sve_forms[j])
            t.errorf("forms %d (%s, %#08x/%#08x) and %d (%s, %#08x/%#08x) match a common word, and the first is not more specific", i, sve_op_arm[fi.op], fi.value, fi.mask, j, sve_op_arm[fj.op], fj.value, fj.mask)
        }
    }
    for (k, tc) in ([struct { forms: [SveForm], clash: boolean }]) { struct { forms: [SveForm], clash: boolean } { forms: ([SveForm]) { SveForm { mask: 0xffff0000, value: 0x05200000 }, SveForm { mask: 0xff00ff00, value: 0x05000000 } }, clash: true }, struct { forms: [SveForm], clash: boolean } { forms: ([SveForm]) { SveForm { mask: 0xff000000, value: 0x05000000 }, SveForm { mask: 0xffff0000, value: 0x05200000 } }, clash: true }, struct { forms: [SveForm], clash: boolean } { forms: ([SveForm]) { SveForm { mask: 0xffff0000, value: 0x05200000 }, SveForm { mask: 0xffff0000, value: 0x05210000 } }, clash: false }, struct { forms: [SveForm], clash: boolean } { forms: ([SveForm]) { SveForm { mask: 0xffff0000, value: 0x05200000 }, SveForm { mask: 0xff000000, value: 0x05000000 } }, clash: false } } {
        {
            let (_, _, got) = sve_order_clash(tc.forms)
            if got != tc.clash {
                t.errorf("case %d: sveOrderClash found a clash = %v, want %v", k, got, tc.clash)
            }
        }
    }
}
