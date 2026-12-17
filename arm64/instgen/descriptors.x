// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Operand descriptors. A descriptor says how one element of an instruction's
// operand maps between the bits of the instruction word and a value: which bits,
// whether the value is signed, its range, a stride and a bias, a register file,
// a value table, and a few readings that depend on the element size.
//
// They are derived here, once, from the ARM XML's own description text, which
// is what instgen already keys its encoder functions on. The encoder generator
// and the decoder generator both render them, so the two directions cannot
// disagree about a field.

module main

import fmt
import regexp
import sort
import strconv
import strings
import "golang.org/x/arch/arm64/instgen/xmlspec"

// dRole says what an element contributes to its operand. The runtime switches on
// this, one case per role, not per instruction.
type DRole = integer

const ROLE_SKIP: DRole = 0
const ROLE_REG: DRole = 1
const ROLE_ARNG: DRole = 2
const ROLE_QUAL: DRole = 3
const ROLE_INDEX: DRole = 4
const ROLE_IMM: DRole = 5
const ROLE_OFF: DRole = 6
const ROLE_MOD: DRole = 7
const ROLE_AMOUNT: DRole = 8
const ROLE_VL: DRole = 9
const ROLE_PRFOP: DRole = 10

let role_name = ({DRole: string}) { ROLE_SKIP: "roleSkip", ROLE_REG: "roleReg", ROLE_ARNG: "roleArng", ROLE_QUAL: "roleQual", ROLE_INDEX: "roleIndex", ROLE_IMM: "roleImm", ROLE_OFF: "roleOff", ROLE_MOD: "roleMod", ROLE_AMOUNT: "roleAmount", ROLE_VL: "roleVL", ROLE_PRFOP: "rolePrfop" }

// dRegfile is the register file a roleReg element names.
type DRegfile = integer

const RF_NONE: DRegfile = 0
const RF_Z: DRegfile = 1
const RF_P: DRegfile = 2
const RF_PN: DRegfile = 3
const RF_R32: DRegfile = 4
const RF_R64: DRegfile = 5
const RF_RAUTO: DRegfile = 6
const RF_V: DRegfile = 7

// dField is one contiguous piece of an encoded value.
struct DField {
    export lo: integer `json:"Lo"`,
    export width: integer `json:"Width"`,
}

// dRow is one value-table row. Don't-care bits in the ARM table ("x1", "1x")
// become a mask, so a row matches when field&Mask == Value. Sym indexes the
// generated symbol table.
struct DRow {
    export mask: uint32 `json:"Mask"`,
    export value: uint32 `json:"Value"`,
    export sym: integer `json:"Sym"`,
}

// dDesc is one element's descriptor: which bits, and how the field value maps to
// a spelling. Fixed >= 0 means the element contributes a constant symbol and
// occupies no bits, which is how the encoder's pure checks read in reverse.
struct DDesc {
    export role: DRole `json:"Role"`,
    export fields: [DField] `json:"Fields"`,
    export signed: boolean `json:"Signed"`,
    export has_rng: boolean `json:"HasRng"`,
    export min: int64 `json:"Min"`,
    export max: int64 `json:"Max"`,
    export stride: int64 `json:"Stride"`,
    export bias: int64 `json:"Bias"`,
    export modulo: int64 `json:"Modulo"`,
    export regfile: DRegfile `json:"Regfile"`,
    export sp: boolean `json:"SP"`,
    export alt_bit: integer `json:"AltBit"`,
    export alt_sh: uint `json:"AltSh"`,
    export table: [DRow] `json:"Table"`,
    export fixed: integer `json:"Fixed"`,
    export fp8: boolean `json:"FP8"`,
    export tsz_mode: string `json:"TszMode"`,
    export bitmask: boolean `json:"Bitmask"`,
    export v_width: integer `json:"VWidth"`,
    export invert: int64 `json:"Invert"`,
    export zr: boolean `json:"ZR"`,
}

function (d: &DDesc).width() -> integer {
    let mutable n = 0
    for f in d.fields {
        n += f.width
    }
    return n
}

let re_range = regexp::must_compile("(?m)^(\\w+): \\[(\\d+):(\\d+)\\)$")
let re_composite = regexp::must_compile("\"(\\w+(?::\\w+)+)\"")
let re_one_field = regexp::must_compile("\"(\\w+)\" field")
let re_bits = regexp::must_compile("^[01x]+$")
let re_in_range = regexp::must_compile("in the range (-?\\d+) to (-?\\d+)")
let re_multiple = regexp::must_compile("a multiple of (\\d+)")
let re_times = regexp::must_compile("encoded as \"\\w+\" times (\\d+)")
let re_plus = regexp::must_compile("plus (\\d+)")
let re_ordinal = regexp::must_compile("\\b(first|second|third|fourth)\\b")
let re_pn_range = regexp::must_compile("PN(\\d+)-PN(\\d+)")
let re_z_range = regexp::must_compile("\\bZ(\\d+)-Z(\\d+)\\b")
let re_p_range = regexp::must_compile("\\bP(\\d+)-P(\\d+)\\b")
let re_pn_digits = regexp::must_compile("predicate-as-counter|\\bPN\\d")
// "unsigned immediate" contains "signed immediate" as a substring, so this
// has to be a word-boundary match. A plain substring test makes every
// unsigned 8-bit immediate signed, which turns 255 into -1 and then, through
// the optional LSL #8, 65280 into -256.
let re_signed = regexp::must_compile("\\bsigned immediate\\b")
let re_named_width = regexp::must_compile("\\b(\\d+)-bit name\\b")
let re_check_arng = regexp::must_compile("^Check this is an? ([0-9A-Z]+) arrangement$")
let re_check_mod = regexp::must_compile("^Check this is mod and is (\\w+)$")
let re_check_amt = regexp::must_compile("^Check this is (?:mod )?amount and is #?(\\d+)$")
let re_shift_narrow = regexp::must_compile("is the immediate shift amount, in the range 1 to (\\d+), encoded in the \"imm\\d+\" field")
let re_defaults_xzr = regexp::must_compile(", defaulting to XZR,")

// ranges pulls the machine-readable "bit range mappings:" block instgen appends
// to every description. This block is why the IR is usable as a decoder source
// at all: without it the field would have to be recovered by matching the
// prose's field name against the regdiagram.
function ranges(key: string) -> {string: DField} {
    let mutable out = ({string: DField})::new()
    for m in re_range.find_all_string_submatch(key, -1) {
        let (lo, _) = strconv::atoi(m[2])
        let (hi, _) = strconv::atoi(m[3])
        out[m[1]] = DField { lo: lo, width: hi - lo }
    }
    return out
}

// symtab interns the spellings the value tables name. The strings come straight
// out of the XML, so nothing here is authored per instruction.
struct Symtab {
    idx: {string: integer},
    all: [string],
}

function new_symtab() -> &Symtab {
    return &Symtab { idx: ({string: integer})::new() }
}

function (mutable s: &Symtab).get(v: string) -> integer {
    {
        let (i, ok) = s.idx[v]
        if ok {
            return i
        }
    }
    let i_1 = s.all.length()
    s.idx[v] = i_1
    s.all = s.all.appending(v)
    return i_1
}

// parseTable reads a bits->symbol block. The block carries a header naming the
// fields it is keyed on, so it supplies the field order as well as the rows;
// that matters for the two-field cross products, whose "encoded_in" is
// "(tszh :: tszl)" and whose prose has no quoted composite to parse.
//
// ARM writes the header high-part-first and the row bits in the same order, so
// the key is assembled left to right, shifting by each field's width.
//
// A RESERVED row is dropped rather than recorded: that field value is not
// architecturally valid, and reporting it as a register arrangement would be
// worse than declining. Dropping it is what makes the tables reject such a word.
function parse_table(key: string, rs: {string: DField}, syms: &Symtab) -> ([DField], [DRow], boolean) {
    let lines = strings::split(key, "\n")
    let mutable hdr: [DField] = nil
    for ln in lines {
        let cols = strings::split(ln, "\t")
        if cols.length() < 2 {
            continue
        }
        let mutable fs = ([DField])::with_capacity(cols.length() - 1)
        for c in cols[..<cols.length() - 1] {
            let (f, mutable ok) = header_field(c, rs)
            if not ok {
                fs = nil
                break
            }
            fs = fs.appending(f)
        }
        if fs.length() > 0 {
            hdr = fs
            break
        }
    }
    if hdr.length() == 0 {
        return (nil, nil, false)
    }
    let mutable fields: [DField] = nil
    {
        let mutable i = hdr.length() - 1
        while i >= 0 {
            fields = fields.appending(hdr[i])
            i -= 1
        }
    }
    let mutable rows: [DRow] = nil
    for ln_1 in lines {
        let cols_1 = strings::split(ln_1, "\t")
        if cols_1.length() != (hdr.length() + 1) {
            continue
        }
        let mutable ok_1 = true
        for (i_1, c_1) in cols_1[..<hdr.length()] {
            if not re_bits.match_string(c_1) or (c_1.length() != hdr[i_1].width) {
                ok_1 = false
                break
            }
        }
        if not ok_1 {
            continue
        }
        let sym = strings::trim_space(cols_1[hdr.length()])
        if (sym == "RESERVED") or (sym == "UNDEFINED") {
            continue
        }
        let mutable mask: uint32 = 0
        let mutable val: uint32 = 0
        for (i_2, c_2) in cols_1[..<hdr.length()] {
            let w = hdr[i_2].width
            mask <<= (w as uint)
            val <<= (w as uint)
            {
                let mutable j = 0
                while j < c_2.length() {
                    let bit = (1 as uint32) << ((w - 1 - j) as uint)
                    when c_2[j] is {
                        '0' => {
                            mask |= bit
                        }
                        '1' => {
                            mask |= bit
                            val |= bit
                        }
                    }
                    j += 1
                }
            }
        }
        rows = rows.appending(DRow { mask: mask, value: val, sym: syms.get(sym) })
    }
    if rows.length() == 0 {
        return (nil, nil, false)
    }
    return (fields, rows, true)
}

// headerField resolves one value-table header column to a bit field. ARM writes
// most of them as a bare field name, but some tables are keyed on a *slice* of a
// field -- "size[0]" for the narrowing pairs -- and reading that as the whole
// field makes the table twice as wide as its rows, so it silently stops parsing
// and the operand falls through to being treated as an immediate.
function header_field(c: string, rs: {string: DField}) -> (DField, boolean) {
    {
        let (f, ok) = rs[c]
        if ok {
            return (f, true)
        }
    }
    let m = re_slice.find_string_submatch(c)
    if m == nil {
        return (DField {}, false)
    }
    let (f_1, ok_1) = rs[m[1]]
    if not ok_1 {
        return (DField {}, false)
    }
    let (hi, _) = strconv::atoi(m[2])
    let mutable lo = hi
    if m[3] != "" {
        (lo, _) = strconv::atoi(m[3])
    }
    if (lo > hi) or (hi >= f_1.width) {
        return (DField {}, false)
    }
    return (DField { lo: f_1.lo + lo, width: (hi - lo) + 1 }, true)
}

let re_slice = regexp::must_compile("^(\\w+)\\[(\\d+)(?::(\\d+))?\\]$")

// arngSyms are the arrangements that arm64asm's sveArrangement knows: the
// element sizes, and the NEON arrangements of the quadword reductions.
let arng_syms = ({string: boolean}) { "B": true, "H": true, "S": true, "D": true, "Q": true, "16B": true, "8H": true, "4S": true, "2D": true }

// tableRole says what a value-table-bearing element contributes, from the symbol
// ARM's own asm template names it by.
//
// The symbol is also the gate on whether a table is read at all: the composite
// "#<imm>{, <shift>}" operand carries an "sh -> LSL #0 / LSL #8" block that looks
// like a value table but is the optional-shift knob, and reading it as a table
// silently turns every shifted immediate into a shift specifier.
function table_role(sym: string) -> (DRole, boolean) {
    when strings::trim(sym, "<>") is {
        "T" | "Tb" | "Ta" => {
            return (ROLE_ARNG, true)
        }
        "mod" => {
            return (ROLE_MOD, true)
        }
        "amount" => {
            return (ROLE_AMOUNT, true)
        }
        "vl" => {
            return (ROLE_VL, true)
        }
        "prfop" => {
            return (ROLE_PRFOP, true)
        }
        "ZM" => {
            return (ROLE_QUAL, true)
        }
        "const" => {
            return (ROLE_IMM, true)
        }
    }
    return (ROLE_SKIP, false)
}

// checkDomain validates that every symbol in a table belongs to its role's
// domain. Every domain is closed and small, and a symbol outside one is an error
// rather than a default, so a new ARM table shows up as a generator diagnostic
// instead of as a wrong disassembly.
function check_domain(role: DRole, syms: &Symtab, rows: [DRow]) -> Error {
    for r in rows {
        let s = syms.all[r.sym]
        if s == "[absent]" {
            continue
        }
        let mutable ok = false
        when role is {
            ROLE_ARNG => {
                ok = arng_syms[s]
            }
            ROLE_QUAL => {
                ok = (s == "M") or (s == "Z")
            }
            ROLE_MOD => {
                ok = (s == "LSL") or (s == "UXTW") or (s == "SXTW")
            }
            ROLE_VL => {
                ok = strings::has_prefix(s, "VLx")
            }
            ROLE_PRFOP => {
                ok = strings::has_prefix(s, "PLD") or strings::has_prefix(s, "PST") or (s == "#uimm4")
            }
            ROLE_AMOUNT => {
                if strings::has_prefix(s, "#") {
                    let (_, err) = strconv::atoi(s[1..])
                    ok = err == nil
                }
            }
            ROLE_IMM => {
                if strings::has_prefix(s, "#") {
                    if strings::contains(s, ".") {
                        let (_, err_1) = strconv::parse_float(s[1..], 64)
                        ok = err_1 == nil
                    } else {
                        let (_, err_2) = strconv::atoi(s[1..])
                        ok = err_2 == nil
                    }
                }
            }
        }
        if not ok {
            return fmt::errorf("symbol %q outside the %s domain", s, role_name[role])
        }
    }
    return nil
}

// deriveCheck handles the elements that occupy no bits. instgen writes these as
// short sentinel descriptions rather than XML prose, and each one either pins a
// spelling the decoder would otherwise infer, or asserts something a sibling
// element already entails.
function derive_check(prose: string, syms: &Symtab) -> (DDesc, boolean) {
    let mutable d = DDesc { role: ROLE_SKIP, alt_bit: -1, stride: 1, fixed: -1 }
    let p = strings::trim_space(prose)
    {
        let m = re_check_arng.find_string_submatch(p)
        if m != nil {
            (d.role, d.fixed) = (ROLE_ARNG, syms.get(m[1]))
            return (d, true)
        }
    }
    {
        let m_1 = re_check_mod.find_string_submatch(p)
        if m_1 != nil {
            (d.role, d.fixed) = (ROLE_MOD, syms.get(m_1[1]))
            return (d, true)
        }
    }
    {
        let m_2 = re_check_amt.find_string_submatch(p)
        if m_2 != nil {
            (d.role, d.fixed) = (ROLE_AMOUNT, syms.get("#" + m_2[1]))
            return (d, true)
        }
    }
    when {
        (p == "Check this is a merging predication") => {
            (d.role, d.fixed) = (ROLE_QUAL, syms.get("M"))
        }
        (p == "Check this is a zeroing predication") => {
            (d.role, d.fixed) = (ROLE_QUAL, syms.get("Z"))
        }
        strings::contains(p, "0.0") => {
            (d.role, d.fixed) = (ROLE_IMM, syms.get("#0.0"))
        }
        (p == "No-op check, returns true") | strings::has_prefix(p, "Check this is a 32-bit scalar register") | strings::has_prefix(p, "Check this is a 64-bit scalar register") | strings::has_prefix(p, "Check this is not a mod") | strings::has_prefix(p, "Check that there is no modifier") | strings::has_prefix(p, "Check this has no mod") | strings::has_prefix(p, "Check this has no amount") | strings::has_prefix(p, "Check this is no amount") => {
        }
        _ => {
            return (d, false)
        }
    }
    return (d, true)
}

// derive turns one IR element into a descriptor.
function derive(el: xmlspec::IRElement, syms: &Symtab, cls: string) -> (DDesc, Error) {
    let key = el.text_exp_with_ranges
    let rs = ranges(key)
    if rs.length() == 0 {
        {
            let (mutable d, ok) = derive_check(key, syms)
            if ok {
                return (d, nil)
            }
        }
        return (DDesc {}, fmt::errorf("no bit ranges and not a known check: %q", first_line(key)))
    }
    let mutable d_1 = DDesc { alt_bit: -1, stride: 1, fixed: -1 }
    {
        let (role, is_table) = table_role(el.symbol)
        if is_table {
            let (fields, rows, ok_1) = parse_table(key, rs, syms)
            if ok_1 {
                {
                    let err = check_domain(role, syms, rows)
                    if err != nil {
                        return (d_1, err)
                    }
                }
                (d_1.fields, d_1.table, d_1.role) = (fields, rows, role)
                return (d_1, nil)
            }
            if el.symbol != "<const>" {
                return (d_1, fmt::errorf("%s names a value table but none parsed", el.symbol))
            }
        }
    }
    if strings::contains(key, "expressible as") and strings::contains(key, "sign bit") {
        {
            let (f, ok_2) = rs["imm8"]
            if ok_2 {
                (d_1.fields, d_1.role, d_1.fp8) = (([DField]) { f }, ROLE_IMM, true)
                return (d_1, nil)
            }
        }
    }
    let (fs, err_1) = field_order(key, rs)
    if err_1 != nil {
        return (d_1, err_1)
    }
    d_1.fields = fs
    when {
        re_pn_digits.match_string(key) => {
            d_1.regfile = RF_PN
        }
        el.is_p => {
            d_1.regfile = RF_P
        }
        el.is_z => {
            d_1.regfile = RF_Z
        }
        (el.fixed_scalar_width == 64) => {
            d_1.regfile = RF_R64
        }
        (el.fixed_scalar_width == 32) => {
            d_1.regfile = RF_R32
        }
        strings::contains(key, "SIMD&FP register") => {
            d_1.regfile = RF_V
            {
                let m = re_named_width.find_string_submatch(key)
                if m != nil {
                    (d_1.v_width, _) = strconv::atoi(m[1])
                }
            }
        }
        strings::contains(key, "scalable vector register") => {
            d_1.regfile = RF_Z
        }
        strings::contains(key, "scalable predicate register") => {
            d_1.regfile = RF_P
        }
        strings::contains(key, "general-purpose") => {
            when {
                strings::contains(key, "32-bit") => {
                    d_1.regfile = RF_R32
                }
                strings::contains(key, "64-bit") => {
                    d_1.regfile = RF_R64
                }
                _ => {
                    d_1.regfile = RF_RAUTO
                }
            }
        }
    }
    if strings::contains(key, "or stack pointer") or strings::contains(key, "the name SP (31)") {
        d_1.sp = true
    }
    if re_defaults_xzr.match_string(key) {
        d_1.zr = true
    }
    {
        let m_1 = re_in_range.find_string_submatch(key)
        if m_1 != nil {
            d_1.has_rng = true
            (d_1.min, _) = strconv::parse_int(m_1[1], 10, 64)
            (d_1.max, _) = strconv::parse_int(m_1[2], 10, 64)
            if d_1.min < 0 {
                d_1.signed = true
            }
        }
    }
    if re_signed.match_string(key) {
        d_1.signed = true
    }
    {
        let m_2 = re_multiple.find_string_submatch(key)
        if m_2 != nil {
            (d_1.stride, _) = strconv::parse_int(m_2[1], 10, 64)
        } else {
            {
                let m_3 = re_times.find_string_submatch(key)
                if m_3 != nil {
                    (d_1.stride, _) = strconv::parse_int(m_3[1], 10, 64)
                }
            }
        }
    }
    {
        let m_4 = re_plus.find_string_submatch(key)
        if m_4 != nil {
            (d_1.bias, _) = strconv::parse_int(m_4[1], 10, 64)
        } else if strings::contains(key, "group") or strings::contains(key, "second destination") {
            {
                let m_5 = re_ordinal.find_string_submatch(key)
                if m_5 != nil {
                    d_1.bias = (({string: integer}) { "first": 0, "second": 1, "third": 2, "fourth": 3 }[m_5[1]] as int64)
                }
            }
        }
    }
    if strings::contains(key, "modulo 32") {
        d_1.modulo = 32
    }
    {
        let m_6 = re_pn_range.find_string_submatch(key)
        if m_6 != nil {
            let (lo, _) = strconv::atoi(m_6[1])
            let (hi, _) = strconv::atoi(m_6[2])
            (d_1.regfile, d_1.has_rng, d_1.min, d_1.max) = (RF_PN, true, (lo as int64), (hi as int64))
            if ((1 as int64) << (d_1.width() as uint)) <= (hi as int64) {
                d_1.bias = (lo as int64)
            }
        } else {
            {
                let m_7 = re_z_range.find_string_submatch(key)
                if (m_7 != nil) and (d_1.regfile == RF_Z) {
                    let (lo_1, _) = strconv::atoi(m_7[1])
                    let (hi_1, _) = strconv::atoi(m_7[2])
                    (d_1.has_rng, d_1.min, d_1.max) = (true, (lo_1 as int64), (hi_1 as int64))
                } else {
                    {
                        let m_8 = re_p_range.find_string_submatch(key)
                        if (m_8 != nil) and (d_1.regfile == RF_P) {
                            let (lo_2, _) = strconv::atoi(m_8[1])
                            let (hi_2, _) = strconv::atoi(m_8[2])
                            (d_1.has_rng, d_1.min, d_1.max) = (true, (lo_2 as int64), (hi_2 as int64))
                        }
                    }
                }
            }
        }
    }
    {
        let (f_1, ok_3) = rs["sh"]
        if ok_3 and strings::contains(key, "LSL #8") {
            (d_1.alt_bit, d_1.alt_sh) = (f_1.lo, 8)
        }
    }
    when {
        strings::contains(key, "one less than the number of elements in") => {
            d_1.tsz_mode = "tszIndex"
        }
        strings::contains(key, "range 1 to number of bits per element") => {
            d_1.tsz_mode = "tszShiftR"
        }
        strings::contains(key, "range 0 to number of bits per element minus 1") => {
            d_1.tsz_mode = "tszShiftL"
        }
        strings::contains(key, "bitmask consisting of replicated") => {
            d_1.bitmask = true
        }
    }
    if (d_1.tsz_mode != "") or d_1.bitmask {
        d_1.role = ROLE_IMM
        if strings::contains(cls, "IDX") {
            d_1.role = ROLE_INDEX
        }
        return (d_1, nil)
    }
    when {
        (d_1.regfile != RF_NONE) => {
            d_1.role = ROLE_REG
        }
        (strings::contains(cls, "IDX") and is_index_sym(el.symbol)) => {
            d_1.role = ROLE_INDEX
        }
        strings::has_prefix(cls, "AC_MEM") => {
            d_1.role = ROLE_OFF
        }
        _ => {
            d_1.role = ROLE_IMM
        }
    }
    {
        let m_9 = re_shift_narrow.find_string_submatch(key)
        if m_9 != nil {
            (d_1.invert, _) = strconv::parse_int(m_9[1], 10, 64)
        }
    }
    if (d_1.role != ROLE_REG) and not d_1.has_rng and (d_1.modulo == 0) {
        d_1.has_rng = true
        d_1.min = d_1.bias
        d_1.max = d_1.bias + (d_1.stride * (((1 as int64) << (d_1.width() as uint)) - 1))
    }
    return (d_1, nil)
}

// fieldOrder returns the value's pieces ordered low-to-high significance.
//
// ARM names composite fields high-part-first: "i3h:i3l" means i3h holds the high
// bits, so the reversed colon list is the significance order. Reading it left to
// right swaps the halves and still passes many pins, because several of these
// fields are symmetric.
function field_order(key: string, rs: {string: DField}) -> ([DField], Error) {
    {
        let m = re_composite.find_string_submatch(key)
        if m != nil {
            let names = strings::split(m[1], ":")
            let mutable out = ([DField])::with_capacity(names.length())
            let mutable ok = true
            {
                let mutable i = names.length() - 1
                while i >= 0 {
                    let (f, have) = rs[names[i]]
                    if not have {
                        ok = false
                        break
                    }
                    out = out.appending(f)
                    i -= 1
                }
            }
            if ok {
                return (out, nil)
            }
        }
    }
    {
        let m_1 = re_one_field.find_string_submatch(key)
        if m_1 != nil {
            {
                let (f_1, mutable ok_1) = rs[m_1[1]]
                if ok_1 {
                    return (([DField]) { f_1 }, nil)
                }
            }
        }
    }
    let mutable body: [string] = nil
    for n in rs.keys() {
        if n != "sh" {
            body = body.appending(n)
        }
    }
    if body.length() == 1 {
        return (([DField]) { rs[body[0]] }, nil)
    }
    sort::strings(body)
    return (nil, fmt::errorf("cannot tell which field holds the value (candidates %v)", body))
}

function is_index_sym(mutable s: string) -> boolean {
    s = strings::trim(s, "<>")
    when s is {
        "index" | "imm" | "i1" | "i2" | "i3" | "idx" | "imm1" | "imm2" => {
            return true
        }
    }
    return false
}

function first_line(s: string) -> string {
    {
        let i = strings::index_byte(s, '\n')
        if i >= 0 {
            return s[..<i]
        }
    }
    return s
}
