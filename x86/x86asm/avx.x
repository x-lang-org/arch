// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module x86asm

import encoding.binary
import errors

// decodeAVX decodes AVX/AVX2/AVX-512 instructions.
// It is called from decode1 when a VEX or EVEX prefix is detected.
function decode_avx(src: [byte], mutable pos: integer, vex: Prefix, vex_index: integer, mutable inst: Inst, mode: integer) -> (Inst, Error) {
    let mutable vex_p: uint8 = 0
    let mutable vex_l: uint8 = 0
    let mutable vex_w: uint8 = 0
    let mutable map_select: uint8 = 0
    let mutable vvvv: uint8 = 0
    let mutable vex_r: uint8 = 0
    let mutable vex_x: uint8 = 0
    let mutable vex_b: uint8 = 0
    let mutable evex: boolean = false
    let mutable evex_r_prime: uint8 = 0
    let mutable evex_v_prime: uint8 = 0
    let mutable evex_aaa: uint8 = 0
    let mutable evex_z: uint8 = 0
    let mutable evex_b: uint8 = 0
    vex_r = 1
    vex_x = 1
    vex_b = 1
    evex_r_prime = 1
    evex_v_prime = 1
    if vex == 0xC5 {
        let b1 = (inst.prefix[vex_index + 1] as uint8)
        vex_r = (b1 >> 7) & 1
        vvvv = (b1 >> 3) & 0xF
        vex_l = (b1 >> 2) & 1
        vex_p = b1 & 3
        map_select = 1
    } else if vex == 0xC4 {
        let b1_1 = (inst.prefix[vex_index + 1] as uint8)
        let b2 = (inst.prefix[vex_index + 2] as uint8)
        vex_r = (b1_1 >> 7) & 1
        vex_x = (b1_1 >> 6) & 1
        vex_b = (b1_1 >> 5) & 1
        map_select = b1_1 & 0x1F
        vex_w = (b2 >> 7) & 1
        vvvv = (b2 >> 3) & 0xF
        vex_l = (b2 >> 2) & 1
        vex_p = b2 & 3
    } else if vex == 0x62 {
        evex = true
        let b1_2 = (inst.prefix[vex_index + 1] as uint8)
        let b2_1 = (inst.prefix[vex_index + 2] as uint8)
        let b3 = (inst.prefix[vex_index + 3] as uint8)
        vex_r = (b1_2 >> 7) & 1
        vex_x = (b1_2 >> 6) & 1
        vex_b = (b1_2 >> 5) & 1
        evex_r_prime = (b1_2 >> 4) & 1
        map_select = b1_2 & 3
        vex_w = (b2_1 >> 7) & 1
        vvvv = (b2_1 >> 3) & 0xF
        vex_p = b2_1 & 3
        evex_z = (b3 >> 7) & 1
        vex_l = (b3 >> 5) & 3
        evex_b = (b3 >> 4) & 1
        evex_v_prime = (b3 >> 3) & 1
        evex_aaa = b3 & 7
    }
    _ = evex_z
    if pos >= src.length() {
        return (inst, errors::new("truncated"))
    }
    let opbyte = src[pos]
    pos += 1
    let mutable candidates: [&AvxOptab] = nil
    when map_select is {
        1 => {
            candidates = avx_map0_f[opbyte]
        }
        2 => {
            candidates = avx_map0_f38[opbyte]
        }
        3 => {
            candidates = avx_map0_f3_a[opbyte]
        }
    }
    if candidates.length() == 0 {
        return (inst, errors::new("unknown AVX Opcode"))
    }
    let mutable modrm: uint8 = 0
    let mutable have_mod_rm: boolean = false
    if pos < src.length() {
        modrm = src[pos]
        have_mod_rm = true
    }
    let mutable match: &AvxOptab = nil
    for i in 0..<candidates.length() {
        let c = candidates[i]
        if evex != c.evex {
            continue
        }
        let c_vex_p = c.vex_p
        let mutable p_match = false
        when c_vex_p is {
            0 => {
                p_match = vex_p == 0
            }
            1 => {
                p_match = vex_p == 1
            }
            2 => {
                p_match = vex_p == 3
            }
            3 => {
                p_match = vex_p == 2
            }
        }
        if not p_match {
            continue
        }
        let mutable match_vex_l = vex_l
        if evex and (evex_b != 0) and have_mod_rm and ((modrm >> 6) == 3) {
            let mutable has_zmm = false
            for j in 0..<candidates.length() {
                if (candidates[j].evex == c.evex) and (candidates[j].vex_p == c.vex_p) and (candidates[j].vex_w == c.vex_w) and (candidates[j].vex_l == 2) {
                    has_zmm = true
                    break
                }
            }
            if has_zmm {
                match_vex_l = 2
            } else {
                match_vex_l = 0
            }
        }
        if c.vex_l != match_vex_l {
            continue
        }
        if c.vex_w != vex_w {
            continue
        }
        if have_mod_rm and not c.no_mod_rm {
            let mutable mod = modrm >> 6
            let mutable reg = (modrm >> 3) & 7
            if (c.opdigit != -1) and (reg != (c.opdigit as uint8)) {
                continue
            }
            if (c.ismem == 1) and (mod == 3) {
                continue
            }
            if (c.ismem == 0) and (mod != 3) {
                continue
            }
        }
        match = c
        break
    }
    if match == nil {
        return (Inst { len: 1 }, err_unrecognized)
    }
    inst.op = match.op
    if match.no_mod_rm {
        have_mod_rm = false
    }
    let mutable mod_1: uint8 = 0
    let mutable reg_1: uint8 = 0
    let mutable rm: uint8 = 0
    let mutable sib: uint8 = 0
    let mutable have_sib: boolean = false
    let mutable mem: Mem = Mem {}
    let addr_mode = mode
    if have_mod_rm {
        mod_1 = modrm >> 6
        reg_1 = (modrm >> 3) & 7
        rm = modrm & 7
        pos += 1
        if (mod_1 != 3) and (rm == 4) {
            if pos >= src.length() {
                return (inst, errors::new("truncated"))
            }
            sib = src[pos]
            have_sib = true
            pos += 1
        }
        let mutable disp: int64 = 0
        if ((mod_1 == 0) and ((rm == 5) or (have_sib and ((sib & 7) == 5)))) or (mod_1 == 2) {
            if (pos + 4) > src.length() {
                return (inst, errors::new("truncated"))
            }
            disp = ((binary::little_endian.uint32(src[pos..]) as int32) as int64)
            pos += 4
        } else if mod_1 == 1 {
            if pos >= src.length() {
                return (inst, errors::new("truncated"))
            }
            disp = ((src[pos] as int8) as int64)
            pos += 1
            if evex and (match.disp_scale > 0) {
                let mutable scale = match.disp_scale
                if (evex_b != 0) and (match.bcst_scale > 0) {
                    scale = match.bcst_scale
                }
                disp *= (scale as int64)
            }
        }
        mem.disp = disp
        if have_sib {
            let mutable scale_1 = sib >> 6
            let mutable index_1 = (sib >> 3) & 7
            let mutable base = sib & 7
            if vex_x == 0 {
                index_1 |= 8
            }
            if vex_b == 0 {
                base |= 8
            }
            mem.scale = 1 << (scale_1 as uint)
            if index_1 != 4 {
                mem.index = base_reg_for_bits(addr_mode) + (index_1 as Reg)
            }
            if ((base & 7) != 5) or (mod_1 != 0) {
                mem.base = base_reg_for_bits(addr_mode) + (base as Reg)
            }
        } else {
            if vex_b == 0 {
                rm |= 8
            }
            if mod_1 != 3 {
                if (mod_1 == 0) and ((rm & 7) == 5) {
                    if mode == 64 {
                        mem.base = RIP
                    }
                } else {
                    mem.base = base_reg_for_bits(addr_mode) + (rm as Reg)
                }
            }
        }
    }
    for (i_1, arg_type) in match.args {
        if arg_type == ARG_NONE {
            continue
        }
        let mutable arg: Arg = nil
        when arg_type is {
            ARG_IMM8 => {
                if pos >= src.length() {
                    return (inst, errors::new("truncated"))
                }
                arg = (src[pos] as Imm)
                pos += 1
            }
            ARG_IMM8U => {
                if pos >= src.length() {
                    return (inst, errors::new("truncated"))
                }
                arg = (src[pos] as Imm)
                pos += 1
            }
            ARG_XMM_SE | ARG_YMM_SE => {
                if pos >= src.length() {
                    return (inst, errors::new("truncated"))
                }
                let mutable idx = (src[pos] >> 4) & 0xF
                if arg_type == ARG_XMM_SE {
                    arg = X0 + (idx as Reg)
                } else {
                    arg = Y0 + (idx as Reg)
                }
                pos += 1
            }
            ARG_GPR_R | ARG_GPR32_R | ARG_GPR64_R => {
                let mutable idx_1 = reg_1
                if vex_r == 0 {
                    idx_1 |= 8
                }
                let mutable base_1 = base_reg_for_bits(mode)
                if arg_type == ARG_GPR32_R {
                    base_1 = EAX
                } else if arg_type == ARG_GPR64_R {
                    base_1 = RAX
                }
                arg = base_1 + (idx_1 as Reg)
            }
            ARG_GPR_N | ARG_GPR32_N | ARG_GPR64_N => {
                let mutable idx_2 = ~vvvv & 15
                let mutable base_2 = base_reg_for_bits(mode)
                if arg_type == ARG_GPR32_N {
                    base_2 = EAX
                } else if arg_type == ARG_GPR64_N {
                    base_2 = RAX
                } else if vex_w == 1 {
                    base_2 = RAX
                }
                arg = base_2 + (idx_2 as Reg)
            }
            ARG_GPR_B | ARG_GPR32_B | ARG_GPR64_B => {
                let mutable idx_3 = rm
                if vex_b == 0 {
                    idx_3 |= 8
                }
                let mutable base_3 = base_reg_for_bits(mode)
                if arg_type == ARG_GPR32_B {
                    base_3 = EAX
                } else if arg_type == ARG_GPR64_B {
                    base_3 = RAX
                }
                arg = base_3 + (idx_3 as Reg)
            }
            ARG_XMM_R | ARG_XMM_EVEX_R => {
                let mutable idx_4 = reg_1
                if vex_r == 0 {
                    idx_4 |= 8
                }
                if evex and (evex_r_prime == 0) {
                    idx_4 |= 16
                }
                arg = X0 + (idx_4 as Reg)
            }
            ARG_XMM_B | ARG_XMM_EVEX_B => {
                let mutable idx_5 = rm
                if vex_b == 0 {
                    idx_5 |= 8
                }
                if evex and (vex_x == 0) {
                    idx_5 |= 16
                }
                arg = X0 + (idx_5 as Reg)
            }
            ARG_XMM_N | ARG_XMM_EVEX_N => {
                let mutable idx_6 = 15 - vvvv
                if evex and (evex_v_prime == 0) {
                    idx_6 |= 16
                }
                arg = X0 + (idx_6 as Reg)
            }
            ARG_YMM_R | ARG_YMM_EVEX_R => {
                let mutable idx_7 = reg_1
                if vex_r == 0 {
                    idx_7 |= 8
                }
                if evex and (evex_r_prime == 0) {
                    idx_7 |= 16
                }
                arg = Y0 + (idx_7 as Reg)
            }
            ARG_YMM_B | ARG_YMM_EVEX_B => {
                let mutable idx_8 = rm
                if vex_b == 0 {
                    idx_8 |= 8
                }
                if evex and (vex_x == 0) {
                    idx_8 |= 16
                }
                arg = Y0 + (idx_8 as Reg)
            }
            ARG_YMM_N | ARG_YMM_EVEX_N => {
                let mutable idx_9 = 15 - vvvv
                if evex and (evex_v_prime == 0) {
                    idx_9 |= 16
                }
                arg = Y0 + (idx_9 as Reg)
            }
            ARG_ZMM_R => {
                let mutable vl = vex_l
                if evex and (evex_b != 0) and (match.ismem == 0) {
                    vl = 2
                }
                let mutable idx_10 = reg_1
                if vex_r == 0 {
                    idx_10 |= 8
                }
                if evex_r_prime == 0 {
                    idx_10 |= 16
                }
                if vl == 0 {
                    arg = X0 + (idx_10 as Reg)
                } else if vl == 1 {
                    arg = Y0 + (idx_10 as Reg)
                } else {
                    arg = Z0 + (idx_10 as Reg)
                }
            }
            ARG_ZMM_B => {
                let mutable vl_1 = vex_l
                if evex and (evex_b != 0) and (match.ismem == 0) {
                    vl_1 = 2
                }
                if match.ismem != 0 {
                    arg = mem
                } else {
                    let mutable idx_11 = rm
                    if vex_b == 0 {
                        idx_11 |= 8
                    }
                    if vex_x == 0 {
                        idx_11 |= 16
                    }
                    if vl_1 == 0 {
                        arg = X0 + (idx_11 as Reg)
                    } else if vl_1 == 1 {
                        arg = Y0 + (idx_11 as Reg)
                    } else {
                        arg = Z0 + (idx_11 as Reg)
                    }
                }
            }
            ARG_ZMM_N => {
                let mutable vl_2 = vex_l
                if evex and (evex_b != 0) and (match.ismem == 0) {
                    vl_2 = 2
                }
                let mutable idx_12 = 15 - vvvv
                if evex_v_prime == 0 {
                    idx_12 |= 16
                }
                if vl_2 == 0 {
                    arg = X0 + (idx_12 as Reg)
                } else if vl_2 == 1 {
                    arg = Y0 + (idx_12 as Reg)
                } else {
                    arg = Z0 + (idx_12 as Reg)
                }
            }
            ARG_K_R => {
                arg = K0 + ((reg_1 & 7) as Reg)
            }
            ARG_K_B => {
                arg = K0 + ((rm & 7) as Reg)
            }
            ARG_K_N => {
                arg = K0 + (((15 - vvvv) & 7) as Reg)
            }
            ARG_KMASK => {
                if evex_aaa != 0 {
                    arg = K0 + (evex_aaa as Reg)
                }
            }
            ARG_KNOT0 => {
                if evex_aaa == 0 {
                    return (inst, errors::new("k0 mask not allowed"))
                }
                arg = K0 + (evex_aaa as Reg)
            }
            ARG_M => {
                arg = mem
            }
        }
        if arg != nil {
            inst.args[i_1] = arg
        }
    }
    let mutable n = 0
    for i_2 in 0..<inst.args.length() {
        if inst.args[i_2] != nil {
            if n != i_2 {
                inst.args[n] = inst.args[i_2]
                inst.args[i_2] = nil
            }
            n += 1
        }
    }
    inst.mem_bytes = (match.mem_bytes as integer)
    if (inst.mem_bytes == 0) and (match.ismem != 0) and (match.disp_scale != 0) {
        inst.mem_bytes = (match.disp_scale as integer)
    }
    if evex {
        inst.zeroing = evex_z != 0
        if evex_b != 0 {
            if match.bcst_scale > 0 {
                inst.broadcast = true
                inst.mem_bytes = (match.bcst_scale as integer)
            } else if match.ismem == 0 {
                inst.sae = true
                inst.rounding = (vex_l as int8)
            }
        }
    }
    inst.len = pos
    if match.vsib and have_sib {
        fix_vsib(&inst, vex_l, evex, evex_v_prime, vex_x, sib)
    }
    return (inst, nil)
}

// fixVSIB calculates the correct vector register size based on data and index element sizes.
function fix_vsib(mutable inst: &Inst, vex_l: uint8, evex: boolean, evex_v_prime: uint8, vex_x: uint8, sib: uint8) {
    let mutable index_elem_bits: integer = 0
    let mutable data_elem_bits: integer = 0
    when inst.op is {
        VPGATHERDD | VGATHERDPS | VPSCATTERDD | VSCATTERDPS => {
            index_elem_bits = 32
            data_elem_bits = 32
        }
        VPGATHERDQ | VGATHERDPD | VPSCATTERDQ | VSCATTERDPD => {
            index_elem_bits = 32
            data_elem_bits = 64
        }
        VPGATHERQD | VGATHERQPS | VPSCATTERQD | VSCATTERQPS => {
            index_elem_bits = 64
            data_elem_bits = 32
        }
        VPGATHERQQ | VGATHERQPD | VPSCATTERQQ | VSCATTERQPD => {
            index_elem_bits = 64
            data_elem_bits = 64
        }
        VGATHERPF0_DPS | VGATHERPF1_DPS | VSCATTERPF0_DPS | VSCATTERPF1_DPS => {
            index_elem_bits = 32
            data_elem_bits = 32
        }
        VGATHERPF0_DPD | VGATHERPF1_DPD | VSCATTERPF0_DPD | VSCATTERPF1_DPD => {
            index_elem_bits = 32
            data_elem_bits = 64
        }
        VGATHERPF0_QPS | VGATHERPF1_QPS | VSCATTERPF0_QPS | VSCATTERPF1_QPS => {
            index_elem_bits = 64
            data_elem_bits = 32
        }
        VGATHERPF0_QPD | VGATHERPF1_QPD | VSCATTERPF0_QPD | VSCATTERPF1_QPD => {
            index_elem_bits = 64
            data_elem_bits = 64
        }
        _ => {
            return
        }
    }
    let max_bits = 128 << vex_l
    let mutable dest_bits: integer = 0
    let mutable index_vector_bits: integer = 0
    if index_elem_bits > data_elem_bits {
        index_vector_bits = max_bits
        let num_elements = index_vector_bits / index_elem_bits
        dest_bits = num_elements * data_elem_bits
    } else if data_elem_bits > index_elem_bits {
        dest_bits = max_bits
        let num_elements_1 = dest_bits / data_elem_bits
        index_vector_bits = num_elements_1 * index_elem_bits
    } else {
        index_vector_bits = max_bits
        dest_bits = max_bits
    }
    inst.mem_bytes = dest_bits / 8
    if index_vector_bits < 128 {
        index_vector_bits = 128
    }
    let mutable base_reg_1: Reg = 0
    when index_vector_bits is {
        128 => {
            base_reg_1 = X0
        }
        256 => {
            base_reg_1 = Y0
        }
        512 => {
            base_reg_1 = Z0
        }
        _ => {
            base_reg_1 = X0
        }
    }
    for (i, arg) in inst.args {
        {
            let (mutable mem, ok) = try_as<Mem>(arg)
            if ok {
                let mutable idx = (sib >> 3) & 7
                if vex_x == 0 {
                    idx |= 8
                }
                if evex and (evex_v_prime == 0) {
                    idx |= 16
                }
                mem.index = base_reg_1 + (idx as Reg)
                inst.args[i] = mem
                break
            }
        }
    }
}

// argType defines how to decode an argument.
// It corresponds to the arg type notation in XED.
type ArgType = uint8

const ARG_NONE: ArgType = 0
const ARG_IMM8: ArgType = 1
const ARG_IMM8U: ArgType = 2
const ARG_IMM16: ArgType = 3
const ARG_IMM32: ArgType = 4
const ARG_IMM64: ArgType = 5
// GPRs
const ARG_GPR_R: ArgType = 6
const ARG_GPR_B: ArgType = 7
const ARG_GPR_N: ArgType = 8
const ARG_GPR32_R: ArgType = 9
const ARG_GPR32_B: ArgType = 10
const ARG_GPR32_N: ArgType = 11
const ARG_GPR64_R: ArgType = 12
const ARG_GPR64_B: ArgType = 13
const ARG_GPR64_N: ArgType = 14
// XMM
const ARG_XMM_R: ArgType = 15
const ARG_XMM_B: ArgType = 16
const ARG_XMM_N: ArgType = 17
const ARG_XMM_EVEX_R: ArgType = 18
const ARG_XMM_EVEX_B: ArgType = 19
const ARG_XMM_EVEX_N: ArgType = 20
const ARG_XMM_SE: ArgType = 21
// YMM
const ARG_YMM_R: ArgType = 22
const ARG_YMM_B: ArgType = 23
const ARG_YMM_N: ArgType = 24
const ARG_YMM_EVEX_R: ArgType = 25
const ARG_YMM_EVEX_B: ArgType = 26
const ARG_YMM_EVEX_N: ArgType = 27
const ARG_YMM_SE: ArgType = 28
// ZMM
const ARG_ZMM_R: ArgType = 29
const ARG_ZMM_B: ArgType = 30
const ARG_ZMM_N: ArgType = 31
// Mask
const ARG_K_R: ArgType = 32
const ARG_K_B: ArgType = 33
const ARG_K_N: ArgType = 34
const ARG_M: ArgType = 35
const ARG_KNOT0: ArgType = 36
const ARG_KMASK: ArgType = 37

// hasRC returns true if the instruction supports static rounding control in AVX-512.
function has_rc(op: Op) -> boolean {
    when op is {
        VADDPD | VADDPS | VADDSD | VADDSS | VSUBPD | VSUBPS | VSUBSD | VSUBSS | VMULPD | VMULPS | VMULSD | VMULSS | VDIVPD | VDIVPS | VDIVSD | VDIVSS | VSQRTPD | VSQRTPS | VSQRTSD | VSQRTSS | VSCALEFPD | VSCALEFPS | VSCALEFSD | VSCALEFSS | VFMADD132_PD | VFMADD132_PS | VFMADD132_SD | VFMADD132_SS | VFMADD213_PD | VFMADD213_PS | VFMADD213_SD | VFMADD213_SS | VFMADD231_PD | VFMADD231_PS | VFMADD231_SD | VFMADD231_SS | VFMSUB132_PD | VFMSUB132_PS | VFMSUB132_SD | VFMSUB132_SS | VFMSUB213_PD | VFMSUB213_PS | VFMSUB213_SD | VFMSUB213_SS | VFMSUB231_PD | VFMSUB231_PS | VFMSUB231_SD | VFMSUB231_SS | VFNMADD132_PD | VFNMADD132_PS | VFNMADD132_SD | VFNMADD132_SS | VFNMADD213_PD | VFNMADD213_PS | VFNMADD213_SD | VFNMADD213_SS | VFNMADD231_PD | VFNMADD231_PS | VFNMADD231_SD | VFNMADD231_SS | VFNMSUB132_PD | VFNMSUB132_PS | VFNMSUB132_SD | VFNMSUB132_SS | VFNMSUB213_PD | VFNMSUB213_PS | VFNMSUB213_SD | VFNMSUB213_SS | VFNMSUB231_PD | VFNMSUB231_PS | VFNMSUB231_SD | VFNMSUB231_SS | VFMADDSUB132_PD | VFMADDSUB132_PS | VFMADDSUB213_PD | VFMADDSUB213_PS | VFMADDSUB231_PD | VFMADDSUB231_PS | VFMSUBADD132_PD | VFMSUBADD132_PS | VFMSUBADD213_PD | VFMSUBADD213_PS | VFMSUBADD231_PD | VFMSUBADD231_PS | VCVTPS2_DQ | VCVTPD2_DQ | VCVTPS2_UDQ | VCVTPD2_UDQ | VCVTPS2_QQ | VCVTPD2_QQ | VCVTPS2_UQQ | VCVTPD2_UQQ | VCVTUDQ2_PS | VCVTUDQ2_PD | VCVTQQ2_PS | VCVTQQ2_PD | VCVTUQQ2_PS | VCVTUQQ2_PD | VCVTDQ2_PS | VCVTDQ2_PD | VCVTPS2_PD | VCVTPD2_PS | VCVTSS2_SD | VCVTSD2_SS | VCVTUSI2_SS | VCVTUSI2_SD | VCVTSI2_SS | VCVTSI2_SD | VCVTSS2_USI | VCVTSD2_USI | VCVTSS2_SI | VCVTSD2_SI | VPERMT2_PD | VPERMT2_PS | VPERMI2_PD | VPERMI2_PS => {
            return true
        }
    }
    return false
}
