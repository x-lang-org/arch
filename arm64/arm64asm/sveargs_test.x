// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module arm64asm

import testing

export function test_sve_register_files(t: &testing::T) {
    if Z0 != (V31 + 1) {
        t.errorf("Z0 = %d, want %d", Z0, V31 + 1)
    }
    if (P0 != (Z31 + 1)) or (PN0 != (P15 + 1)) {
        t.errorf("register files are not contiguous: Z31=%d P0=%d P15=%d PN0=%d", Z31, P0, P15, PN0)
    }
    for tt in ([struct { r: Reg, want: string }]) { struct { r: Reg, want: string } { r: Z0, want: "Z0" }, struct { r: Reg, want: string } { r: Z31, want: "Z31" }, struct { r: Reg, want: string } { r: P0, want: "P0" }, struct { r: Reg, want: string } { r: P15, want: "P15" }, struct { r: Reg, want: string } { r: PN0, want: "PN0" }, struct { r: Reg, want: string } { r: PN15, want: "PN15" }, struct { r: Reg, want: string } { r: V0, want: "V0" }, struct { r: Reg, want: string } { r: V31, want: "V31" }, struct { r: Reg, want: string } { r: X30, want: "X30" }, struct { r: Reg, want: string } { r: XZR, want: "XZR" }, struct { r: Reg, want: string } { r: WZR, want: "WZR" }, struct { r: Reg, want: string } { r: Q31, want: "Q31" }, struct { r: Reg, want: string } { r: PN15 + 1, want: "Reg(320)" } } {
        {
            let got = tt.r.string()
            if got != tt.want {
                t.errorf("Reg(%d).String() = %q, want %q", (tt.r as integer), got, tt.want)
            }
        }
    }
    {
        let mutable r = Z0
        while r <= PN15 {
            let (base, size) = (file_base(r), file_size(r))
            if (r < base) or (r >= (base + (size as Reg))) {
                t.errorf("%v is outside its own file [%v, +%d)", r, base, size)
            }
            r += 1
        }
    }
    for r_1 in ([Reg]) { W0, X0, XZR, B0, Q31, V0, V31 } {
        if (file_base(r_1) != V0) or (file_size(r_1) != 32) {
            t.errorf("%v: fileBase = %v, fileSize = %d, want V0, 32", r_1, file_base(r_1), file_size(r_1))
        }
    }
}

export function test_sve_arrangements(t: &testing::T) {
    for tt in ([struct { a: Arrangement, want: string }]) { struct { a: Arrangement, want: string } { a: ARRANGEMENT_M, want: "/M" }, struct { a: Arrangement, want: string } { a: ARRANGEMENT_Z, want: "/Z" }, struct { a: Arrangement, want: string } { a: ARRANGEMENT_Q, want: ".Q" }, struct { a: Arrangement, want: string } { a: ARRANGEMENT_B, want: ".B" }, struct { a: Arrangement, want: string } { a: ARRANGEMENT16_B, want: ".16B" }, struct { a: Arrangement, want: string } { a: ARRANGEMENT1_Q, want: ".1Q" }, struct { a: Arrangement, want: string } { a: ARRANGEMENT2_D, want: ".2D" }, struct { a: Arrangement, want: string } { a: 0, want: "" } } {
        {
            let got = tt.a.string()
            if got != tt.want {
                t.errorf("Arrangement(%d).String() = %q, want %q", tt.a, got, tt.want)
            }
        }
    }
    if (RegisterWithArrangement { r: P4, a: ARRANGEMENT_M }).string() != "P4/M" {
        t.errorf("predicate with merging qualifier = %q", RegisterWithArrangement { r: P4, a: ARRANGEMENT_M })
    }
}

export function test_sve_list_spelling(t: &testing::T) {
    const RNG = SVE_RANGE_BIT
    for tt in ([struct { arg: Arg, want: string }]) { struct { arg: Arg, want: string } { arg: RegisterWithArrangement { r: Z3, a: ARRANGEMENT_S }, want: "Z3.S" }, struct { arg: Arg, want: string } { arg: RegisterWithArrangement { r: P7 }, want: "P7" }, struct { arg: Arg, want: string } { arg: RegisterWithArrangement { r: PN8 }, want: "PN8" }, struct { arg: Arg, want: string } { arg: RegisterWithArrangement { r: Z0, a: ARRANGEMENT_B, cnt: 1 }, want: "{ Z0.B }" }, struct { arg: Arg, want: string } { arg: RegisterWithArrangement { r: Z13, a: ARRANGEMENT_S, cnt: 2 }, want: "{ Z13.S, Z14.S }" }, struct { arg: Arg, want: string } { arg: RegisterWithArrangement { r: Z4, a: ARRANGEMENT_D, cnt: 3 }, want: "{ Z4.D - Z6.D }" }, struct { arg: Arg, want: string } { arg: RegisterWithArrangement { r: Z28, a: ARRANGEMENT_H, cnt: 4 }, want: "{ Z28.H - Z31.H }" }, struct { arg: Arg, want: string } { arg: RegisterWithArrangement { r: Z30, a: ARRANGEMENT_B, cnt: 4 }, want: "{ Z30.B, Z31.B, Z0.B, Z1.B }" }, struct { arg: Arg, want: string } { arg: RegisterWithArrangement { r: Z31, a: ARRANGEMENT_B, cnt: 2 }, want: "{ Z31.B, Z0.B }" }, struct { arg: Arg, want: string } { arg: RegisterWithArrangement { r: P14, cnt: 4 }, want: "{ P14, P15, P0, P1 }" }, struct { arg: Arg, want: string } { arg: RegisterWithArrangement { r: PN12, cnt: 4 }, want: "{ PN12 - PN15 }" }, struct { arg: Arg, want: string } { arg: RegisterWithArrangement { r: P15, cnt: 2 }, want: "{ P15, P0 }" }, struct { arg: Arg, want: string } { arg: RegisterWithArrangement { r: PN15, cnt: 2 }, want: "{ PN15, PN0 }" }, struct { arg: Arg, want: string } { arg: RegisterWithArrangement { r: Z22, a: ARRANGEMENT_B, cnt: 2 | RNG }, want: "{ Z22.B, Z23.B }" }, struct { arg: Arg, want: string } { arg: RegisterWithArrangement { r: Z4, a: ARRANGEMENT_D, cnt: 3 | RNG }, want: "{ Z4.D - Z6.D }" }, struct { arg: Arg, want: string } { arg: RegisterWithArrangement { r: Z0, a: ARRANGEMENT_S, cnt: RNG }, want: "Z0.S" }, struct { arg: Arg, want: string } { arg: RegisterWithArrangementAndIndex { r: Z5, a: ARRANGEMENT_S, index: 3 }, want: "Z5.S[3]" }, struct { arg: Arg, want: string } { arg: RegisterWithArrangementAndIndex { r: Z5, a: ARRANGEMENT_Q, index: 1, cnt: 2 }, want: "{ Z5.Q, Z6.Q }[1]" }, struct { arg: Arg, want: string } { arg: RegisterWithArrangementAndIndex { r: Z5, a: ARRANGEMENT_D, index: 1, cnt: 4 | RNG }, want: "{ Z5.D - Z8.D }[1]" } } {
        {
            let got = tt.arg.string()
            if got != tt.want {
                t.errorf("%#v = %q, want %q", tt.arg, got, tt.want)
            }
        }
    }
}

// TestNEONListSpellingUnchanged pins the NEON spellings that share code with
// the SVE list printer.
export function test_neon_list_spelling_unchanged(t: &testing::T) {
    for tt in ([struct { arg: Arg, want: string }]) { struct { arg: Arg, want: string } { arg: RegisterWithArrangement { r: V5, a: ARRANGEMENT4_S, cnt: 0 }, want: "V5.4S" }, struct { arg: Arg, want: string } { arg: RegisterWithArrangement { r: V5, a: ARRANGEMENT8_B, cnt: 1 }, want: "{V5.8B}" }, struct { arg: Arg, want: string } { arg: RegisterWithArrangement { r: V5, a: ARRANGEMENT8_B, cnt: 2 }, want: "{V5.8B, V6.8B}" }, struct { arg: Arg, want: string } { arg: RegisterWithArrangement { r: V5, a: ARRANGEMENT16_B, cnt: 3 }, want: "{V5.16B-V7.16B}" }, struct { arg: Arg, want: string } { arg: RegisterWithArrangement { r: V30, a: ARRANGEMENT16_B, cnt: 4 }, want: "{V30.16B, V31.16B, V0.16B, V1.16B}" }, struct { arg: Arg, want: string } { arg: RegisterWithArrangementAndIndex { r: V2, a: ARRANGEMENT_B, index: 7, cnt: 0 }, want: "V2.B[7]" }, struct { arg: Arg, want: string } { arg: RegisterWithArrangementAndIndex { r: V2, a: ARRANGEMENT_B, index: 7, cnt: 1 }, want: "{V2.B}[7]" }, struct { arg: Arg, want: string } { arg: RegisterWithArrangementAndIndex { r: V2, a: ARRANGEMENT_D, index: 1, cnt: 2 }, want: "{V2.D, V3.D}[1]" } } {
        {
            let got = tt.arg.string()
            if got != tt.want {
                t.errorf("%#v = %q, want %q", tt.arg, got, tt.want)
            }
        }
    }
}

export function test_sve_args(t: &testing::T) {
    for tt in ([struct { arg: Arg, want: string }]) { struct { arg: Arg, want: string } { arg: (0 as ImmSigned), want: "#0" }, struct { arg: Arg, want: string } { arg: ((-2) as ImmSigned), want: "#-2" }, struct { arg: Arg, want: string } { arg: ((-1 << 63) as ImmSigned), want: "#-9223372036854775808" }, struct { arg: Arg, want: string } { arg: (31 as ImmSigned), want: "#31" }, struct { arg: Arg, want: string } { arg: MemScaledVL { base: (X7 as RegSP) }, want: "[X7, #0, MUL VL]" }, struct { arg: Arg, want: string } { arg: MemScaledVL { base: (X7 as RegSP), imm: -8 }, want: "[X7, #-8, MUL VL]" }, struct { arg: Arg, want: string } { arg: MemScaledVL { base: (XZR as RegSP), imm: 7 }, want: "[SP, #7, MUL VL]" }, struct { arg: Arg, want: string } { arg: MemVectorBase { base: Z3, arr: ARRANGEMENT_S }, want: "[Z3.S]" }, struct { arg: Arg, want: string } { arg: MemVectorBase { base: Z3, arr: ARRANGEMENT_D, imm: 248 }, want: "[Z3.D, #248]" }, struct { arg: Arg, want: string } { arg: MemVectorIndex { base: X1, index: Z2, idx_arr: ARRANGEMENT_S, extend: UXTW }, want: "[X1, Z2.S, UXTW]" }, struct { arg: Arg, want: string } { arg: MemVectorIndex { base: X1, index: Z2, idx_arr: ARRANGEMENT_D, extend: LSL_1, amount: 3 }, want: "[X1, Z2.D, LSL #3]" }, struct { arg: Arg, want: string } { arg: MemVectorIndex { base: X1, index: Z2, idx_arr: ARRANGEMENT_S, extend: SXTW_1, amount: 2 }, want: "[X1, Z2.S, SXTW #2]" }, struct { arg: Arg, want: string } { arg: MemVectorIndex { base: X1, index: Z2, idx_arr: ARRANGEMENT_D }, want: "[X1, Z2.D]" }, struct { arg: Arg, want: string } { arg: MemVectorIndex { base: XZR, index: Z2, idx_arr: ARRANGEMENT_D }, want: "[SP, Z2.D]" }, struct { arg: Arg, want: string } { arg: MemVectorIndex { base: Z1, base_arr: ARRANGEMENT_S, index: Z2, idx_arr: ARRANGEMENT_S, extend: LSL_1, amount: 2 }, want: "[Z1.S, Z2.S, LSL #2]" }, struct { arg: Arg, want: string } { arg: MemVectorIndex { base: Z1, base_arr: ARRANGEMENT_D, index: Z2, idx_arr: ARRANGEMENT_D, extend: SXTW_1 }, want: "[Z1.D, Z2.D, SXTW]" }, struct { arg: Arg, want: string } { arg: V_LX2, want: "vlx2" }, struct { arg: Arg, want: string } { arg: V_LX4, want: "vlx4" } } {
        {
            let got = tt.arg.string()
            if got != tt.want {
                t.errorf("%#v = %q, want %q", tt.arg, got, tt.want)
            }
        }
    }
}

// TestSVEGNUSyntax runs the new operands through GNUSyntax, which lower-cases
// what their String methods return. Two of these spellings are invisible in Go
// syntax, where register 31 is RSP and a SIMD&FP register is V5 whatever its
// arrangement.
export function test_svegnu_syntax(t: &testing::T) {
    for tt in ([struct { name: string, args: Args, want: string }]) { struct { name: string, args: Args, want: string } { name: "base is sp not xzr", args: Args { Z0, P1, MemVectorIndex { base: XZR, index: Z2, idx_arr: ARRANGEMENT_D } }, want: "add z0, p1, [sp, z2.d]" }, struct { name: string, args: Args, want: string } { name: "arranged SIMD&FP register is v5.4s", args: Args { RegisterWithArrangement { r: V5, a: ARRANGEMENT4_S, cnt: 0 }, Z1 }, want: "add v5.4s, z1" }, struct { name: string, args: Args, want: string } { name: "predicate qualifier", args: Args { Z0, RegisterWithArrangement { r: P4, a: ARRANGEMENT_M }, Z1 }, want: "add z0, p4/m, z1" }, struct { name: string, args: Args, want: string } { name: "signed immediate", args: Args { Z0, ((-16) as ImmSigned) }, want: "add z0, #-16" }, struct { name: string, args: Args, want: string } { name: "mul vl", args: Args { Z0, P1, MemScaledVL { base: (X3 as RegSP), imm: 4 } }, want: "add z0, p1, [x3, #4, mul vl]" }, struct { name: string, args: Args, want: string } { name: "vector base", args: Args { Z0, P1, MemVectorBase { base: Z3, arr: ARRANGEMENT_S, imm: 4 } }, want: "add z0, p1, [z3.s, #4]" }, struct { name: string, args: Args, want: string } { name: "list", args: Args { RegisterWithArrangement { r: Z6, a: ARRANGEMENT_H, cnt: 3 | SVE_RANGE_BIT }, V_LX4 }, want: "add { z6.h - z8.h }, vlx4" }, struct { name: string, args: Args, want: string } { name: "pn", args: Args { PN8, PN15 }, want: "add pn8, pn15" } } {
        let got = gnu_syntax(Inst { op: ADD, args: tt.args })
        if got != tt.want {
            t.errorf("%s: GNUSyntax = %q, want %q", tt.name, got, tt.want)
        }
    }
}
