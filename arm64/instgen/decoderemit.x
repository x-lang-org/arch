// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// The decoder output target. The -decoder flag emits the tables that arm64asm's
// SVE decoder reads, from the same parsed intermediate form that the encoder
// generator walks, the way ppc64map emits a decoder and an encoder from one
// specification.
//
// The tables are data-driven operand descriptors in the style of ppc64asm's
// argField. Nothing here is written per instruction: every per-instruction fact
// comes out of the parsed form, and everything that is per operand class or per
// descriptor knob lives in the hand-written runtime that reads the tables
// (arm64asm/sverun.go). The descriptors themselves are derived in
// descriptors.go, which the encoder generator uses too.
//
// The walk is Generate()'s, so that the emitted set is exactly the set that
// becomes inst_gen.go. The counts are logged so that a divergence shows.

module main

import bytes
import errors
import fmt
import x.format
import log
import os
import sort
import strings
import "golang.org/x/arch/arm64/instgen/xmlspec"

let regfile_name = ({DRegfile: string}) { RF_NONE: "rfNone", RF_Z: "rfZ", RF_P: "rfP", RF_PN: "rfPN", RF_R32: "rfR32", RF_R64: "rfR64", RF_RAUTO: "rfRauto", RF_V: "rfV" }

// dArg is one operand: a rendering kind plus the descriptors behind it.
struct DArg {
    export kind: string `json:"Kind"`,
    export descs: [integer] `json:"Descs"`,
    export name: string `json:"Name"`,
}

// dForm is one instruction form.
struct DForm {
    export mask: uint32 `json:"Mask"`,
    export value: uint32 `json:"Value"`,
    export op: integer `json:"Op"`,
    export arg_list: integer `json:"ArgList"`,
    export gpr: integer `json:"GPR"`,
    export asm: string `json:"Asm"`,
    export guards: [AslGuard] `json:"Guards"`,
}

function arg_kind(cls: string, descs: [DDesc]) -> (string, Error) {
    let (mutable nreg, mutable vec_base, mutable vec_index) = (0, false, false)
    for d in descs {
        if d.role == ROLE_REG {
            if nreg == 0 {
                vec_base = d.regfile == RF_Z
            } else {
                vec_index = d.regfile == RF_Z
            }
            nreg += 1
        }
    }
    when cls is {
        "AC_ARNG" => {
            return ("kArng", nil)
        }
        "AC_ZREG" | "AC_PREG" | "AC_VREG" | "AC_SPZGREG" => {
            return ("kReg", nil)
        }
        "AC_PREGZM" => {
            return ("kPredQual", nil)
        }
        "AC_IMM" => {
            return ("kImm", nil)
        }
        "AC_ARNGIDX" => {
            return ("kArngIdx", nil)
        }
        "AC_ZREGIDX" | "AC_PREGIDX" => {
            return ("kRegIdx", nil)
        }
        "AC_REGLIST1" | "AC_REGLIST2" | "AC_REGLIST3" | "AC_REGLIST4" => {
            return ("kList", nil)
        }
        "AC_REGLIST_RANGE" => {
            return ("kListRange", nil)
        }
        "AC_SPECIAL" => {
            return ("kSpecial", nil)
        }
        "AC_MEMOFFMULVL" => {
            return ("kMemMulVL", nil)
        }
        "AC_MEMOFF" => {
            if vec_base {
                return ("kMemVecBase", nil)
            }
            return ("kMemOff", nil)
        }
        "AC_MEMEXT" => {
            if vec_base or vec_index {
                return ("kMemVecIndex", nil)
            }
            return ("kMemExt", nil)
        }
    }
    return ("", fmt::errorf("unknown operand class %s", cls))
}

struct Gen {
    syms: &Symtab,
    descs: [DDesc],
    d_idx: {string: integer},
    args: [DArg],
    a_idx: {string: integer},
    lists: [[integer]],
    l_idx: {string: integer},
    ops: [OpRec],
    o_idx: {string: integer},
    forms: [DForm],
    sample: boolean,
    cur: &IclassState,
    asl: AslStats,
    skipped_forms: integer,
    reasons: {string: integer},
    no_row: integer,
    elems: integer,
}

struct OpRec {
    arm: string,
    go_name: string,
}

// iclassState is an iclass and, once a form of it needs them, its reject
// constraints. An iclass has many encodings, and they all share one.
struct IclassState {
    ir: xmlspec::IRIclass,
    guards: [AslGuard],
    done: boolean,
}

// guards returns the reject constraints of the current iclass.
function (mutable g: &Gen).guards() -> [AslGuard] {
    if g.cur == nil {
        return nil
    }
    if not g.cur.done {
        let (gs, st, err) = iclass_guards(g.cur.ir)
        if err != nil {
            log::fatalf("decoder: %v", err)
        }
        (g.cur.guards, g.cur.done) = (gs, true)
        g.asl.conditions += st.conditions
        g.asl.emitted += st.emitted
        g.asl.satisfied += st.satisfied
    }
    return g.cur.guards
}

function (mutable g: &Gen).desc_idx(d: DDesc) -> integer {
    let k = fmt::sprintf("%v", d)
    {
        let (i, ok) = g.d_idx[k]
        if ok {
            return i
        }
    }
    let i_1 = g.descs.length()
    g.d_idx[k] = i_1
    g.descs = g.descs.appending(d)
    return i_1
}

function (mutable g: &Gen).arg_idx(a: DArg) -> integer {
    let k = a.kind + fmt::sprintf("%v", a.descs)
    {
        let (i, ok) = g.a_idx[k]
        if ok {
            return i
        }
    }
    let i_1 = g.args.length()
    g.a_idx[k] = i_1
    g.args = g.args.appending(a)
    return i_1
}

function (mutable g: &Gen).list_idx(l: [integer]) -> integer {
    let k = fmt::sprintf("%v", l)
    {
        let (i, ok) = g.l_idx[k]
        if ok {
            return i
        }
    }
    let i_1 = g.lists.length()
    g.l_idx[k] = i_1
    g.lists = g.lists.appending(l)
    return i_1
}

function (mutable g: &Gen).op_idx(arm: string, go_name: string) -> integer {
    let k = arm + "/" + go_name
    {
        let (i, ok) = g.o_idx[k]
        if ok {
            return i
        }
    }
    let i_1 = g.ops.length()
    g.o_idx[k] = i_1
    g.ops = g.ops.appending(OpRec { arm: arm, go_name: go_name })
    return i_1
}

function (mutable g: &Gen).fail(why: string) {
    g.skipped_forms += 1
    g.reasons[why] += 1
}

// err reports the forms that could not be described. That is an error: a form
// that is dropped is an instruction that the decoder does not know, and nothing
// at run time says so.
function (g: &Gen).err() -> Error {
    if g.skipped_forms == 0 {
        return nil
    }
    let mutable ks: [string] = nil
    for k in g.reasons.keys() {
        ks = ks.appending(k)
    }
    sort::strings(ks)
    let mutable msg = fmt::sprintf("%d forms cannot be described:", g.skipped_forms)
    for k_1 in ks {
        msg += fmt::sprintf("\n\t%d: %s", g.reasons[k_1], k_1)
    }
    return errors::new(msg)
}

// GenerateDecoder emits the decoder tables. The walk is Generate()'s, so the
// emitted set matches inst_gen.go's rows.
export function generate_decoder(insts: [&xmlspec::InstructionParsed], out: string) {
    generate_decoder_1(insts, out, false)
}

// generateDecoder is GenerateDecoder, writing the sample tables' names if sample
// is set.
function generate_decoder_1(insts: [&xmlspec::InstructionParsed], out: string, sample: boolean) {
    let mutable g = &Gen { sample: sample, syms: new_symtab(), d_idx: ({string: integer})::new(), a_idx: ({string: integer})::new(), l_idx: ({string: integer})::new(), o_idx: ({string: integer})::new(), reasons: ({string: integer})::new() }
    let mutable kept = 0
    for inst in insts {
        if inst == nil {
            continue
        }
        let mutable is_alias = false
        for doc in inst.doc_vars {
            if doc.key == "alias_mnemonic" {
                is_alias = true
            }
        }
        if is_alias {
            continue
        }
        for iclass in inst.classes.iclass {
            if not iclass.reg_diagram.parsed {
                continue
            }
            g.cur = &IclassState { ir: xmlspec::ir_for_iclass(iclass) }
            for encoding_raw in iclass.encodings {
                if not encoding_raw.parsed or encoding_raw.alias {
                    continue
                }
                for enc in xmlspec::split_inst_by_reg_width(encoding_raw) {
                    if enc.operands.length() > 1 {
                        let mutable skip = false
                        for op in enc.operands[1..] {
                            {
                                let (_, ok) = operand_type_orders[op.typ]
                                if not ok {
                                    skip = true
                                }
                            }
                        }
                        if skip {
                            g.no_row += 1
                            continue
                        }
                    }
                    kept += 1
                    g.form(xmlspec::ir_for(enc))
                }
            }
        }
    }
    g.cur = nil
    log::printf("decoder: walked %d encodings, emitted %d forms (%d skipped), %d operand elements; %d encodings have no row", kept, g.forms.length(), g.skipped_forms, g.elems, g.no_row)
    if g.reasons.length() > 0 {
        let mutable ks: [string] = nil
        for k in g.reasons.keys() {
            ks = ks.appending(k)
        }
        sort::slice(ks, function(i: integer, j: integer) -> boolean {
            if g.reasons[ks[i]] != g.reasons[ks[j]] {
                return g.reasons[ks[i]] > g.reasons[ks[j]]
            }
            return ks[i] < ks[j]
        })
        for k_1 in ks {
            log::printf("  %5d forms: %s", g.reasons[k_1], k_1)
        }
    }
    log::printf("decoder: %d reject conditions in the decode pseudocode: %d constrain the word, %d are feature or vector-length checks that the assumptions satisfy", g.asl.conditions, g.asl.emitted, g.asl.satisfied)
    log::printf("decoder: %d descriptors, %d operands, %d arg lists, %d ops, %d symbols", g.descs.length(), g.args.length(), g.lists.length(), g.ops.length(), g.syms.all.length())
    {
        let err = g.err()
        if err != nil {
            log::fatal(err)
        }
    }
    g.write(out)
}

// armOperands splits an ARM asm template into operands at brace/bracket depth 0.
function arm_operands(asm: string) -> [string] {
    let i = strings::index_any(asm, " \t")
    if i < 0 {
        return nil
    }
    let rest = asm[i..]
    let mutable out: [string] = nil
    let (mutable depth, mutable start) = (0, 0)
    for (j, c) in rest {
        when c is {
            '{' | '[' | '(' => {
                depth += 1
            }
            '}' | ']' | ')' => {
                depth -= 1
            }
            ',' => {
                if depth == 0 {
                    out = out.appending(strings::trim_space(rest[start..<j]))
                    start = j + 1
                }
            }
        }
    }
    {
        let s = strings::trim_space(rest[start..])
        if s != "" {
            out = out.appending(s)
        }
    }
    return out
}

function (mutable g: &Gen).form(ir: xmlspec::IREncoding) {
    let arm_mnem = strings::fields(ir.asm)[0]
    let store = strings::has_prefix(arm_mnem, "ST")
    let mutable list: [integer] = nil
    for op in ir.operands[1..] {
        let mutable descs: [integer] = nil
        let mutable dd: [DDesc] = nil
        let mutable bad = ""
        for el in op.elems {
            g.elems += 1
            let (mutable d, err) = derive(el, g.syms, op.typ)
            if err != nil {
                bad = op.typ + ": " + err.error()
                break
            }
            d.zr = false
            if d.role == ROLE_SKIP {
                continue
            }
            dd = dd.appending(d)
            descs = descs.appending(g.desc_idx(d))
        }
        if bad != "" {
            g.fail(bad)
            return
        }
        let (kind, err_1) = arg_kind(op.typ, dd)
        if err_1 != nil {
            g.fail(err_1.error())
            return
        }
        list = list.appending(g.arg_idx(DArg { kind: kind, descs: descs, name: op.name }))
    }
    let mutable arm_order = ([integer])::with_length(list.length())
    arm_order.copy_from(list)
    if not store {
        {
            let (mutable i, mutable j) = (0, arm_order.length() - 1)
            while i < j {
                (arm_order[i], arm_order[j]) = (arm_order[j], arm_order[i])
                (i, j) = (i + 1, j - 1)
            }
        }
    }
    let mutable names = ([string])::with_capacity(ir.operands.length() - 1)
    for op_1 in ir.operands[1..] {
        names = names.appending(strings::join(strings::fields(op_1.name), " "))
    }
    if not store {
        {
            let (mutable i_1, mutable j_1) = (0, names.length() - 1)
            while i_1 < j_1 {
                (names[i_1], names[j_1]) = (names[j_1], names[i_1])
                (i_1, j_1) = (i_1 + 1, j_1 - 1)
            }
        }
    }
    let want = arm_operands(ir.asm)
    if want.length() != names.length() {
        g.fail("operand count differs from the assembly template")
        return
    }
    for (i_2, n) in names {
        if n != strings::join(strings::fields(want[i_2]), " ") {
            g.fail("operand order differs from the assembly template")
            return
        }
    }
    if arm_order.length() > 5 {
        g.fail("more than 5 operands: Inst.Args is [5]Arg")
        return
    }
    let op_2 = g.op_idx(arm_mnem, ir.go_op[1..])
    let al = g.list_idx(arm_order)
    let mutable gpr = 0
    if ((ir.split_hi - ir.split_lo) == 1) and (ir.split_values.length() == 1) and g.has_auto(arm_order) {
        if ir.split_values[0] == 0 {
            gpr = 32
        } else {
            gpr = 64
        }
    }
    for r in split_rows(ir) {
        g.forms = g.forms.appending(DForm { mask: r.mask, value: r.value, op: op_2, arg_list: al, gpr: gpr, asm: ir.asm, guards: g.guards() })
    }
}

// hasAuto reports whether any operand in the list leaves its GPR width unstated.
function (g: &Gen).has_auto(list: [integer]) -> boolean {
    for ai in list {
        for di in g.args[ai].descs {
            if g.descs[di].regfile == RF_RAUTO {
                return true
            }
        }
    }
    return false
}

// splitRows expands one encoding into its dispatch rows.
//
// SplitInstByRegWidth turns one XML encoding into several Go ops by pinning a
// field -- the element size, or the 32-versus-64-bit register width -- but it
// records the pinned value in Binary without widening the mask, and one Go op can
// accept a *set* of field values ("GNU prefers 00 for W", so the W op takes
// size in {0,1,2} while Binary pins 0). So the mask has to be widened here, once
// per accepted value.
//
// Skipping this is invisible in a spot check, because the first form of each
// split family decodes correctly and only its siblings are shadowed.
function split_rows(ir: xmlspec::IREncoding) -> [struct { mask: uint32, value: uint32 }] {
    alias Row = struct { mask: uint32, value: uint32 }
    if (ir.split_hi == 0) or (ir.split_values.length() == 0) {
        return ([Row]) { Row { mask: ir.mask, value: ir.binary } }
    }
    let (lo, hi) = (ir.split_lo, ir.split_hi)
    let field_1 = (((1 << ((hi - lo) as uint)) - 1) as uint32) << (lo as uint)
    let mutable out = ([Row])::with_capacity(ir.split_values.length())
    for v in ir.split_values {
        out = out.appending(Row { mask: ir.mask | field_1, value: (ir.binary & ~(field_1 as uint32)) | (v << (lo as uint)) })
    }
    return out
}

// render returns the text of the generated file, formatted.
function (g: &Gen).render() -> ([byte], Error) {
    let b: strings::Builder = strings::Builder {}
    let p = function(f: string, a: [any]...) {
        fmt::fprintf(&b, f, a...)
    }
    let mutable pre = "sve"
    if g.sample {
        pre = "sveSample"
        p("// Code generated by 'go test golang.org/x/arch/arm64/instgen -run=TestSampleDecoderTables -update-sample'. DO NOT EDIT.\n")
    } else {
        p("// Code generated by 'go run golang.org/x/arch/arm64/instgen -decoder=sve_gen.go'. DO NOT EDIT.\n")
        p("//\n")
        p("// Run that command in this directory to regenerate the file.\n")
    }
    p("//\n")
    p("// SVE decoder tables: %d forms over %d mnemonics, built from %d deduplicated\n", g.forms.length(), g.ops.length(), g.descs.length())
    p("// operand descriptors and %d operand shapes. Nothing here is authored per\n", g.args.length())
    p("// instruction; sverun.go is the hand-written runtime that reads it.\n\n")
    p("package arm64asm\n\n")
    p("// %sOpARM is the mnemonic of each op as the ARM manual spells it, which\n", pre)
    p("// is what [Op.String] returns and what [GNUSyntax] prints.\n")
    p("var %sOpARM = []string{\n", pre)
    for o in g.ops {
        p("\t%q,\n", o.arm)
    }
    p("}\n\n")
    p("// %sOpGo is the mnemonic of each op as the Go assembler spells it. It\n", pre)
    p("// adds a register file prefix and, for %d ops, a pinned arrangement, so\n", g.pinned_suffix_count())
    p("// it cannot be derived from [%sOpARM].\n", pre)
    p("var %sOpGo = []string{\n", pre)
    for o_1 in g.ops {
        p("\t%q,\n", o_1.go_name)
    }
    p("}\n\n")
    p("// %sSyms are the spellings that ARM's value tables name, interned. A\n", pre)
    p("// descriptor refers to one by index, either as a pinned value or as the\n")
    p("// result of looking a field up in its table.\n")
    p("var %sSyms = []string{\n", pre)
    for s in g.syms.all {
        p("\t%q,\n", s)
    }
    p("}\n\n")
    p("// %sDescs are the parts of the operands: a register, an arrangement, a\n", pre)
    p("// qualifier, an immediate. See [sveDesc] for the knobs.\n")
    p("var %sDescs = []sveDesc{\n", pre)
    for (i, d) in g.descs {
        p("\t/*%4d*/ {role: %s", i, role_name[d.role])
        if d.fields.length() > 0 {
            p(", fields: []sveField{")
            for (j, f_1) in d.fields {
                if j > 0 {
                    p(", ")
                }
                p("{%d, %d}", f_1.lo, f_1.width)
            }
            p("}")
        }
        if d.signed {
            p(", signed: true")
        }
        if d.has_rng {
            p(", hasRange: true, min: %d, max: %d", d.min, d.max)
        }
        if d.stride != 1 {
            p(", stride: %d", d.stride)
        }
        if d.bias != 0 {
            p(", bias: %d", d.bias)
        }
        if d.modulo != 0 {
            p(", modulo: %d", d.modulo)
        }
        if d.regfile != RF_NONE {
            p(", regfile: %s", regfile_name[d.regfile])
        }
        if d.sp {
            p(", sp: true")
        }
        if d.alt_bit >= 0 {
            p(", altBit: %d, altShift: %d", d.alt_bit, d.alt_sh)
        }
        if d.fp8 {
            p(", fp8: true")
        }
        if d.tsz_mode != "" {
            p(", tsz: %s", d.tsz_mode)
        }
        if d.bitmask {
            p(", bitmask: true")
        }
        if d.v_width != 0 {
            p(", vwidth: %d", d.v_width)
        }
        if d.invert != 0 {
            p(", invert: %d", d.invert)
        }
        if d.fixed >= 0 {
            p(", fixed: %d", d.fixed)
        } else {
            p(", fixed: -1")
        }
        if d.table.length() > 0 {
            p(", table: []sveRow{")
            for (j_1, r) in d.table {
                if j_1 > 0 {
                    p(", ")
                }
                p("{%#x, %#x, %d}", r.mask, r.value, r.sym)
            }
            p("}")
        }
        p("},\n")
    }
    p("}\n\n")
    p("// %sArgs are the operands. Each has a kind, which chooses the [Arg] it\n", pre)
    p("// becomes, and the descriptors that supply its parts, as indexes into\n")
    p("// [%sDescs].\n", pre)
    p("var %sArgs = []sveArg{\n", pre)
    for (i_1, a_1) in g.args {
        p("\t/*%4d*/ {kind: %s, descs: []uint16{", i_1, a_1.kind)
        for (j_2, di) in a_1.descs {
            if j_2 > 0 {
                p(", ")
            }
            p("%d", di)
        }
        p("}}, // %s\n", a_1.name)
    }
    p("}\n\n")
    p("// %sArgLists names the operands of each form, in ARM manual order, as\n", pre)
    p("// indexes into [%sArgs].\n", pre)
    p("var %sArgLists = [][]uint16{\n", pre)
    for (i_2, l) in g.lists {
        p("\t/*%4d*/ {", i_2)
        for (j_3, ai) in l {
            if j_3 > 0 {
                p(", ")
            }
            p("%d", ai)
        }
        p("},\n")
    }
    p("}\n\n")
    sort::slice_stable(g.forms, function(i_3: integer, j_4: integer) -> boolean {
        return popcount(g.forms[i_3].mask) > popcount(g.forms[j_4].mask)
    })
    p("// %sForms has one row per encoding, most specific mask first, so the\n", pre)
    p("// first row whose [sveForm.mask] and [sveForm.value] match and whose\n")
    p("// operands all resolve wins. [sveForm.op] indexes [%sOpARM] and\n", pre)
    p("// [%sOpGo], [sveForm.args] indexes [%sArgLists], and [sveForm.gpr] is\n", pre, pre)
    p("// 32 or 64 when the form fixes the width of its <R> register.\n")
    p("var %sForms = []sveForm{\n", pre)
    let mutable per_form = ([[AslGuard]])::with_length(g.forms.length())
    for (i_4, f_2) in g.forms {
        per_form[i_4] = f_2.guards
    }
    let cases = group_guards(per_form)
    let mutable reject_class = ([integer])::with_length(g.forms.length())
    for (k, c) in cases {
        for i_5 in c.forms {
            reject_class[i_5] = k + 1
        }
    }
    for (i_6, f_3) in g.forms {
        let mutable gpr = ""
        if f_3.gpr != 0 {
            gpr = fmt::sprintf(", gpr: %d", f_3.gpr)
        }
        let mutable rej = ""
        {
            let c_1 = reject_class[i_6]
            if c_1 != 0 {
                rej = fmt::sprintf(", reject: %d", c_1)
            }
        }
        p("\t// %s\n", f_3.asm)
        p("\t{mask: %#08x, value: %#08x, op: %d, args: %d%s%s},\n", f_3.mask, f_3.value, f_3.op, f_3.arg_list, gpr, rej)
    }
    p("}\n\n")
    let (lo, hi, used) = gate_bitmap(g.forms)
    p("// %sGateLo and %sGateHi are a bitmap of the values of bits 31:25 that any\n", pre, pre)
    p("// form can match: bit n of the 128 is set when some form's mask and value allow\n")
    p("// n there. The forms use %d of the 128 values. sveDecode skips the scan for a\n", used)
    p("// word whose value is not in the set, which no form could have matched.\n")
    p("var (\n\t%sGateLo uint64 = %#016x\n\t%sGateHi uint64 = %#016x\n)\n", pre, lo, pre, hi)
    if not g.sample {
        p("\nfunc init() { sveReject = sveRejected }\n\n")
    }
    p("// %sRejected reports whether the architecture declares w to be an invalid\n", pre)
    p("// instance of a form whose reject field is class. The classes are the\n")
    p("// constraints that the decode pseudocode of the ARM XML states, %d of them over\n", cases.length())
    p("// %d of the %d forms, each with the pseudocode it comes from. Every feature is\n", g.forms.length() - count_zero(reject_class), g.forms.length())
    p("// taken to be implemented and the maximum vector length to be %d bits, so the\n", ASL_MAX_VL)
    p("// conditions on those never reject: see instgen's asl.go.\n")
    p("func %sRejected(class int, w uint32) bool {\n\tswitch class {\n", pre)
    for (k_1, c_2) in cases {
        p("\tcase %d:\n", k_1 + 1)
        for gd in c_2.guards {
            p("\t\t// %s\n", gd.asl)
        }
        p("\t\treturn %s\n", guard_expr(c_2.guards))
    }
    p("\t}\n\treturn false\n}\n")
    return format::source((b.string() as [byte]))
}

// gateBitmap returns, as two 64-bit words, the set of values of bits 31:25 that
// at least one form can match, and how many values that is. A form that leaves
// some of those bits free contributes every value its fixed bits allow, so the
// set is exact whether or not the forms pin the field.
function gate_bitmap(forms: [DForm]) -> (uint64, uint64, integer) {
    let mutable lo: uint64 = 0
    _ = lo
    let mutable hi: uint64 = 0
    _ = hi
    let mutable n: integer = 0
    _ = n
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
                    n += 1
                    break
                }
            }
            v += 1
        }
    }
    return (lo, hi, n)
}

function (g: &Gen).write(path: string) {
    let (text, err) = g.render()
    if err != nil {
        log::fatalf("decoder: formatting the tables: %v", err)
    }
    {
        let err_1 = os::write_file(path, text, 0644)
        if err_1 != nil {
            log::fatalf("decoder: %v", err_1)
        }
    }
    log::printf("decoder: wrote %s (%d lines)", path, bytes::count(text, ("\n" as [byte])))
}

function (g: &Gen).pinned_suffix_count() -> integer {
    let mutable n = 0
    for o in g.ops {
        if o.go_name[1..] != o.arm {
            n += 1
        }
    }
    return n
}

function count_zero(xs: [integer]) -> integer {
    let mutable n = 0
    for x in xs {
        if x == 0 {
            n += 1
        }
    }
    return n
}

function popcount(mutable x: uint32) -> integer {
    let mutable n = 0
    while x != 0 {
        n += 1
        x &= x - 1
    }
    return n
}
