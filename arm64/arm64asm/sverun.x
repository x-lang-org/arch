// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// This file is the SVE decoder's runtime: the part of it that is written by hand.
//
// An SVE instruction is decoded by walking sveForms, a table of encodings, and
// turning each operand of the first form that matches into an Arg with the
// operand's descriptor. Everything that is specific to one instruction is data
// in the tables declared in sve_gen.go; this file has one case per descriptor
// knob and one case per operand kind, so it does not grow with the number of
// instructions.
//
// The tables are the contract between this runtime and whatever produces them,
// and their declarations say what each one holds.
//
// A word is declined, not guessed at, when any operand of a form fails to
// resolve: a field outside its range, a value with no row in its table, or a
// register number the file does not have. Declining lets a later, less
// specific form claim the word, and otherwise leaves the word undecodable.

module arm64asm

import fmt
import strconv
import strings

// sveField is one contiguous piece of an encoded value.
struct SveField {
    lo: integer,
    width: integer,
}

// sveRow is one value-table row. Don't-care bits in the ARM table become mask
// zeros, so a row matches when the gathered field value & mask == value.
struct SveRow {
    mask: uint32,
    value: uint32,
    sym: uint16,
}

// role says what an element contributes to its operand.
type Role = uint8

const ROLE_SKIP: Role = 0
const ROLE_REG: Role = 1
const ROLE_ARNG: Role = 2
const ROLE_QUAL: Role = 3
const ROLE_INDEX: Role = 4
const ROLE_IMM: Role = 5
const ROLE_OFF: Role = 6
const ROLE_MOD: Role = 7
const ROLE_AMOUNT: Role = 8
const ROLE_VL: Role = 9
const ROLE_PRFOP: Role = 10

// regfile is the register file a roleReg descriptor names.
type Regfile = uint8

const RF_NONE: Regfile = 0
const RF_Z: Regfile = 1
const RF_P: Regfile = 2
const RF_PN: Regfile = 3
const RF_R32: Regfile = 4
const RF_R64: Regfile = 5
const RF_RAUTO: Regfile = 6
const RF_V: Regfile = 7

// sveDesc is the descriptor of one part of an operand. Its knobs are the facts
// that ARM's operand descriptions state about a field: which bits make it up
// (fields, low part first), whether it is signed, its range, a stride and bias
// applied to the raw value, a modulus, the register file it names, whether
// register 31 is the stack pointer, an optional "LSL #8" alternative, and a
// table that maps field values to symbols. The remaining fields cover the
// readings that the description gives in prose: an 8-bit floating-point
// immediate, a value relative to the element size, a logical immediate, an
// explicit SIMD&FP register width, and a value that is a constant minus the
// field.
struct SveDesc {
    role: Role,
    fields: [SveField],
    signed: boolean,
    has_range: boolean,
    min: int64,
    max: int64,
    stride: int64,
    bias: int64,
    modulo: int64,
    regfile: Regfile,
    sp: boolean,
    alt_bit: integer,
    alt_shift: uint,
    fixed: int16,
    table: [SveRow],
    fp8: boolean,
    tsz: TszMode,
    bitmask: boolean,
    vwidth: int64,
    invert: int64,
}

// tszMode names the three families whose value is stated relative to the element
// size. ARM spells each one out in prose ("the number of bits per element", "one
// less than the number of elements in 128 bits") and names the field composite
// that carries it, so the only thing the decoder has to supply is the size.
type TszMode = uint8

const TSZ_NONE: TszMode = 0
const TSZ_INDEX: TszMode = 1
const TSZ_SHIFT_R: TszMode = 2
const TSZ_SHIFT_L: TszMode = 3

// sveOpBase is the Op of the first SVE mnemonic. It sits above every Op that
// tables.go defines, so Op.String reaches the SVE names only for an Op that the
// stock table does not know.
const SVE_OP_BASE: Op = 512

// sveReject, if non-nil, reports that the architecture declares w an invalid
// instance of a form even though the form's mask, value and descriptors accept
// it. It is called for the forms whose reject field is not zero, with that
// field, which names the constraint. Decode then declines w, without trying the
// later forms. It is a hook so that a set of such constraints can be added
// without changing the runtime.
let mutable sve_reject: (class: integer, w: uint32) -> boolean

// operand kinds. One rendering case each; nothing per instruction.
type Kind = uint8

const K_ARNG: Kind = 0
const K_REG: Kind = 1
const K_PRED_QUAL: Kind = 2
const K_IMM: Kind = 3
const K_ARNG_IDX: Kind = 4
const K_REG_IDX: Kind = 5
const K_LIST: Kind = 6
const K_LIST_RANGE: Kind = 7
const K_SPECIAL: Kind = 8
const K_MEM_OFF: Kind = 9
const K_MEM_MUL_VL: Kind = 10
const K_MEM_VEC_BASE: Kind = 11
const K_MEM_EXT: Kind = 12
const K_MEM_VEC_INDEX: Kind = 13

struct SveArg {
    kind: Kind,
    descs: [uint16],
}

struct SveForm {
    mask: uint32,
    value: uint32,
    op: uint16,
    args: uint16,
    gpr: int16,
    reject: uint16,
}

function (d: &SveDesc).total_width() -> integer {
    let mutable n = 0
    for f in d.fields {
        n += f.width
    }
    return n
}

// gather assembles the descriptor's pieces into one value, low piece first.
function (d: &SveDesc).gather(w: uint32) -> uint32 {
    let mutable n: uint32 = 0
    let mutable sh = (0 as uint)
    for f in d.fields {
        n |= ((w >> (f.lo as uint)) & ((1 << (f.width as uint)) - 1)) << sh
        sh += (f.width as uint)
    }
    return n
}

// value applies the descriptor's arithmetic in the encoder's inverse order:
// sign, then stride and bias, then modulo, then the LSL #8 alternative, then the
// range check. Out of range is a decode failure, not a clamped answer.
function (d: &SveDesc).value(w: uint32) -> (int64, boolean) {
    let mutable n = (d.gather(w) as int64)
    if d.signed {
        {
            let tw = d.total_width()
            if (n & (1 << ((tw - 1) as uint))) != 0 {
                n -= 1 << (tw as uint)
            }
        }
    }
    let mutable stride = d.stride
    if stride == 0 {
        stride = 1
    }
    if d.invert != 0 {
        let mutable v = d.invert - n
        if d.has_range and ((v < d.min) or (v > d.max)) {
            return (0, false)
        }
        return (v, true)
    }
    let mutable v_1 = (n * stride) + d.bias
    if d.modulo > 0 {
        v_1 = ((v_1 % d.modulo) + d.modulo) % d.modulo
    }
    if d.has_range and ((v_1 < d.min) or (v_1 > d.max)) {
        return (0, false)
    }
    if (d.alt_bit > 0) and ((w & (1 << (d.alt_bit as uint))) != 0) {
        v_1 <<= d.alt_shift
    }
    return (v_1, true)
}

// esizeValue applies the three element-size-relative readings.
//
// The element size comes from the form's own arrangement, which a value table
// already decodes, so the readings need no data of their own. Decoding is easier
// here than encoding, where an operand's encoder is handed that operand's value
// and cannot see the element size; a decoder holds the whole word.
function (d: &SveDesc).esize_value(w: uint32, esize: int64) -> (int64, boolean) {
    if esize == 0 {
        return (0, false)
    }
    let n = (d.gather(w) as int64)
    when d.tsz is {
        TSZ_INDEX => {
            let mutable sh = (0 as uint)
            {
                let mutable e = esize / 8
                while e > 1 {
                    sh += 1
                    e >>= 1
                }
            }
            return (n >> (sh + 1), true)
        }
        TSZ_SHIFT_R => {
            let v = (2 * esize) - n
            if (v < 1) or (v > esize) {
                return (0, false)
            }
            return (v, true)
        }
        TSZ_SHIFT_L => {
            let v_1 = n - esize
            if (v_1 < 0) or (v_1 >= esize) {
                return (0, false)
            }
            return (v_1, true)
        }
    }
    return (0, false)
}

// decodeBitMasks is ASL's DecodeBitMasks for the imm13 logical immediate of AND,
// ORR, EOR and DUPM. It returns one lane of the mask, or false for a reserved
// encoding.
function decode_bit_masks(imm13: uint32) -> (uint64, boolean) {
    let n = (imm13 >> 12) & 1
    let immr = (imm13 >> 6) & 0x3f
    let imms = imm13 & 0x3f
    let mutable length = -1
    if n == 1 {
        length = 6
    } else {
        {
            let mutable i = 5
            while i >= 0 {
                if ((imms >> (i as uint)) & 1) == 0 {
                    length = i
                    break
                }
                i -= 1
            }
        }
    }
    if length < 1 {
        return (0, false)
    }
    let mutable esize = (1 as uint) << (length as uint)
    let lv = (esize as uint32) - 1
    if (imms & lv) == lv {
        return (0, false)
    }
    let sb = imms & lv
    let r = ((immr & lv) as uint)
    let mutable mask = ~(0 as uint64)
    if esize < 64 {
        mask = (1 << esize) - 1
    }
    let welem = ((1 as uint64) << ((sb + 1) as uint)) - 1
    let mutable rot = welem >> r
    if r != 0 {
        rot |= welem << (esize - r)
    }
    rot &= mask
    while esize < 8 {
        rot |= rot << esize
        esize *= 2
    }
    return (rot, true)
}

// symbol resolves a value-table-bearing descriptor to the spelling ARM's own
// table names. A field value with no row is a decode failure: tables omit the
// RESERVED rows, so a missing row means the encoding is not architecturally
// valid and declining is the right answer.
function (d: &SveDesc).symbol(w: uint32) -> (string, boolean) {
    if d.fixed >= 0 {
        return (sve_syms[d.fixed], true)
    }
    let f = d.gather(w)
    for r in d.table {
        if (f & r.mask) == r.value {
            return (sve_syms[r.sym], true)
        }
    }
    return ("", false)
}

// reg builds the register the descriptor names.
function (d: &SveDesc).reg(w: uint32, esize: int64, gpr_width: int64) -> (Reg, boolean) {
    let (v, ok) = d.value(w)
    if not ok or (v < 0) {
        return (0, false)
    }
    when d.regfile is {
        RF_RAUTO => {
            if v > 31 {
                return (0, false)
            }
            if (gpr_width == 64) or ((gpr_width == 0) and (esize == 64)) {
                return (X0 + (v as Reg), true)
            }
            return (W0 + (v as Reg), true)
        }
        RF_Z => {
            if v > 31 {
                return (0, false)
            }
            return (Z0 + (v as Reg), true)
        }
        RF_P => {
            if v > 15 {
                return (0, false)
            }
            return (P0 + (v as Reg), true)
        }
        RF_PN => {
            if v > 15 {
                return (0, false)
            }
            return (PN0 + (v as Reg), true)
        }
        RF_V => {
            if v > 31 {
                return (0, false)
            }
            let mutable width = esize
            if d.vwidth != 0 {
                width = d.vwidth
            }
            when width is {
                8 => {
                    return (B0 + (v as Reg), true)
                }
                16 => {
                    return (H0 + (v as Reg), true)
                }
                32 => {
                    return (S0 + (v as Reg), true)
                }
                64 => {
                    return (D0 + (v as Reg), true)
                }
                128 => {
                    return (Q0 + (v as Reg), true)
                }
            }
            return (V0 + (v as Reg), true)
        }
        RF_R32 => {
            if v > 31 {
                return (0, false)
            }
            return (W0 + (v as Reg), true)
        }
        RF_R64 => {
            if v > 31 {
                return (0, false)
            }
            return (X0 + (v as Reg), true)
        }
    }
    return (0, false)
}

// sveArrangement returns the arrangement that s spells: an element size, a
// predication qualifier, or one of the four NEON arrangements that SVE forms
// name.
function sve_arrangement(s: string) -> (Arrangement, boolean) {
    when s is {
        "B" => {
            return (ARRANGEMENT_B, true)
        }
        "H" => {
            return (ARRANGEMENT_H, true)
        }
        "S" => {
            return (ARRANGEMENT_S, true)
        }
        "D" => {
            return (ARRANGEMENT_D, true)
        }
        "Q" => {
            return (ARRANGEMENT_Q, true)
        }
        "M" => {
            return (ARRANGEMENT_M, true)
        }
        "Z" => {
            return (ARRANGEMENT_Z, true)
        }
        "16B" => {
            return (ARRANGEMENT16_B, true)
        }
        "8H" => {
            return (ARRANGEMENT8_H, true)
        }
        "4S" => {
            return (ARRANGEMENT4_S, true)
        }
        "2D" => {
            return (ARRANGEMENT2_D, true)
        }
    }
    return (0, false)
}

function sve_ext_shift(s: string) -> (ExtShift, boolean) {
    when s is {
        "LSL" => {
            return (LSL_1, true)
        }
        "UXTW" => {
            return (UXTW, true)
        }
        "SXTW" => {
            return (SXTW_1, true)
        }
        "[absent]" => {
            return ((0 as ExtShift), true)
        }
    }
    return (0, false)
}

// sveParts is the resolved content of one operand.
struct SveParts {
    regs: [Reg],
    arrs: [Arrangement],
    arng: Arrangement,
    qual: Arrangement,
    num: int64,
    has_n: boolean,
    sym: string,
    mod: ExtShift,
    amt: uint8,
    prf: uint8,
    has_p: boolean,
    fp: Imm_fp,
    has_fp: boolean,
    unsigned: boolean,
    sp: boolean,
}

// sveResolve reads an operand's descriptors. It fails rather than guessing:
// every descriptor must resolve, because a descriptor that cannot be read means
// the word is not a valid instance of this form.
function sve_resolve(a: &SveArg, w: uint32, esize: int64, gpr_width: int64) -> (SveParts, boolean) {
    let mutable p: SveParts = SveParts {}
    for di in a.descs {
        let d = &sve_descs[di]
        when d.role is {
            ROLE_REG => {
                let (r, mutable ok) = d.reg(w, esize, gpr_width)
                if not ok {
                    return (p, false)
                }
                p.regs = p.regs.appending(r)
                p.sp = p.sp or d.sp
            }
            ROLE_ARNG => {
                let (s, mutable ok_1) = d.symbol(w)
                if not ok_1 {
                    return (p, false)
                }
                let (arr, _tmp) = sve_arrangement(s)
                ok_1 = _tmp
                if not ok_1 {
                    return (p, false)
                }
                p.arng = arr
                p.arrs = p.arrs.appending(arr)
            }
            ROLE_QUAL => {
                let (s_1, mutable ok_2) = d.symbol(w)
                if not ok_2 {
                    return (p, false)
                }
                let (q, _tmp_1) = sve_arrangement(s_1)
                ok_2 = _tmp_1
                if not ok_2 {
                    return (p, false)
                }
                p.qual = q
            }
            ROLE_MOD => {
                let (s_2, mutable ok_3) = d.symbol(w)
                if not ok_3 {
                    return (p, false)
                }
                let (m, _tmp_2) = sve_ext_shift(s_2)
                ok_3 = _tmp_2
                if not ok_3 {
                    return (p, false)
                }
                p.mod = m
            }
            ROLE_AMOUNT => {
                let (s_3, mutable ok_4) = d.symbol(w)
                if not ok_4 {
                    return (p, false)
                }
                if s_3 == "[absent]" {
                    break
                }
                let n: integer = 0
                {
                    let (_, err) = fmt::sscanf(s_3, "#%d", &n)
                    if err != nil {
                        return (p, false)
                    }
                }
                p.amt = (n as uint8)
            }
            ROLE_VL => {
                let (s_4, mutable ok_5) = d.symbol(w)
                if not ok_5 {
                    return (p, false)
                }
                p.sym = s_4
            }
            ROLE_PRFOP => {
                (p.prf, p.has_p) = ((d.gather(w) as uint8), true)
                {
                    let (s_5, mutable ok_6) = d.symbol(w)
                    if ok_6 and (s_5 == "#uimm4") {
                        p.has_p = false
                        (p.num, p.has_n) = ((d.gather(w) as int64), true)
                    }
                }
            }
            ROLE_INDEX | ROLE_IMM | ROLE_OFF => {
                if d.tsz != TSZ_NONE {
                    let (v, mutable ok_7) = d.esize_value(w, esize)
                    if not ok_7 {
                        return (p, false)
                    }
                    (p.num, p.has_n) = (v, true)
                    break
                }
                if d.bitmask {
                    let (v_1, mutable ok_8) = decode_bit_masks(d.gather(w))
                    if not ok_8 {
                        return (p, false)
                    }
                    (p.num, p.has_n, p.unsigned) = ((v_1 as int64), true, true)
                    break
                }
                if d.fp8 {
                    let f = d.gather(w)
                    let mutable exp = (1 - ((f >> 6) & 1)) << 2
                    exp += (f >> 4) & 3
                    p.fp = Imm_fp { s: (((f >> 7) & 1) as uint8), exp: (exp as int8) - 3, pre: ((f & 15) as uint8) }
                    p.has_fp = true
                    break
                }
                if (d.table.length() > 0) or (d.fixed >= 0) {
                    let (s_6, mutable ok_9) = d.symbol(w)
                    if not ok_9 {
                        return (p, false)
                    }
                    p.sym = s_6
                    break
                }
                let (v_2, mutable ok_10) = d.value(w)
                if not ok_10 {
                    return (p, false)
                }
                (p.num, p.has_n) = (v_2, true)
            }
            _ => {
                return (p, false)
            }
        }
    }
    return (p, true)
}

// sveBuild turns one resolved operand into an Arg.
function sve_build(a: &SveArg, w: uint32, esize: int64, gpr_width: int64) -> (Arg, boolean) {
    let (p, ok) = sve_resolve(a, w, esize, gpr_width)
    if not ok {
        return (nil, false)
    }
    when a.kind is {
        K_ARNG => {
            if (p.regs.length() != 1) or (p.arng == 0) {
                return (nil, false)
            }
            return (RegisterWithArrangement { r: as_vector(p.regs[0]), a: p.arng, cnt: 0 }, true)
        }
        K_REG => {
            if p.regs.length() != 1 {
                return (nil, false)
            }
            if p.sp {
                return ((p.regs[0] as RegSP), true)
            }
            return (p.regs[0], true)
        }
        K_PRED_QUAL => {
            if (p.regs.length() != 1) or (p.qual == 0) {
                return (nil, false)
            }
            return (RegisterWithArrangement { r: p.regs[0], a: p.qual, cnt: 0 }, true)
        }
        K_IMM => {
            if p.has_fp {
                return (p.fp, true)
            }
            if p.sym != "" {
                return sve_imm_sym(p.sym)
            }
            if not p.has_n {
                return (nil, false)
            }
            if p.unsigned {
                return (Imm64 { imm: (p.num as uint64), decimal: false }, true)
            }
            if p.num < 0 {
                return ((p.num as ImmSigned), true)
            }
            return (Imm64 { imm: (p.num as uint64), decimal: true }, true)
        }
        K_ARNG_IDX => {
            if (p.regs.length() != 1) or (p.arng == 0) or not p.has_n {
                return (nil, false)
            }
            return (RegisterWithArrangementAndIndex { r: as_vector(p.regs[0]), a: p.arng, index: (p.num as uint8), cnt: 0 }, true)
        }
        K_REG_IDX => {
            if (p.regs.length() != 1) or not p.has_n {
                return (nil, false)
            }
            return (RegisterWithArrangementAndIndex { r: p.regs[0], a: 0, index: (p.num as uint8), cnt: 0 }, true)
        }
        K_LIST | K_LIST_RANGE => {
            if (p.regs.length() == 0) or (p.arng == 0) {
                return (nil, false)
            }
            let size = file_size(p.regs[0])
            let mutable cnt = (((((p.regs[p.regs.length() - 1] as uint16) - (p.regs[0] as uint16)) % size) + 1) as uint8)
            if a.kind == K_LIST_RANGE {
                cnt |= SVE_RANGE_BIT
            }
            return (RegisterWithArrangement { r: as_vector(p.regs[0]), a: p.arng, cnt: cnt }, true)
        }
        K_SPECIAL => {
            if p.has_p {
                return ((((((p.prf >> 3) & 1) << 4) | (p.prf & 7)) as Imm_prfop), true)
            }
            if strings::has_prefix(p.sym, "VLx") {
                if p.sym == "VLx2" {
                    return (V_LX2, true)
                }
                return (V_LX4, true)
            }
            if p.has_n {
                return (Imm64 { imm: (p.num as uint64), decimal: true }, true)
            }
            return (nil, false)
        }
        K_MEM_OFF => {
            if p.regs.length() != 1 {
                return (nil, false)
            }
            return (MemImmediate { base: (p.regs[0] as RegSP), mode: ADDR_OFFSET, imm: (p.num as int32) }, true)
        }
        K_MEM_MUL_VL => {
            if p.regs.length() != 1 {
                return (nil, false)
            }
            return (MemScaledVL { base: (p.regs[0] as RegSP), imm: (p.num as int32) }, true)
        }
        K_MEM_VEC_BASE => {
            if (p.regs.length() != 1) or (p.arng == 0) {
                return (nil, false)
            }
            return (MemVectorBase { base: p.regs[0], arr: p.arng, imm: (p.num as int32) }, true)
        }
        K_MEM_EXT => {
            if p.regs.length() != 2 {
                return (nil, false)
            }
            let mutable mod = p.mod
            if mod == (0 as ExtShift) {
                mod = LSL_1
            }
            return (MemExtend { base: (p.regs[0] as RegSP), index: p.regs[1], extend: mod, amount: p.amt, shift_must_be_zero: false }, true)
        }
        K_MEM_VEC_INDEX => {
            if p.regs.length() != 2 {
                return (nil, false)
            }
            let (mutable ba, mutable ia) = ((0 as Arrangement), (0 as Arrangement))
            if p.arrs.length() == 2 {
                (ba, ia) = (p.arrs[0], p.arrs[1])
            } else if p.arrs.length() == 1 {
                if is_gpr(p.regs[0]) {
                    ia = p.arrs[0]
                } else {
                    ba = p.arrs[0]
                }
            }
            return (MemVectorIndex { base: p.regs[0], base_arr: ba, index: p.regs[1], idx_arr: ia, extend: p.mod, amount: p.amt }, true)
        }
    }
    return (nil, false)
}

function is_gpr(r: Reg) -> boolean {
    return r <= XZR
}

// asVector folds a width-specific SIMD&FP name back to the V file.
//
// ARM names a *scalar* SIMD&FP register by its width -- "clasta d12" -- but names
// the same file "v5.4s" when the operand carries an arrangement, which the SVE
// quadword reductions do (ADDQV, FMAXQV and friends write "v5.4s"). Keeping the
// width there produces "s5.4s", which is nonsense and which both objdump and
// llvm-mc disagree with; the width is already in the arrangement.
function as_vector(r: Reg) -> Reg {
    if (B0 <= r) and (r <= Q31) {
        return V0 + (((r as uint16) & 31) as Reg)
    }
    return r
}

// sveImmSym spells the immediates the ARM tables name: the SVE floating-point
// set {0.0, 0.5, 1.0, 2.0} and the FCMLA/FCADD rotations {0, 90, 180, 270}.
function sve_imm_sym(s: string) -> (Arg, boolean) {
    let t = strings::trim_prefix(s, "#")
    if not strings::contains(t, ".") {
        let (n, err) = strconv::parse_int(t, 10, 64)
        if err != nil {
            return (nil, false)
        }
        return (Imm64 { imm: (n as uint64), decimal: true }, true)
    }
    return sve_fp_imm(t)
}

// sveFPImm is the one place a symbol becomes a number. The whole SVE set is
// {0.0, 0.5, 1.0, 2.0}, and Imm_fp's {sign, exp, pre} triple represents each
// exactly.
function sve_fp_imm(t: string) -> (Arg, boolean) {
    when t is {
        "0.0" => {
            return (SveZeroFP {}, true)
        }
        "0.5" => {
            return (Imm_fp { s: 0, exp: -1, pre: 0 }, true)
        }
        "1.0" => {
            return (Imm_fp { s: 0, exp: 0, pre: 0 }, true)
        }
        "2.0" => {
            return (Imm_fp { s: 0, exp: 1, pre: 0 }, true)
        }
    }
    return (nil, false)
}

// sveZeroFP is the literal #0.0 operand. Imm_fp's representation cannot express
// zero -- its value is always pre/16 * 2^exp, which is never 0 -- and the
// encoding carries no bits for it, so the operand is a constant.
struct SveZeroFP {
}

function (self_recv: SveZeroFP).is_arg() {
}

export function (self_recv: SveZeroFP).string() -> string {
    return "#0.0"
}

// sveDecode decodes w as an SVE instruction. Forms are ordered
// most-specific-mask-first, so the first match whose operands all resolve is the
// right one; a form whose operands do not resolve is not a match, because the
// descriptors' range and table checks are part of the encoding's definition.
function sve_decode(w: uint32) -> (Inst, boolean) {
    {
        let g = w >> 25
        if ((g < 64) and (((sve_gate_lo >> g) & 1) == 0)) or ((g >= 64) and (((sve_gate_hi >> (g - 64)) & 1) == 0)) {
            return (Inst {}, false)
        }
    }
    return sve_scan(w)
}

// sveScan tries the forms in order, most specific mask first.
function sve_scan(w: uint32) -> (Inst, boolean) {
    for i in 0..<sve_forms.length() {
        let f = &sve_forms[i]
        if (w & f.mask) != f.value {
            continue
        }
        if (f.reject != 0) and (sve_reject != nil) and sve_reject((f.reject as integer), w) {
            return (Inst {}, false)
        }
        let esize = sve_e_size(f, w)
        let mutable args: Args = ([Arg; 5])::zero()
        let mutable ok = true
        for (j, ai) in sve_arg_lists[f.args] {
            let (a, good) = sve_build(&sve_args[ai], w, esize, (f.gpr as int64))
            if not good {
                ok = false
                break
            }
            args[j] = a
        }
        if not ok {
            continue
        }
        return (Inst { op: SVE_OP_BASE + (f.op as Op), args: args, enc: w }, true)
    }
    return (Inst {}, false)
}

// sveESize returns the form's element size in bits, read off the arrangements its
// operands decode to.
//
// It takes the *smallest*. A widening shift names two arrangements from the same
// tsz field -- SSHLLB is "<Zd>.<T>, <Zn>.<Tb>, #<const>" with T one step wider
// than Tb -- and ARM's "number of bits per element" means the source, which is
// the narrower. Taking the first instead takes the destination, and the shift
// then falls outside its range and the form declines.
function sve_e_size(f: &SveForm, w: uint32) -> int64 {
    let mutable best: int64 = 0
    for ai in sve_arg_lists[f.args] {
        for di in sve_args[ai].descs {
            let d = &sve_descs[di]
            if d.role != ROLE_ARNG {
                continue
            }
            let (s, ok) = d.symbol(w)
            if not ok {
                continue
            }
            {
                let n = arng_e_size(s)
                if (n != 0) and ((best == 0) or (n < best)) {
                    best = n
                }
            }
        }
    }
    return best
}

// arngESize is the element size an arrangement names. ARM writes the SVE ones as
// a bare letter and the NEON ones with a lane count in front.
function arng_e_size(mutable s: string) -> int64 {
    while (s.length() > 0) and (s[0] >= '0') and (s[0] <= '9') {
        s = s[1..]
    }
    when s is {
        "B" => {
            return 8
        }
        "H" => {
            return 16
        }
        "S" => {
            return 32
        }
        "D" => {
            return 64
        }
        "Q" => {
            return 128
        }
    }
    return 0
}

// sveIsOp reports whether op is one of the generated SVE opcodes.
function sve_is_op(op: Op) -> boolean {
    return (op >= SVE_OP_BASE) and (((op - SVE_OP_BASE) as integer) < sve_op_arm.length())
}

// sveOpString is the added case in Op.String. It returns the ARM manual
// mnemonic, which is arm64asm's convention and what GNUSyntax needs.
function sve_op_string(op: Op) -> string {
    if sve_is_op(op) {
        return sve_op_arm[op - SVE_OP_BASE]
    }
    return ""
}
