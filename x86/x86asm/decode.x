// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Table-driven decoding of x86 instructions.

module x86asm

import encoding.binary
import errors
import fmt
import runtime

// Set trace to true to cause the decoder to print the PC sequence
// of the executed instruction codes. This is typically only useful
// when you are running a test of a single input case.
const TRACE = false

type DecodeOp = uint16

const X_FAIL: DecodeOp = 0
const X_MATCH: DecodeOp = 1
const X_JUMP: DecodeOp = 2
const X_COND_BYTE: DecodeOp = 3
const X_COND_SLASH_R: DecodeOp = 4
const X_COND_PREFIX: DecodeOp = 5
const X_COND_IS64: DecodeOp = 6
const X_COND_DATA_SIZE: DecodeOp = 7
const X_COND_ADDR_SIZE: DecodeOp = 8
const X_COND_IS_MEM: DecodeOp = 9
const X_SET_OP: DecodeOp = 10
const X_READ_SLASH_R: DecodeOp = 11
const X_READ_IB: DecodeOp = 12
const X_READ_IW: DecodeOp = 13
const X_READ_ID: DecodeOp = 14
const X_READ_IO: DecodeOp = 15
const X_READ_CB: DecodeOp = 16
const X_READ_CW: DecodeOp = 17
const X_READ_CD: DecodeOp = 18
const X_READ_CP: DecodeOp = 19
const X_READ_CM: DecodeOp = 20
const X_ARG1: DecodeOp = 21
const X_ARG3: DecodeOp = 22
const X_ARG_AL: DecodeOp = 23
const X_ARG_AX: DecodeOp = 24
const X_ARG_CL: DecodeOp = 25
const X_ARG_CR0DASH_CR7: DecodeOp = 26
const X_ARG_CS: DecodeOp = 27
const X_ARG_DR0DASH_DR7: DecodeOp = 28
const X_ARG_DS: DecodeOp = 29
const X_ARG_DX: DecodeOp = 30
const X_ARG_EAX: DecodeOp = 31
const X_ARG_EDX: DecodeOp = 32
const X_ARG_ES: DecodeOp = 33
const X_ARG_FS: DecodeOp = 34
const X_ARG_GS: DecodeOp = 35
const X_ARG_IMM16: DecodeOp = 36
const X_ARG_IMM32: DecodeOp = 37
const X_ARG_IMM64: DecodeOp = 38
const X_ARG_IMM8: DecodeOp = 39
const X_ARG_IMM8U: DecodeOp = 40
const X_ARG_IMM16U: DecodeOp = 41
const X_ARG_M: DecodeOp = 42
const X_ARG_M128: DecodeOp = 43
const X_ARG_M256: DecodeOp = 44
const X_ARG_M1428BYTE: DecodeOp = 45
const X_ARG_M16: DecodeOp = 46
const X_ARG_M16AND16: DecodeOp = 47
const X_ARG_M16AND32: DecodeOp = 48
const X_ARG_M16AND64: DecodeOp = 49
const X_ARG_M16COLON16: DecodeOp = 50
const X_ARG_M16COLON32: DecodeOp = 51
const X_ARG_M16COLON64: DecodeOp = 52
const X_ARG_M16INT: DecodeOp = 53
const X_ARG_M2BYTE: DecodeOp = 54
const X_ARG_M32: DecodeOp = 55
const X_ARG_M32AND32: DecodeOp = 56
const X_ARG_M32FP: DecodeOp = 57
const X_ARG_M32INT: DecodeOp = 58
const X_ARG_M512BYTE: DecodeOp = 59
const X_ARG_M64: DecodeOp = 60
const X_ARG_M64FP: DecodeOp = 61
const X_ARG_M64INT: DecodeOp = 62
const X_ARG_M8: DecodeOp = 63
const X_ARG_M80BCD: DecodeOp = 64
const X_ARG_M80DEC: DecodeOp = 65
const X_ARG_M80FP: DecodeOp = 66
const X_ARG_M94108BYTE: DecodeOp = 67
const X_ARG_MM: DecodeOp = 68
const X_ARG_MM1: DecodeOp = 69
const X_ARG_MM2: DecodeOp = 70
const X_ARG_MM2_M64: DecodeOp = 71
const X_ARG_MM_M32: DecodeOp = 72
const X_ARG_MM_M64: DecodeOp = 73
const X_ARG_MEM: DecodeOp = 74
const X_ARG_MOFFS16: DecodeOp = 75
const X_ARG_MOFFS32: DecodeOp = 76
const X_ARG_MOFFS64: DecodeOp = 77
const X_ARG_MOFFS8: DecodeOp = 78
const X_ARG_PTR16COLON16: DecodeOp = 79
const X_ARG_PTR16COLON32: DecodeOp = 80
const X_ARG_R16: DecodeOp = 81
const X_ARG_R16OP: DecodeOp = 82
const X_ARG_R32: DecodeOp = 83
const X_ARG_R32_M16: DecodeOp = 84
const X_ARG_R32_M8: DecodeOp = 85
const X_ARG_R32OP: DecodeOp = 86
const X_ARG_R64: DecodeOp = 87
const X_ARG_R64_M16: DecodeOp = 88
const X_ARG_R64OP: DecodeOp = 89
const X_ARG_R8: DecodeOp = 90
const X_ARG_R8OP: DecodeOp = 91
const X_ARG_RAX: DecodeOp = 92
const X_ARG_RDX: DecodeOp = 93
const X_ARG_RM: DecodeOp = 94
const X_ARG_RM16: DecodeOp = 95
const X_ARG_RM32: DecodeOp = 96
const X_ARG_RM64: DecodeOp = 97
const X_ARG_RM8: DecodeOp = 98
const X_ARG_REG: DecodeOp = 99
const X_ARG_REG_M16: DecodeOp = 100
const X_ARG_REG_M32: DecodeOp = 101
const X_ARG_REG_M8: DecodeOp = 102
const X_ARG_REL16: DecodeOp = 103
const X_ARG_REL32: DecodeOp = 104
const X_ARG_REL8: DecodeOp = 105
const X_ARG_SS: DecodeOp = 106
const X_ARG_ST: DecodeOp = 107
const X_ARG_S_TI: DecodeOp = 108
const X_ARG_SREG: DecodeOp = 109
const X_ARG_TR0DASH_TR7: DecodeOp = 110
const X_ARG_XMM: DecodeOp = 111
const X_ARG_XMM0: DecodeOp = 112
const X_ARG_XMM1: DecodeOp = 113
const X_ARG_XMM2: DecodeOp = 114
const X_ARG_XMM2_M128: DecodeOp = 115
const X_ARG_YMM2_M256: DecodeOp = 116
const X_ARG_XMM2_M16: DecodeOp = 117
const X_ARG_XMM2_M32: DecodeOp = 118
const X_ARG_XMM2_M64: DecodeOp = 119
const X_ARG_XMM_M128: DecodeOp = 120
const X_ARG_XMM_M32: DecodeOp = 121
const X_ARG_XMM_M64: DecodeOp = 122
const X_ARG_YMM1: DecodeOp = 123
const X_ARG_RMF16: DecodeOp = 124
const X_ARG_RMF32: DecodeOp = 125
const X_ARG_RMF64: DecodeOp = 126

// instPrefix returns an Inst describing just one prefix byte.
// It is only used if there is a prefix followed by an unintelligible
// or invalid instruction byte sequence.
function inst_prefix(b: byte, mode: integer) -> (Inst, Error) {
    if TRACE {
        let (_, file, line, _) = runtime::caller(1)
        fmt::printf("%s:%d\n", file, line)
    }
    let mutable p = (b as Prefix)
    when p is {
        PREFIX_DATA_SIZE => {
            if mode == 16 {
                p = PREFIX_DATA32
            } else {
                p = PREFIX_DATA16
            }
        }
        PREFIX_ADDR_SIZE => {
            if mode == 32 {
                p = PREFIX_ADDR16
            } else {
                p = PREFIX_ADDR32
            }
        }
    }
    let mutable inst = Inst { len: 1 }
    inst.prefix = Prefixes { p }
    return (inst, nil)
}

// truncated reports a truncated instruction.
// For now we use instPrefix but perhaps later we will return
// a specific error here.
function truncated(src: [byte], mode: integer) -> (Inst, Error) {
    if src.length() == 0 {
        return (Inst {}, err_truncated)
    }
    return inst_prefix(src[0], mode)
}

// These are the errors returned by Decode.
export let err_invalid_mode = errors::new("invalid x86 mode in Decode")
export let err_truncated = errors::new("truncated instruction")
export let err_unrecognized = errors::new("unrecognized instruction")

// decoderCover records coverage information for which parts
// of the byte code have been executed.
let mutable decoder_cover: [boolean]

// Decode decodes the leading bytes in src as a single instruction.
// The mode arguments specifies the assumed processor mode:
// 16, 32, or 64 for 16-, 32-, and 64-bit execution modes.
export function decode(src: [byte], mode: integer) -> (Inst, Error) {
    return decode1(src, mode, false)
}

// decode1 is the implementation of Decode but takes an extra
// gnuCompat flag to cause it to change its behavior to mimic
// bugs (or at least unique features) of GNU libopcodes as used
// by objdump. We don't believe that logic is the right thing to do
// in general, but when testing against libopcodes it simplifies the
// comparison if we adjust a few small pieces of logic.
// The affected logic is in the conditional branch for "mandatory" prefixes,
// case xCondPrefix.
function decode1(mutable src: [byte], mode: integer, gnu_compat: boolean) -> (Inst, Error) {
    when mode is {
        16 | 32 | 64 => {
        }
        _ => {
            return (Inst {}, err_invalid_mode)
        }
    }
    if src.length() > 15 {
        src = src[..<15]
    }
    // prefix decoding information
    let mutable pos = 0
    let mutable nprefix = 0
    let mutable lock_index = -1
    let mutable rep_index = -1
    let mutable seg_index = -1
    let mutable data_size_index = -1
    let mutable addr_size_index = -1
    let mutable rex: Prefix = 0
    let mutable rex_used: Prefix = 0
    let mutable rex_index = -1
    let mutable vex: Prefix = 0
    let mutable vex_index = -1
    let mutable addr_mode = mode
    let mutable data_mode = mode
    // decoded ModR/M fields
    let mutable have_modrm: boolean = false
    let mutable modrm: integer = 0
    let mutable mod: integer = 0
    let mutable regop: integer = 0
    let mutable rm: integer = 0
    // if ModR/M is memory reference, Mem form
    let mutable mem: Mem = Mem {}
    let mutable have_mem: boolean = false
    // decoded SIB fields
    let mutable have_sib: boolean = false
    let mutable sib: integer = 0
    let mutable scale: integer = 0
    let mutable index_1: integer = 0
    let mutable base: integer = 0
    let mutable displen: integer = 0
    let mutable dispoff: integer = 0
    // decoded immediate values
    let mutable imm: int64 = 0
    let mutable imm8: int8 = 0
    let mutable immc: int64 = 0
    let mutable immcpos: integer = 0
    // output
    let mutable opshift: integer = 0
    let mutable inst: Inst = Inst {}
    let mutable narg: integer = 0
    if mode == 64 {
        data_mode = 32
    }
    label 'read_prefixes:
    while pos < src.length() {
        let mutable p = (src[pos] as Prefix)
        when p is {
            _ => {
                nprefix = pos
                break 'read_prefixes
            }
            0xF0 => {
                if lock_index >= 0 {
                    inst.prefix[lock_index] |= PREFIX_IGNORED
                }
                lock_index = pos
            }
            0xF2 | 0xF3 => {
                if rep_index >= 0 {
                    inst.prefix[rep_index] |= PREFIX_IGNORED
                }
                rep_index = pos
            }
            0x26 | 0x2E | 0x36 | 0x3E => {
                if mode == 64 {
                    p |= PREFIX_IGNORED
                    break
                }
                {
                    if seg_index >= 0 {
                        inst.prefix[seg_index] |= PREFIX_IGNORED
                    }
                    seg_index = pos
                }
            }
            0x64 | 0x65 => {
                if seg_index >= 0 {
                    inst.prefix[seg_index] |= PREFIX_IGNORED
                }
                seg_index = pos
            }
            0x66 => {
                if mode == 16 {
                    data_mode = 32
                    p = PREFIX_DATA32
                } else {
                    data_mode = 16
                    p = PREFIX_DATA16
                }
                if data_size_index >= 0 {
                    inst.prefix[data_size_index] |= PREFIX_IGNORED
                }
                data_size_index = pos
            }
            0x67 => {
                if mode == 32 {
                    addr_mode = 16
                    p = PREFIX_ADDR16
                } else {
                    addr_mode = 32
                    p = PREFIX_ADDR32
                }
                if addr_size_index >= 0 {
                    inst.prefix[addr_size_index] |= PREFIX_IGNORED
                }
                addr_size_index = pos
            }
            0xC5 => {
                if (pos == 0) and ((pos + 1) < src.length()) and ((mode == 64) or ((mode == 32) and ((src[pos + 1] & 0xc0) == 0xc0))) {
                    vex = p
                    vex_index = pos
                    inst.prefix[pos] = p
                    inst.prefix[pos + 1] = (src[pos + 1] as Prefix)
                    pos += 2
                    nprefix = pos
                    break 'read_prefixes
                } else {
                    nprefix = pos
                    break 'read_prefixes
                }
            }
            0xC4 => {
                if (pos == 0) and ((pos + 2) < src.length()) and ((mode == 64) or ((mode == 32) and ((src[pos + 1] & 0xc0) == 0xc0))) {
                    vex = p
                    vex_index = pos
                    inst.prefix[pos] = p
                    inst.prefix[pos + 1] = (src[pos + 1] as Prefix)
                    inst.prefix[pos + 2] = (src[pos + 2] as Prefix)
                    pos += 3
                    nprefix = pos
                    break 'read_prefixes
                } else {
                    nprefix = pos
                    break 'read_prefixes
                }
            }
            0x62 => {
                if (pos == 0) and ((pos + 3) < src.length()) and ((mode == 64) or ((mode == 32) and ((src[pos + 1] & 0xc0) == 0xc0))) {
                    vex = p
                    vex_index = pos
                    inst.prefix[pos] = p
                    inst.prefix[pos + 1] = (src[pos + 1] as Prefix)
                    inst.prefix[pos + 2] = (src[pos + 2] as Prefix)
                    inst.prefix[pos + 3] = (src[pos + 3] as Prefix)
                    pos += 4
                    nprefix = pos
                    break 'read_prefixes
                } else {
                    nprefix = pos
                    break 'read_prefixes
                }
            }
        }
        if pos >= inst.prefix.length() {
            return inst_prefix(src[0], mode)
        }
        inst.prefix[pos] = p
        pos += 1
    }
    if (pos < src.length()) and (mode == 64) and (src[pos] as Prefix).is_rex() and (vex == 0) {
        rex = (src[pos] as Prefix)
        rex_index = pos
        if pos >= inst.prefix.length() {
            return inst_prefix(src[0], mode)
        }
        inst.prefix[pos] = rex
        pos += 1
        if (rex & PREFIX_REXW) != 0 {
            data_mode = 64
            if data_size_index >= 0 {
                inst.prefix[data_size_index] |= PREFIX_IGNORED
            }
        }
    }
    opshift = 24
    if vex != 0 {
        when vex & 0xFF is {
            PREFIX_VEX3_BYTES | PREFIX_EVEX => {
                if (inst.prefix[vex_index + 2] & 0x80) != 0 {
                    data_mode = 64
                }
            }
        }
        inst.data_size = data_mode
        return decode_avx(src, pos, vex, vex_index, inst, mode)
    }
    let mutable old_pc: integer = 0
    let mutable prev_pc: integer = 0
    {
        let mutable pc = 1
        label 'decode:
        loop {
            old_pc = prev_pc
            prev_pc = pc
            if TRACE {
                println("run", pc)
            }
            let x = decoder[pc]
            if decoder_cover != nil {
                decoder_cover[pc] = true
            }
            pc += 1
            when (x as DecodeOp) is {
                X_COND_SLASH_R | X_READ_SLASH_R => {
                    if have_modrm {
                        return (Inst { len: pos }, err_internal)
                    }
                    have_modrm = true
                    if pos >= src.length() {
                        return truncated(src, mode)
                    }
                    modrm = (src[pos] as integer)
                    pos += 1
                    if opshift >= 0 {
                        inst.opcode |= (modrm as uint32) << (opshift as uint)
                        opshift -= 8
                    }
                    mod = modrm >> 6
                    regop = (modrm >> 3) & 07
                    rm = modrm & 07
                    if (rex & PREFIX_REXR) != 0 {
                        rex_used |= PREFIX_REXR
                        regop |= 8
                    }
                    if addr_mode == 16 {
                        if mod != 3 {
                            have_mem = true
                            mem = addr16[rm]
                            if (rm == 6) and (mod == 0) {
                                mem.base = 0
                            }
                            if ((mod == 0) and (rm == 6)) or (mod == 2) {
                                if (pos + 2) > src.length() {
                                    return truncated(src, mode)
                                }
                                mem.disp = ((binary::little_endian.uint16(src[pos..]) as int16) as int64)
                                pos += 2
                            }
                            if mod == 1 {
                                if pos >= src.length() {
                                    return truncated(src, mode)
                                }
                                mem.disp = ((src[pos] as int8) as int64)
                                pos += 1
                            }
                        }
                    } else {
                        have_mem = mod != 3
                        if (rm == 4) and (mod != 3) {
                            have_sib = true
                            if pos >= src.length() {
                                return truncated(src, mode)
                            }
                            sib = (src[pos] as integer)
                            pos += 1
                            if opshift >= 0 {
                                inst.opcode |= (sib as uint32) << (opshift as uint)
                                opshift -= 8
                            }
                            scale = sib >> 6
                            index_1 = (sib >> 3) & 07
                            base = sib & 07
                            if ((rex & PREFIX_REXB) != 0) or ((vex == 0xC4) and ((inst.prefix[vex_index + 1] & 0x20) == 0)) {
                                rex_used |= PREFIX_REXB
                                base |= 8
                            }
                            if ((rex & PREFIX_REXX) != 0) or ((vex == 0xC4) and ((inst.prefix[vex_index + 1] & 0x40) == 0)) {
                                rex_used |= PREFIX_REXX
                                index_1 |= 8
                            }
                            mem.scale = 1 << (scale as uint)
                            if index_1 == 4 {
                            } else {
                                mem.index = base_reg_for_bits(addr_mode) + (index_1 as Reg)
                            }
                            if ((base & 7) == 5) and (mod == 0) {
                            } else {
                                mem.base = base_reg_for_bits(addr_mode) + (base as Reg)
                            }
                        } else {
                            if (rex & PREFIX_REXB) != 0 {
                                rex_used |= PREFIX_REXB
                                rm |= 8
                            }
                            if ((mod == 0) and ((rm & 7) == 5)) or ((rm & 7) == 4) {
                            } else if mod != 3 {
                                mem.base = base_reg_for_bits(addr_mode) + (rm as Reg)
                            }
                        }
                        if ((mod == 0) and (((rm & 7) == 5) or (have_sib and ((base & 7) == 5)))) or (mod == 2) {
                            if (pos + 4) > src.length() {
                                return truncated(src, mode)
                            }
                            dispoff = pos
                            displen = 4
                            mem.disp = ((binary::little_endian.uint32(src[pos..]) as int32) as int64)
                            pos += 4
                        }
                        if mod == 1 {
                            if pos >= src.length() {
                                return truncated(src, mode)
                            }
                            dispoff = pos
                            displen = 1
                            mem.disp = ((src[pos] as int8) as int64)
                            pos += 1
                        }
                        if (mode == 64) and (mod == 0) and ((rm & 7) == 5) {
                            if addr_mode == 32 {
                                mem.base = EIP
                            } else {
                                mem.base = RIP
                            }
                        }
                    }
                    if seg_index >= 0 {
                        mem.segment = prefix_to_segment(inst.prefix[seg_index])
                    }
                }
            }
            when (x as DecodeOp) is {
                _ => {
                    println("bad op", x, "at", pc - 1, "from", old_pc)
                    return (Inst { len: pos }, err_internal)
                }
                X_FAIL => {
                    inst.op = 0
                    break 'decode
                }
                X_MATCH => {
                    break 'decode
                }
                X_JUMP => {
                    pc = (decoder[pc] as integer)
                }
                X_COND_BYTE => {
                    if pos >= src.length() {
                        return truncated(src, mode)
                    }
                    let b = src[pos]
                    let n = (decoder[pc] as integer)
                    pc += 1
                    {
                        let mutable i = 0
                        while i < n {
                            let (xb, xpc) = (decoder[pc], (decoder[pc + 1] as integer))
                            pc += 2
                            if b == (xb as byte) {
                                pc = xpc
                                pos += 1
                                if opshift >= 0 {
                                    inst.opcode |= (b as uint32) << (opshift as uint)
                                    opshift -= 8
                                }
                                continue 'decode
                            }
                            i += 1
                        }
                    }
                    if (decoder[pc] as DecodeOp) == X_JUMP {
                        pc = (decoder[pc + 1] as integer)
                    }
                    if (decoder[pc] as DecodeOp) == X_FAIL {
                        pos += 1
                    }
                }
                X_COND_IS64 => {
                    if mode == 64 {
                        pc = (decoder[pc + 1] as integer)
                    } else {
                        pc = (decoder[pc] as integer)
                    }
                }
                X_COND_IS_MEM => {
                    let mutable mem_1 = have_mem
                    if not have_modrm {
                        if pos >= src.length() {
                            return inst_prefix(src[0], mode)
                        }
                        mem_1 = (src[pos] >> 6) != 3
                    }
                    if mem_1 {
                        pc = (decoder[pc + 1] as integer)
                    } else {
                        pc = (decoder[pc] as integer)
                    }
                }
                X_COND_DATA_SIZE => {
                    when data_mode is {
                        16 => {
                            if data_size_index >= 0 {
                                inst.prefix[data_size_index] |= PREFIX_IMPLICIT
                            }
                            pc = (decoder[pc] as integer)
                        }
                        32 => {
                            if data_size_index >= 0 {
                                inst.prefix[data_size_index] |= PREFIX_IMPLICIT
                            }
                            pc = (decoder[pc + 1] as integer)
                        }
                        64 => {
                            rex_used |= PREFIX_REXW
                            pc = (decoder[pc + 2] as integer)
                        }
                    }
                }
                X_COND_ADDR_SIZE => {
                    when addr_mode is {
                        16 => {
                            if addr_size_index >= 0 {
                                inst.prefix[addr_size_index] |= PREFIX_IMPLICIT
                            }
                            pc = (decoder[pc] as integer)
                        }
                        32 => {
                            if addr_size_index >= 0 {
                                inst.prefix[addr_size_index] |= PREFIX_IMPLICIT
                            }
                            pc = (decoder[pc + 1] as integer)
                        }
                        64 => {
                            pc = (decoder[pc + 2] as integer)
                        }
                    }
                }
                X_COND_PREFIX => {
                    let n_1 = (decoder[pc] as integer)
                    pc += 1
                    let mutable saw_f3 = false
                    {
                        let mutable j = 0
                        while j < n_1 {
                            let prefix = (decoder[pc + (2 * j)] as Prefix)
                            if prefix.is_rex() {
                                rex_used |= prefix
                                if (rex & prefix) == prefix {
                                    pc = (decoder[pc + (2 * j) + 1] as integer)
                                    continue 'decode
                                }
                                j += 1
                                continue
                            }
                            let mutable ok = false
                            if prefix == 0 {
                                ok = true
                            } else if prefix.is_rex() {
                                rex_used |= prefix
                                if (rex & prefix) == prefix {
                                    ok = true
                                }
                            } else if (prefix == 0xC5) or (prefix == 0xC4) {
                                if vex == prefix {
                                    ok = true
                                }
                            } else if (vex != 0) and ((prefix == 0x0F) or (prefix == 0x0F38) or (prefix == 0x0F3A) or (prefix == 0x66) or (prefix == 0xF2) or (prefix == 0xF3)) {
                                let mutable vex_m: Prefix = 0
                                let mutable vex_p: Prefix = 0
                                if vex == 0xC5 {
                                    vex_m = 1
                                    vex_p = inst.prefix[vex_index + 1]
                                } else {
                                    vex_m = inst.prefix[vex_index + 1]
                                    vex_p = inst.prefix[vex_index + 2]
                                }
                                when prefix is {
                                    0x66 => {
                                        ok = (vex_p & 3) == 1
                                    }
                                    0xF3 => {
                                        ok = (vex_p & 3) == 2
                                    }
                                    0xF2 => {
                                        ok = (vex_p & 3) == 3
                                    }
                                    0x0F => {
                                        ok = (vex_m & 3) == 1
                                    }
                                    0x0F38 => {
                                        ok = (vex_m & 3) == 2
                                    }
                                    0x0F3A => {
                                        ok = (vex_m & 3) == 3
                                    }
                                }
                            } else {
                                if prefix == 0xF3 {
                                    saw_f3 = true
                                }
                                when prefix is {
                                    PREFIX_LOCK => {
                                        if lock_index >= 0 {
                                            inst.prefix[lock_index] |= PREFIX_IMPLICIT
                                            ok = true
                                        }
                                    }
                                    PREFIX_REP | PREFIX_REPN => {
                                        if (rep_index >= 0) and ((inst.prefix[rep_index] & 0xFF) == prefix) {
                                            inst.prefix[rep_index] |= PREFIX_IMPLICIT
                                            ok = true
                                        }
                                        if gnu_compat and not ok and (prefix == 0xF3) and (rep_index >= 0) and (((j + 1) >= n_1) or (decoder[pc + (2 * (j + 1))] != 0xF2)) {
                                            {
                                                let mutable i_1 = rep_index - 1
                                                while i_1 >= 0 {
                                                    if (inst.prefix[i_1] & 0xFF) == prefix {
                                                        inst.prefix[i_1] |= PREFIX_IMPLICIT
                                                        ok = true
                                                    }
                                                    i_1 -= 1
                                                }
                                            }
                                        }
                                        if gnu_compat and not ok and (prefix == 0xF2) and (rep_index >= 0) and not saw_f3 and ((inst.prefix[rep_index] & 0xFF) == 0xF3) {
                                            {
                                                let mutable i_2 = rep_index - 1
                                                while i_2 >= 0 {
                                                    if (inst.prefix[i_2] & 0xFF) == prefix {
                                                        inst.prefix[i_2] |= PREFIX_IMPLICIT
                                                        ok = true
                                                    }
                                                    i_2 -= 1
                                                }
                                            }
                                        }
                                    }
                                    PREFIX_CS | PREFIX_DS | PREFIX_ES | PREFIX_FS | PREFIX_GS | PREFIX_SS => {
                                        if (seg_index >= 0) and ((inst.prefix[seg_index] & 0xFF) == prefix) {
                                            inst.prefix[seg_index] |= PREFIX_IMPLICIT
                                            ok = true
                                        }
                                    }
                                    PREFIX_DATA_SIZE => {
                                        if (rep_index >= 0) and not gnu_compat {
                                            inst.op = 0
                                            break 'decode
                                        }
                                        if data_size_index >= 0 {
                                            inst.prefix[data_size_index] |= PREFIX_IMPLICIT
                                            ok = true
                                        }
                                    }
                                    PREFIX_ADDR_SIZE => {
                                        if addr_size_index >= 0 {
                                            inst.prefix[addr_size_index] |= PREFIX_IMPLICIT
                                            ok = true
                                        }
                                    }
                                }
                            }
                            if ok {
                                pc = (decoder[pc + (2 * j) + 1] as integer)
                                continue 'decode
                            }
                            j += 1
                        }
                    }
                    inst.op = 0
                    break 'decode
                }
                X_COND_SLASH_R => {
                    pc = (decoder[pc + (regop & 7)] as integer)
                }
                X_READ_SLASH_R => {
                }
                X_READ_IB => {
                    if pos >= src.length() {
                        return truncated(src, mode)
                    }
                    imm8 = (src[pos] as int8)
                    pos += 1
                }
                X_READ_IW => {
                    if (pos + 2) > src.length() {
                        return truncated(src, mode)
                    }
                    imm = (binary::little_endian.uint16(src[pos..]) as int64)
                    pos += 2
                }
                X_READ_ID => {
                    if (pos + 4) > src.length() {
                        return truncated(src, mode)
                    }
                    imm = (binary::little_endian.uint32(src[pos..]) as int64)
                    pos += 4
                }
                X_READ_IO => {
                    if (pos + 8) > src.length() {
                        return truncated(src, mode)
                    }
                    imm = (binary::little_endian.uint64(src[pos..]) as int64)
                    pos += 8
                }
                X_READ_CB => {
                    if pos >= src.length() {
                        return truncated(src, mode)
                    }
                    immcpos = pos
                    immc = (src[pos] as int64)
                    pos += 1
                }
                X_READ_CW => {
                    if (pos + 2) > src.length() {
                        return truncated(src, mode)
                    }
                    immcpos = pos
                    immc = (binary::little_endian.uint16(src[pos..]) as int64)
                    pos += 2
                }
                X_READ_CM => {
                    immcpos = pos
                    if addr_mode == 16 {
                        if (pos + 2) > src.length() {
                            return truncated(src, mode)
                        }
                        immc = (binary::little_endian.uint16(src[pos..]) as int64)
                        pos += 2
                    } else if addr_mode == 32 {
                        if (pos + 4) > src.length() {
                            return truncated(src, mode)
                        }
                        immc = (binary::little_endian.uint32(src[pos..]) as int64)
                        pos += 4
                    } else {
                        if (pos + 8) > src.length() {
                            return truncated(src, mode)
                        }
                        immc = (binary::little_endian.uint64(src[pos..]) as int64)
                        pos += 8
                    }
                }
                X_READ_CD => {
                    immcpos = pos
                    if (pos + 4) > src.length() {
                        return truncated(src, mode)
                    }
                    immc = (binary::little_endian.uint32(src[pos..]) as int64)
                    pos += 4
                }
                X_READ_CP => {
                    immcpos = pos
                    if (pos + 6) > src.length() {
                        return truncated(src, mode)
                    }
                    let w = binary::little_endian.uint32(src[pos..])
                    let w2 = binary::little_endian.uint16(src[pos + 4..])
                    immc = ((w2 as int64) << 32) | (w as int64)
                    pos += 6
                }
                X_SET_OP => {
                    inst.op = (decoder[pc] as Op)
                    pc += 1
                }
                X_ARG1 | X_ARG3 | X_ARG_AL | X_ARG_AX | X_ARG_CL | X_ARG_CS | X_ARG_DS | X_ARG_DX | X_ARG_EAX | X_ARG_EDX | X_ARG_ES | X_ARG_FS | X_ARG_GS | X_ARG_RAX | X_ARG_RDX | X_ARG_SS | X_ARG_ST | X_ARG_XMM0 => {
                    inst.args[narg] = fixed_arg[x]
                    narg += 1
                }
                X_ARG_IMM8 => {
                    inst.args[narg] = (imm8 as Imm)
                    narg += 1
                }
                X_ARG_IMM8U => {
                    inst.args[narg] = ((imm8 as uint8) as Imm)
                    narg += 1
                }
                X_ARG_IMM16 => {
                    inst.args[narg] = ((imm as int16) as Imm)
                    narg += 1
                }
                X_ARG_IMM16U => {
                    inst.args[narg] = ((imm as uint16) as Imm)
                    narg += 1
                }
                X_ARG_IMM32 => {
                    inst.args[narg] = ((imm as int32) as Imm)
                    narg += 1
                }
                X_ARG_IMM64 => {
                    inst.args[narg] = (imm as Imm)
                    narg += 1
                }
                X_ARG_M | X_ARG_M128 | X_ARG_M256 | X_ARG_M1428BYTE | X_ARG_M16 | X_ARG_M16AND16 | X_ARG_M16AND32 | X_ARG_M16AND64 | X_ARG_M16COLON16 | X_ARG_M16COLON32 | X_ARG_M16COLON64 | X_ARG_M16INT | X_ARG_M2BYTE | X_ARG_M32 | X_ARG_M32AND32 | X_ARG_M32FP | X_ARG_M32INT | X_ARG_M512BYTE | X_ARG_M64 | X_ARG_M64FP | X_ARG_M64INT | X_ARG_M8 | X_ARG_M80BCD | X_ARG_M80DEC | X_ARG_M80FP | X_ARG_M94108BYTE | X_ARG_MEM => {
                    if not have_mem {
                        inst.op = 0
                        break 'decode
                    }
                    inst.args[narg] = mem
                    inst.mem_bytes = (mem_bytes[(x as DecodeOp)] as integer)
                    if mem.base == RIP {
                        inst.pc_rel = displen
                        inst.pc_rel_off = dispoff
                    }
                    narg += 1
                }
                X_ARG_PTR16COLON16 => {
                    inst.args[narg] = ((immc >> 16) as Imm)
                    inst.args[narg + 1] = ((immc & ((1 << 16) - 1)) as Imm)
                    narg += 2
                }
                X_ARG_PTR16COLON32 => {
                    inst.args[narg] = ((immc >> 32) as Imm)
                    inst.args[narg + 1] = ((immc & ((1 << 32) - 1)) as Imm)
                    narg += 2
                }
                X_ARG_MOFFS8 | X_ARG_MOFFS16 | X_ARG_MOFFS32 | X_ARG_MOFFS64 => {
                    mem = Mem { disp: (immc as int64) }
                    if seg_index >= 0 {
                        mem.segment = prefix_to_segment(inst.prefix[seg_index])
                        inst.prefix[seg_index] |= PREFIX_IMPLICIT
                    }
                    inst.args[narg] = mem
                    inst.mem_bytes = (mem_bytes[(x as DecodeOp)] as integer)
                    if mem.base == RIP {
                        inst.pc_rel = displen
                        inst.pc_rel_off = dispoff
                    }
                    narg += 1
                }
                X_ARG_YMM1 => {
                    let mutable base_1 = base_reg[x]
                    let mutable index_2 = (regop as Reg)
                    if (inst.prefix[vex_index + 1] & 0x80) == 0 {
                        index_2 += 8
                    }
                    inst.args[narg] = base_1 + index_2
                    narg += 1
                }
                X_ARG_R8 | X_ARG_R16 | X_ARG_R32 | X_ARG_R64 | X_ARG_XMM | X_ARG_XMM1 | X_ARG_DR0DASH_DR7 => {
                    let mutable base_2 = base_reg[x]
                    let mutable index_3 = (regop as Reg)
                    if (rex != 0) and (base_2 == AL) and (index_3 >= 4) {
                        rex_used |= PREFIX_REX
                        index_3 -= 4
                        base_2 = SPB
                    }
                    inst.args[narg] = base_2 + index_3
                    narg += 1
                }
                X_ARG_MM | X_ARG_MM1 | X_ARG_TR0DASH_TR7 => {
                    inst.args[narg] = base_reg[x] + ((regop & 7) as Reg)
                    narg += 1
                }
                X_ARG_CR0DASH_CR7 => {
                    if lock_index >= 0 {
                        inst.prefix[lock_index] |= PREFIX_IMPLICIT
                        regop += 8
                    }
                    inst.args[narg] = CR0 + (regop as Reg)
                    narg += 1
                }
                X_ARG_SREG => {
                    regop &= 7
                    if regop >= 6 {
                        inst.op = 0
                        break 'decode
                    }
                    inst.args[narg] = ES + (regop as Reg)
                    narg += 1
                }
                X_ARG_RMF16 | X_ARG_RMF32 | X_ARG_RMF64 => {
                    let mutable base_3 = base_reg[x]
                    let mutable index_4 = ((modrm & 07) as Reg)
                    if (rex & PREFIX_REXB) != 0 {
                        rex_used |= PREFIX_REXB
                        index_4 += 8
                    }
                    inst.args[narg] = base_3 + index_4
                    narg += 1
                }
                X_ARG_R8OP | X_ARG_R16OP | X_ARG_R32OP | X_ARG_R64OP | X_ARG_S_TI => {
                    let n_2 = (inst.opcode >> ((opshift + 8) as uint)) & 07
                    let mutable base_4 = base_reg[x]
                    let mutable index_5 = (n_2 as Reg)
                    if ((rex & PREFIX_REXB) != 0) and ((x as DecodeOp) != X_ARG_S_TI) {
                        rex_used |= PREFIX_REXB
                        index_5 += 8
                    }
                    if (rex != 0) and (base_4 == AL) and (index_5 >= 4) {
                        rex_used |= PREFIX_REX
                        index_5 -= 4
                        base_4 = SPB
                    }
                    inst.args[narg] = base_4 + index_5
                    narg += 1
                }
                X_ARG_RM8 | X_ARG_RM16 | X_ARG_RM32 | X_ARG_RM64 | X_ARG_R32_M16 | X_ARG_R32_M8 | X_ARG_R64_M16 | X_ARG_MM_M32 | X_ARG_MM_M64 | X_ARG_MM2_M64 | X_ARG_XMM2_M16 | X_ARG_XMM2_M32 | X_ARG_XMM2_M64 | X_ARG_XMM_M64 | X_ARG_XMM_M128 | X_ARG_XMM_M32 | X_ARG_XMM2_M128 | X_ARG_YMM2_M256 => {
                    if have_mem {
                        inst.args[narg] = mem
                        inst.mem_bytes = (mem_bytes[(x as DecodeOp)] as integer)
                        if mem.base == RIP {
                            inst.pc_rel = displen
                            inst.pc_rel_off = dispoff
                        }
                    } else {
                        let mutable base_5 = base_reg[x]
                        let mutable index_6 = (rm as Reg)
                        when (x as DecodeOp) is {
                            X_ARG_MM_M32 | X_ARG_MM_M64 | X_ARG_MM2_M64 => {
                                index_6 &= 7
                            }
                            X_ARG_RM8 => {
                                if (rex != 0) and (index_6 >= 4) {
                                    rex_used |= PREFIX_REX
                                    index_6 -= 4
                                    base_5 = SPB
                                }
                            }
                            X_ARG_YMM2_M256 => {
                                if (vex == 0xC4) and ((inst.prefix[vex_index + 1] & 0x40) == 0x40) {
                                    index_6 += 8
                                }
                            }
                        }
                        inst.args[narg] = base_5 + index_6
                    }
                    narg += 1
                }
                X_ARG_MM2 => {
                    if have_mem {
                        inst.op = 0
                        break 'decode
                    }
                    inst.args[narg] = base_reg[x] + ((rm & 7) as Reg)
                    narg += 1
                }
                X_ARG_XMM2 => {
                    if have_mem {
                        inst.op = 0
                        break 'decode
                    }
                    inst.args[narg] = base_reg[x] + (rm as Reg)
                    narg += 1
                }
                X_ARG_REL8 => {
                    inst.pc_rel_off = immcpos
                    inst.pc_rel = 1
                    inst.args[narg] = ((immc as int8) as Rel)
                    narg += 1
                }
                X_ARG_REL16 => {
                    inst.pc_rel_off = immcpos
                    inst.pc_rel = 2
                    inst.args[narg] = ((immc as int16) as Rel)
                    narg += 1
                }
                X_ARG_REL32 => {
                    inst.pc_rel_off = immcpos
                    inst.pc_rel = 4
                    inst.args[narg] = ((immc as int32) as Rel)
                    narg += 1
                }
            }
        }
    }
    if inst.op == 0 {
        if nprefix > 0 {
            return inst_prefix(src[0], mode)
        }
        return (Inst { len: pos }, err_unrecognized)
    }
    if (inst.op == XCHG) and ((inst.opcode >> 24) == 0x90) {
        if (inst.args[0] == RAX) or (inst.args[0] == EAX) or (inst.args[0] == AX) {
            inst.op = NOP
            if data_size_index >= 0 {
                inst.prefix[data_size_index] &= ~(PREFIX_IMPLICIT as Prefix)
            }
            inst.args[0] = nil
            inst.args[1] = nil
        }
        if (rep_index >= 0) and (inst.prefix[rep_index] == 0xF3) {
            inst.prefix[rep_index] |= PREFIX_IMPLICIT
            inst.op = PAUSE
            inst.args[0] = nil
            inst.args[1] = nil
        } else if gnu_compat {
            {
                let mutable i_3 = nprefix - 1
                while i_3 >= 0 {
                    if (inst.prefix[i_3] & 0xFF) == 0xF3 {
                        inst.prefix[i_3] |= PREFIX_IMPLICIT
                        inst.op = PAUSE
                        inst.args[0] = nil
                        inst.args[1] = nil
                        break
                    }
                    i_3 -= 1
                }
            }
        }
    }
    let default_seg = function() -> Reg {
        if seg_index >= 0 {
            inst.prefix[seg_index] |= PREFIX_IMPLICIT
            return prefix_to_segment(inst.prefix[seg_index])
        }
        return DS
    }
    let mutable used_addr_size = false
    when inst.op is {
        INSB | INSW | INSD => {
            inst.args[0] = Mem { segment: ES, base: (base_reg_for_bits(addr_mode) + DI) - AX }
            inst.args[1] = DX
            used_addr_size = true
        }
        OUTSB | OUTSW | OUTSD => {
            inst.args[0] = DX
            inst.args[1] = Mem { segment: default_seg(), base: (base_reg_for_bits(addr_mode) + SI) - AX }
            used_addr_size = true
        }
        MOVSB | MOVSW | MOVSD | MOVSQ => {
            inst.args[0] = Mem { segment: ES, base: (base_reg_for_bits(addr_mode) + DI) - AX }
            inst.args[1] = Mem { segment: default_seg(), base: (base_reg_for_bits(addr_mode) + SI) - AX }
            used_addr_size = true
        }
        CMPSB | CMPSW | CMPSD | CMPSQ => {
            inst.args[0] = Mem { segment: default_seg(), base: (base_reg_for_bits(addr_mode) + SI) - AX }
            inst.args[1] = Mem { segment: ES, base: (base_reg_for_bits(addr_mode) + DI) - AX }
            used_addr_size = true
        }
        LODSB | LODSW | LODSD | LODSQ => {
            when inst.op is {
                LODSB => {
                    inst.args[0] = AL
                }
                LODSW => {
                    inst.args[0] = AX
                }
                LODSD => {
                    inst.args[0] = EAX
                }
                LODSQ => {
                    inst.args[0] = RAX
                }
            }
            inst.args[1] = Mem { segment: default_seg(), base: (base_reg_for_bits(addr_mode) + SI) - AX }
            used_addr_size = true
        }
        STOSB | STOSW | STOSD | STOSQ => {
            inst.args[0] = Mem { segment: ES, base: (base_reg_for_bits(addr_mode) + DI) - AX }
            when inst.op is {
                STOSB => {
                    inst.args[1] = AL
                }
                STOSW => {
                    inst.args[1] = AX
                }
                STOSD => {
                    inst.args[1] = EAX
                }
                STOSQ => {
                    inst.args[1] = RAX
                }
            }
            used_addr_size = true
        }
        SCASB | SCASW | SCASD | SCASQ => {
            inst.args[1] = Mem { segment: ES, base: (base_reg_for_bits(addr_mode) + DI) - AX }
            when inst.op is {
                SCASB => {
                    inst.args[0] = AL
                }
                SCASW => {
                    inst.args[0] = AX
                }
                SCASD => {
                    inst.args[0] = EAX
                }
                SCASQ => {
                    inst.args[0] = RAX
                }
            }
            used_addr_size = true
        }
        XLATB => {
            inst.args[0] = Mem { segment: default_seg(), base: (base_reg_for_bits(addr_mode) + BX) - AX }
            used_addr_size = true
        }
    }
    if have_mem or used_addr_size {
        if addr_size_index >= 0 {
            inst.prefix[addr_size_index] |= PREFIX_IMPLICIT
        }
    }
    if have_mem {
        if seg_index >= 0 {
            inst.prefix[seg_index] |= PREFIX_IMPLICIT
        }
    }
    if is_cond_jmp[inst.op] or is_loop[inst.op] or (inst.op == JCXZ) or (inst.op == JECXZ) or (inst.op == JRCXZ) {
        {
            let mutable i_4 = nprefix - 1
            label 'predict_loop:
            while i_4 >= 0 {
                let mutable p_1 = inst.prefix[i_4]
                when p_1 & 0xFF is {
                    PREFIX_CS => {
                        inst.prefix[i_4] = PREFIX_PN
                        break 'predict_loop
                    }
                    PREFIX_DS => {
                        inst.prefix[i_4] = PREFIX_PT
                        break 'predict_loop
                    }
                }
                i_4 -= 1
            }
        }
    }
    if is_cond_jmp[inst.op] or (inst.op == JMP) or (inst.op == CALL) or (inst.op == RET) {
        {
            let mutable i_5 = nprefix - 1
            while i_5 >= 0 {
                let mutable p_2 = inst.prefix[i_5]
                if (p_2 & ~(PREFIX_IGNORED as Prefix)) == PREFIX_REPN {
                    inst.prefix[i_5] = PREFIX_BND
                    break
                }
                i_5 -= 1
            }
        }
    }
    let mutable has_lock = false
    if (lock_index >= 0) and ((inst.prefix[lock_index] & PREFIX_IMPLICIT) == 0) {
        when inst.op is {
            ADD | ADC | AND | BTC | BTR | BTS | CMPXCHG | CMPXCHG8_B | CMPXCHG16_B | DEC | INC | NEG | NOT | OR | SBB | SUB | XOR | XADD | XCHG => {
                if is_mem(inst.args[0]) {
                    has_lock = true
                    break
                }
                {
                    inst.prefix[lock_index] |= PREFIX_INVALID
                }
            }
            _ => {
                inst.prefix[lock_index] |= PREFIX_INVALID
            }
        }
    }
    if is_mem(inst.args[0]) {
        if inst.op == XCHG {
            has_lock = true
        }
        {
            let mutable i_6 = inst.prefix.length() - 1
            while i_6 >= 0 {
                let mutable p_3 = inst.prefix[i_6] & ~(PREFIX_IGNORED as Prefix)
                when p_3 is {
                    PREFIX_REPN => {
                        if has_lock {
                            inst.prefix[i_6] = (inst.prefix[i_6] & PREFIX_IGNORED) | PREFIX_XACQUIRE
                        }
                    }
                    PREFIX_REP => {
                        if has_lock {
                            inst.prefix[i_6] = (inst.prefix[i_6] & PREFIX_IGNORED) | PREFIX_XRELEASE
                        }
                        if inst.op == MOV {
                            let op = (inst.opcode >> 24) & ~(1 as uint32)
                            if (op == 0x88) or (op == 0xC6) {
                                inst.prefix[i_6] = (inst.prefix[i_6] & PREFIX_IGNORED) | PREFIX_XRELEASE
                            }
                        }
                    }
                }
                i_6 -= 1
            }
        }
    }
    if rep_index >= 0 {
        when inst.prefix[rep_index] is {
            PREFIX_REP | PREFIX_REPN => {
                when inst.op is {
                    INSB | INSW | INSD | MOVSB | MOVSW | MOVSD | MOVSQ | OUTSB | OUTSW | OUTSD | LODSB | LODSW | LODSD | LODSQ | CMPSB | CMPSW | CMPSD | CMPSQ | SCASB | SCASW | SCASD | SCASQ | STOSB | STOSW | STOSD | STOSQ => {
                    }
                    _ => {
                        inst.prefix[rep_index] |= PREFIX_IGNORED
                    }
                }
            }
        }
    }
    if rex_index >= 0 {
        if rex_used != 0 {
            rex_used |= PREFIX_REX
        }
        if (rex & ~(rex_used as Prefix)) == 0 {
            inst.prefix[rex_index] |= PREFIX_IMPLICIT
        }
    }
    inst.data_size = data_mode
    inst.addr_size = addr_mode
    inst.mode = mode
    inst.len = pos
    return (inst, nil)
}

let err_internal = errors::new("internal error")

// addr16 records the eight 16-bit addressing modes.
let addr16 = ([Mem; 8]) { Mem { base: BX, scale: 1, index: SI }, Mem { base: BX, scale: 1, index: DI }, Mem { base: BP, scale: 1, index: SI }, Mem { base: BP, scale: 1, index: DI }, Mem { base: SI }, Mem { base: DI }, Mem { base: BP }, Mem { base: BX } }

// baseRegForBits returns the base register for a given register size in bits.
function base_reg_for_bits(bits: integer) -> Reg {
    when bits is {
        8 => {
            return AL
        }
        16 => {
            return AX
        }
        32 => {
            return EAX
        }
        64 => {
            return RAX
        }
    }
    return 0
}

// baseReg records the base register for argument types that specify
// a range of registers indexed by op, regop, or rm.
let mutable base_reg = ([Reg]) { X_ARG_DR0DASH_DR7: DR0, X_ARG_MM1: M0, X_ARG_MM2: M0, X_ARG_MM2_M64: M0, X_ARG_MM: M0, X_ARG_MM_M32: M0, X_ARG_MM_M64: M0, X_ARG_R16: AX, X_ARG_R16OP: AX, X_ARG_R32: EAX, X_ARG_R32_M16: EAX, X_ARG_R32_M8: EAX, X_ARG_R32OP: EAX, X_ARG_R64: RAX, X_ARG_R64_M16: RAX, X_ARG_R64OP: RAX, X_ARG_R8: AL, X_ARG_R8OP: AL, X_ARG_RM16: AX, X_ARG_RM32: EAX, X_ARG_RM64: RAX, X_ARG_RM8: AL, X_ARG_RMF16: AX, X_ARG_RMF32: EAX, X_ARG_RMF64: RAX, X_ARG_S_TI: F0, X_ARG_TR0DASH_TR7: TR0, X_ARG_XMM1: X0, X_ARG_YMM1: X0, X_ARG_XMM2: X0, X_ARG_XMM2_M128: X0, X_ARG_YMM2_M256: X0, X_ARG_XMM2_M16: X0, X_ARG_XMM2_M32: X0, X_ARG_XMM2_M64: X0, X_ARG_XMM: X0, X_ARG_XMM_M128: X0, X_ARG_XMM_M32: X0, X_ARG_XMM_M64: X0 }

// prefixToSegment returns the segment register
// corresponding to a particular segment prefix.
function prefix_to_segment(p: Prefix) -> Reg {
    when p & ~(PREFIX_IMPLICIT as Prefix) is {
        PREFIX_CS => {
            return CS
        }
        PREFIX_DS => {
            return DS
        }
        PREFIX_ES => {
            return ES
        }
        PREFIX_FS => {
            return FS
        }
        PREFIX_GS => {
            return GS
        }
        PREFIX_SS => {
            return SS
        }
    }
    return 0
}

// fixedArg records the fixed arguments corresponding to the given bytecodes.
let fixed_arg = ([Arg]) { X_ARG1: (1 as Imm), X_ARG3: (3 as Imm), X_ARG_AL: AL, X_ARG_AX: AX, X_ARG_DX: DX, X_ARG_EAX: EAX, X_ARG_EDX: EDX, X_ARG_RAX: RAX, X_ARG_RDX: RDX, X_ARG_CL: CL, X_ARG_CS: CS, X_ARG_DS: DS, X_ARG_ES: ES, X_ARG_FS: FS, X_ARG_GS: GS, X_ARG_SS: SS, X_ARG_ST: F0, X_ARG_XMM0: X0 }

// memBytes records the size of the memory pointed at
// by a memory argument of the given form.
let mem_bytes = ([int8]) { X_ARG_M128: 128 / 8, X_ARG_M256: 256 / 8, X_ARG_M16: 16 / 8, X_ARG_M16AND16: (16 + 16) / 8, X_ARG_M16COLON16: (16 + 16) / 8, X_ARG_M16COLON32: (16 + 32) / 8, X_ARG_M16INT: 16 / 8, X_ARG_M2BYTE: 2, X_ARG_M32: 32 / 8, X_ARG_M32AND32: (32 + 32) / 8, X_ARG_M32FP: 32 / 8, X_ARG_M32INT: 32 / 8, X_ARG_M64: 64 / 8, X_ARG_M64FP: 64 / 8, X_ARG_M64INT: 64 / 8, X_ARG_MM2_M64: 64 / 8, X_ARG_MM_M32: 32 / 8, X_ARG_MM_M64: 64 / 8, X_ARG_MOFFS16: 16 / 8, X_ARG_MOFFS32: 32 / 8, X_ARG_MOFFS64: 64 / 8, X_ARG_MOFFS8: 8 / 8, X_ARG_R32_M16: 16 / 8, X_ARG_R32_M8: 8 / 8, X_ARG_R64_M16: 16 / 8, X_ARG_RM16: 16 / 8, X_ARG_RM32: 32 / 8, X_ARG_RM64: 64 / 8, X_ARG_RM8: 8 / 8, X_ARG_XMM2_M128: 128 / 8, X_ARG_YMM2_M256: 256 / 8, X_ARG_XMM2_M16: 16 / 8, X_ARG_XMM2_M32: 32 / 8, X_ARG_XMM2_M64: 64 / 8, X_ARG_XMM: 128 / 8, X_ARG_XMM_M128: 128 / 8, X_ARG_XMM_M32: 32 / 8, X_ARG_XMM_M64: 64 / 8 }

// isCondJmp records the conditional jumps.
let is_cond_jmp = ([boolean; MAX_OP + 1]) { JA: true, JAE: true, JB: true, JBE: true, JE: true, JG: true, JGE: true, JL: true, JLE: true, JNE: true, JNO: true, JNP: true, JNS: true, JO: true, JP: true, JS: true }

// isLoop records the loop operators.
let is_loop = ([boolean; MAX_OP + 1]) { LOOP: true, LOOPE: true, LOOPNE: true, JECXZ: true, JRCXZ: true }
