// Copyright 2017 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module x86csv

import reflect
import strings
import testing

// This test makes it harder to break Reader unintentionally.
//
// Deeper testing is probably not required because 99% of the job is
// done by csv.Reader.
export function test_reader(t: &testing::T) {
    let input = "# x86.csv v0.2\n\"ADDSUBPD xmm1, xmm2/m128\",\"ADDSUBPD xmm2/m128, xmm1\",\"addsubpd xmm2/m128, xmm1\",\"66 0F D0 /r\",\"V\",\"V\",\"SSE3\",\"\",\"rw,r\",\"\",\"\"\n\"VPEXTRQ r/m64, xmm1, imm8\",\"VPEXTRQ imm8, xmm1, r/m64\",\"vpextrq imm8, xmm1, r/m64\",\"VEX.128.66.0F3A.W1 16 /r ib\",\"I\",\"V\",\"AVX\",\"\",\"w,r,r\",\"\",\"\"\n\"XOR r8, r/m8\",\"XORB r/m8, r8\",\"xorb r/m8, r8\",\"REX 32 /r\",\"N.E.\",\"V\",\"\",\"pseudo64\",\"rw,r\",\"Y\",\"8\"\n"
    let want = ([Inst]) { Inst { intel: "ADDSUBPD xmm1, xmm2/m128", go: "ADDSUBPD xmm2/m128, xmm1", gnu: "addsubpd xmm2/m128, xmm1", encoding: "66 0F D0 /r", mode32: "V", mode64: "V", cpuid: "SSE3", action: "rw,r" }, Inst { intel: "VPEXTRQ r/m64, xmm1, imm8", go: "VPEXTRQ imm8, xmm1, r/m64", gnu: "vpextrq imm8, xmm1, r/m64", encoding: "VEX.128.66.0F3A.W1 16 /r ib", mode32: "I", mode64: "V", cpuid: "AVX", action: "w,r,r" }, Inst { intel: "XOR r8, r/m8", go: "XORB r/m8, r8", gnu: "xorb r/m8, r8", encoding: "REX 32 /r", mode32: "N.E.", mode64: "V", tags: "pseudo64", action: "rw,r", multisize: "Y", data_size: "8" } }
    let r = new_reader(strings::new_reader(input))
    let (inst, mutable err) = r.read()
    if err != nil {
        t.fatalf("Read(): %v", err)
    }
    let (rest_insts, _tmp) = r.read_all()
    err = _tmp
    if err != nil {
        t.fatalf("ReadAll(): %v", err)
    }
    {
        let (remainder, mutable err_1) = r.read_all()
        if (remainder != nil) or (err_1 != nil) {
            t.errorf("ReadAll() on exhausted r failed")
        }
    }
    let have = ([&Inst]) { inst }.extend(rest_insts)
    if want.length() != have.length() {
        t.fatalf("len(have) is %d, want %d\n", have.length(), want.length())
    }
    let mutable lines = strings::split(input, "\n")
    lines = lines[1..]
    for i in 0..<want.length() {
        if want[i] != *have[i] {
            t.errorf("%s:\nhave: %v\nwant: %v", lines[i], have[i], want[i])
        }
    }
}

export function test_syntax_split(t: &testing::T) {
    let tests = ([struct { syntax: string, opcode: string, args: [string] }]) { struct { syntax: string, opcode: string, args: [string] } { syntax: "RET", opcode: "RET", args: nil }, struct { syntax: string, opcode: string, args: [string] } { syntax: "CALLW* r/m16", opcode: "CALLW*", args: ([string]) { "r/m16" } }, struct { syntax: string, opcode: string, args: [string] } { syntax: "JMP_FAR m16:16", opcode: "JMP_FAR", args: ([string]) { "m16:16" } }, struct { syntax: string, opcode: string, args: [string] } { syntax: "movl CR0-CR7, rmr32", opcode: "movl", args: ([string]) { "CR0-CR7", "rmr32" } }, struct { syntax: string, opcode: string, args: [string] } { syntax: "VFMSUBADD132PD xmm1, xmmV, xmm2/m128", opcode: "VFMSUBADD132PD", args: ([string]) { "xmm1", "xmmV", "xmm2/m128" } } }
    for tt in tests {
        let (op, args) = (inst_opcode(tt.syntax), inst_args(tt.syntax))
        if op != tt.opcode {
            t.errorf("%s: opcode mismatch (have `%s`, want `%s`)", tt.syntax, op, tt.opcode)
        }
        if not reflect::deep_equal(args, tt.args) {
            t.errorf("%s: args mismatch (have %v, want %s)", tt.syntax, args, tt.args)
        }
    }
}
