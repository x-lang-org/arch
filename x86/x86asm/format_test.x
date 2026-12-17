// Copyright 2017 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module x86asm

import encoding.hex
import fmt
import testing

function test_formatting_symname(addr: uint64) -> (string, uint64) {
    when addr is {
        0x424080 => {
            return ("runtime.printint", 0x424080)
        }
        0x4c8068 => {
            return ("main.A", 0x4c8068)
        }
    }
    return ("", 0)
}

export function test_formatting_cmov(t: &testing::T) {
    let conditions = ([struct { opcode: byte, go_ops: [string; 3], intel: string, gnu: string }]) { struct { opcode: byte, go_ops: [string; 3], intel: string, gnu: string } { opcode: 0x40, go_ops: ([string; 3]) { "CMOVWOS", "CMOVLOS", "CMOVQOS" }, intel: "cmovo", gnu: "cmovo" }, struct { opcode: byte, go_ops: [string; 3], intel: string, gnu: string } { opcode: 0x41, go_ops: ([string; 3]) { "CMOVWOC", "CMOVLOC", "CMOVQOC" }, intel: "cmovno", gnu: "cmovno" }, struct { opcode: byte, go_ops: [string; 3], intel: string, gnu: string } { opcode: 0x42, go_ops: ([string; 3]) { "CMOVWCS", "CMOVLCS", "CMOVQCS" }, intel: "cmovb", gnu: "cmovb" }, struct { opcode: byte, go_ops: [string; 3], intel: string, gnu: string } { opcode: 0x43, go_ops: ([string; 3]) { "CMOVWCC", "CMOVLCC", "CMOVQCC" }, intel: "cmovnb", gnu: "cmovae" }, struct { opcode: byte, go_ops: [string; 3], intel: string, gnu: string } { opcode: 0x44, go_ops: ([string; 3]) { "CMOVWEQ", "CMOVLEQ", "CMOVQEQ" }, intel: "cmovz", gnu: "cmove" }, struct { opcode: byte, go_ops: [string; 3], intel: string, gnu: string } { opcode: 0x45, go_ops: ([string; 3]) { "CMOVWNE", "CMOVLNE", "CMOVQNE" }, intel: "cmovnz", gnu: "cmovne" }, struct { opcode: byte, go_ops: [string; 3], intel: string, gnu: string } { opcode: 0x46, go_ops: ([string; 3]) { "CMOVWLS", "CMOVLLS", "CMOVQLS" }, intel: "cmovbe", gnu: "cmovbe" }, struct { opcode: byte, go_ops: [string; 3], intel: string, gnu: string } { opcode: 0x47, go_ops: ([string; 3]) { "CMOVWHI", "CMOVLHI", "CMOVQHI" }, intel: "cmovnbe", gnu: "cmova" }, struct { opcode: byte, go_ops: [string; 3], intel: string, gnu: string } { opcode: 0x48, go_ops: ([string; 3]) { "CMOVWMI", "CMOVLMI", "CMOVQMI" }, intel: "cmovs", gnu: "cmovs" }, struct { opcode: byte, go_ops: [string; 3], intel: string, gnu: string } { opcode: 0x49, go_ops: ([string; 3]) { "CMOVWPL", "CMOVLPL", "CMOVQPL" }, intel: "cmovns", gnu: "cmovns" }, struct { opcode: byte, go_ops: [string; 3], intel: string, gnu: string } { opcode: 0x4a, go_ops: ([string; 3]) { "CMOVWPS", "CMOVLPS", "CMOVQPS" }, intel: "cmovp", gnu: "cmovp" }, struct { opcode: byte, go_ops: [string; 3], intel: string, gnu: string } { opcode: 0x4b, go_ops: ([string; 3]) { "CMOVWPC", "CMOVLPC", "CMOVQPC" }, intel: "cmovnp", gnu: "cmovnp" }, struct { opcode: byte, go_ops: [string; 3], intel: string, gnu: string } { opcode: 0x4c, go_ops: ([string; 3]) { "CMOVWLT", "CMOVLLT", "CMOVQLT" }, intel: "cmovl", gnu: "cmovl" }, struct { opcode: byte, go_ops: [string; 3], intel: string, gnu: string } { opcode: 0x4d, go_ops: ([string; 3]) { "CMOVWGE", "CMOVLGE", "CMOVQGE" }, intel: "cmovnl", gnu: "cmovge" }, struct { opcode: byte, go_ops: [string; 3], intel: string, gnu: string } { opcode: 0x4e, go_ops: ([string; 3]) { "CMOVWLE", "CMOVLLE", "CMOVQLE" }, intel: "cmovle", gnu: "cmovle" }, struct { opcode: byte, go_ops: [string; 3], intel: string, gnu: string } { opcode: 0x4f, go_ops: ([string; 3]) { "CMOVWGT", "CMOVLGT", "CMOVQGT" }, intel: "cmovnle", gnu: "cmovg" } }
    let widths = ([struct { bits: integer, prefix: string, src: string, dst: string, memory_size: string }]) { struct { bits: integer, prefix: string, src: string, dst: string, memory_size: string } { bits: 16, prefix: "66", src: "ax", dst: "dx", memory_size: "word" }, struct { bits: integer, prefix: string, src: string, dst: string, memory_size: string } { bits: 32, prefix: "", src: "eax", dst: "edx", memory_size: "dword" }, struct { bits: integer, prefix: string, src: string, dst: string, memory_size: string } { bits: 64, prefix: "48", src: "rax", dst: "rdx", memory_size: "qword" } }
    for mode in ([integer]) { 32, 64 } {
        for (i, width) in widths {
            if (mode == 32) and (width.bits == 64) {
                continue
            }
            for condition in conditions {
                for memory in ([boolean]) { false, true } {
                    let name = fmt::sprintf("mode%d/%s/memory%t", mode, condition.go_ops[i], memory)
                    t.run(name, function(t_1: &testing::T) {
                        let mutable modrm = (0xd0 as byte)
                        let mutable go_args = " AX, DX"
                        let mutable intel_args = fmt::sprintf(" %s, %s", width.dst, width.src)
                        let mutable gnu_args = fmt::sprintf(" %%%s,%%%s", width.src, width.dst)
                        if memory {
                            modrm = 0x10
                            let mutable base = "eax"
                            if mode == 64 {
                                base = "rax"
                            }
                            go_args = " 0(AX), DX"
                            intel_args = fmt::sprintf(" %s, %s ptr [%s]", width.dst, width.memory_size, base)
                            gnu_args = fmt::sprintf(" (%%%s),%%%s", base, width.dst)
                        }
                        let (code, _) = hex::decode_string(fmt::sprintf("%s0f%02x%02x", width.prefix, condition.opcode, modrm))
                        let (inst, err) = decode(code, mode)
                        if err != nil {
                            t_1.fatalf("Decode(%x, %d): %v", code, mode, err)
                        }
                        {
                            let (got, want) = (go_syntax(inst, 0, nil), condition.go_ops[i] + go_args)
                            if got != want {
                                t_1.errorf("GoSyntax(%x): got %q, want %q", code, got, want)
                            }
                        }
                        {
                            let (got_1, want_1) = (intel_syntax(inst, 0, nil), condition.intel + intel_args)
                            if got_1 != want_1 {
                                t_1.errorf("IntelSyntax(%x): got %q, want %q", code, got_1, want_1)
                            }
                        }
                        {
                            let (got_2, want_2) = (gnu_syntax(inst, 0, nil), condition.gnu + gnu_args)
                            if got_2 != want_2 {
                                t_1.errorf("GNUSyntax(%x): got %q, want %q", code, got_2, want_2)
                            }
                        }
                    })
                }
            }
        }
    }
}

export function test_formatting(t: &testing::T) {
    let test_cases = ([struct { export pc: uint64 `json:"PC"`, bytes: string, go_syntax: string, intel_syntax: string, gnu_syntax: string }]) { struct { export pc: uint64 `json:"PC"`, bytes: string, go_syntax: string, intel_syntax: string, gnu_syntax: string } { pc: 0x4816b2, bytes: "0f8677010000", go_syntax: "JBE 0x48182f", intel_syntax: "jbe 0x48182f", gnu_syntax: "jbe 0x48182f" }, struct { export pc: uint64 `json:"PC"`, bytes: string, go_syntax: string, intel_syntax: string, gnu_syntax: string } { pc: 0x45065b, bytes: "488b442408", go_syntax: "MOVQ 0x8(SP), AX", intel_syntax: "mov rax, qword ptr [rsp+0x8]", gnu_syntax: "mov 0x8(%rsp),%rax" }, struct { export pc: uint64 `json:"PC"`, bytes: string, go_syntax: string, intel_syntax: string, gnu_syntax: string } { pc: 0x450678, bytes: "488b05e9790700", go_syntax: "MOVQ main.A(SB), AX", intel_syntax: "mov rax, qword ptr [main.A]", gnu_syntax: "mov main.A,%rax" }, struct { export pc: uint64 `json:"PC"`, bytes: string, go_syntax: string, intel_syntax: string, gnu_syntax: string } { pc: 0x450664, bytes: "e8173afdff", go_syntax: "CALL runtime.printint(SB)", intel_syntax: "call runtime.printint", gnu_syntax: "callq runtime.printint" }, struct { export pc: uint64 `json:"PC"`, bytes: string, go_syntax: string, intel_syntax: string, gnu_syntax: string } { pc: 0x45069b, bytes: "488d0575d90100", go_syntax: "LEAQ 0x1d975(IP), AX", intel_syntax: "lea rax, ptr [rip+0x1d975]", gnu_syntax: "lea 0x1d975(%rip),%rax" } }
    for test_case in test_cases {
        t.logf("%#x %s %s", test_case.pc, test_case.bytes, test_case.go_syntax)
        let (bs, _) = hex::decode_string(test_case.bytes)
        let (inst, err) = decode(bs, 64)
        if err != nil {
            t.errorf("decode error %v", err)
        }
        {
            let out = go_syntax(inst, test_case.pc, test_formatting_symname)
            if out != test_case.go_syntax {
                t.errorf("GoSyntax: %q", out)
            }
        }
        {
            let out_1 = intel_syntax(inst, test_case.pc, test_formatting_symname)
            if out_1 != test_case.intel_syntax {
                t.errorf("IntelSyntax: %q expected: %q", out_1, test_case.intel_syntax)
            }
        }
        {
            let out_2 = gnu_syntax(inst, test_case.pc, test_formatting_symname)
            if out_2 != test_case.gnu_syntax {
                t.errorf("GNUSyntax: %q expected: %q", out_2, test_case.gnu_syntax)
            }
        }
    }
}
