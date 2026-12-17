// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// The encoder side of the operand descriptors. An entry of encodingImpls whose
// body is empty has no hand-written encoder: its encode function is generated,
// as a call of encodeField on a descriptor derived from the ARM prose by
// descriptors.go. The decoder generator derives the same descriptors for the
// same prose, which is what makes the two directions one description.

module main

import fmt
import strings
import "golang.org/x/arch/arm64/instgen/xmlspec"

// encoderRuntime is emitted into encoding_gen.go. It is the whole of the
// interpretation of a descriptor in the encode direction. Package arm64 cannot
// import arm64asm, where the decode direction has its own runtime, so this is
// emitted into the assembler's tree and not shared as code.
const ENCODER_RUNTIME = "\n// encPart is a run of width bits at bit lo of the instruction word.\ntype encPart struct{ lo, width uint }\n\n// encRow maps an operand value to the value of the field.\ntype encRow struct{ sym, field uint32 }\n\n// encReg says what the value of a register field is checked and reduced with.\ntype encReg uint8\n\nconst (\n\tencRegNone encReg = iota // not a register, or a predicate register, which arrives as its number\n\tencRegZ                  // a scalable vector register\n\tencRegR                  // a general-purpose register\n\tencRegV                  // a SIMD&FP register\n)\n\n// An encField says how the value of one operand element is stored in an\n// instruction word. It is derived from the description in the ARM XML, and the\n// disassembler's tables are derived from the same description.\ntype encField struct {\n\tparts []encPart // where the field value goes, least significant first\n\n\treg encReg\n\tsp  bool // register 31 is the stack pointer, and ZR is not accepted\n\tzr  bool // an absent register, v == 0, stands for register 31\n\n\tsigned   bool // v is a two's complement immediate\n\thasRange bool\n\tmin, max int64 // the values of v that are accepted, if hasRange\n\n\t// The field holds invert - (v - bias) / stride, or, if invert is 0,\n\t// (v - bias) / stride, taken modulo modulo if that is not 0.\n\tbias, stride, modulo, invert int64\n\n\t// altBit is set, and v is shifted right by altShift first, if v is only\n\t// in range after that: an optional \"LSL #8\".\n\taltBit   uint32\n\taltShift uint\n\n\ttable []encRow // the values of v that are accepted, if there is one\n\tflags bool     // the entries of table are bits that v may have set\n}\n\nfunc (f *encField) scatter(n uint32) uint32 {\n\tvar out uint32\n\tfor _, p := range f.parts {\n\t\tout |= (n & (1<<p.width - 1)) << p.lo\n\t\tn >>= p.width\n\t}\n\treturn out\n}\n\n// value returns the field value for v.\nfunc (f *encField) value(v int64) (int64, bool) {\n\tif f.hasRange && (v < f.min || v > f.max) {\n\t\treturn 0, false\n\t}\n\tn := v - f.bias\n\tif f.stride > 1 {\n\t\tif n%f.stride != 0 {\n\t\t\treturn 0, false\n\t\t}\n\t\tn /= f.stride\n\t}\n\tif f.modulo > 0 {\n\t\tn = (n%f.modulo + f.modulo) % f.modulo\n\t}\n\tif f.invert != 0 {\n\t\tn = f.invert - n\n\t}\n\treturn n, true\n}\n\n// encodeField returns the bits of the instruction word for the operand value v,\n// or false if the field cannot hold v.\nfunc encodeField(f *encField, v uint32) (uint32, bool) {\n\tswitch f.reg {\n\tcase encRegZ:\n\t\tif !stripRawZ(&v) {\n\t\t\treturn 0, false\n\t\t}\n\tcase encRegR:\n\t\tif f.zr && v == 0 {\n\t\t\treturn f.scatter(31), true\n\t\t}\n\t\tif !checkIsR(v) {\n\t\t\treturn 0, false\n\t\t}\n\t\tif f.sp {\n\t\t\tif v == REG_R31 {\n\t\t\t\treturn 0, false\n\t\t\t}\n\t\t\tif v == REG_RSP {\n\t\t\t\treturn f.scatter(31), true\n\t\t\t}\n\t\t}\n\t\tv &= 31\n\tcase encRegV:\n\t\tv &= 31\n\t}\n\tfor _, r := range f.table {\n\t\tif f.flags && v&r.sym != 0 || !f.flags && v == r.sym {\n\t\t\treturn f.scatter(r.field), true\n\t\t}\n\t}\n\tif f.table != nil {\n\t\treturn 0, false\n\t}\n\tsv := int64(v)\n\tif f.signed {\n\t\tsv = int64(int32(v))\n\t}\n\tif n, ok := f.value(sv); ok {\n\t\treturn f.scatter(uint32(n)), true\n\t}\n\tif f.altShift != 0 && sv&(1<<f.altShift-1) == 0 {\n\t\tif n, ok := f.value(sv >> f.altShift); ok {\n\t\t\treturn f.scatter(uint32(n)) | f.altBit, true\n\t\t}\n\t}\n\treturn 0, false\n}\n"

// encoderSyms maps the spellings that a value table names to the values the
// assembler passes to an encode function: the arrangement constants, and, for
// an index modifier, a bit for each of UXTW and SXTW, because the operand
// matcher passes the modifier as a set of flags.
let encoder_syms = ({string: string}) { "B": "uint32(ARNG_B)", "H": "uint32(ARNG_H)", "S": "uint32(ARNG_S)", "D": "uint32(ARNG_D)", "Q": "uint32(ARNG_Q)", "UXTW": "1", "SXTW": "2" }

// descsOf records the descriptor of every element of enc that has no
// hand-written encoder, and reports a description that two elements derive
// differently.
function descs_of(enc: xmlspec::IREncoding, syms: &Symtab, mutable descs: {string: DDesc}) -> Error {
    for op in enc.operands {
        for el in op.elems {
            let key = strings::join(strings::fields(el.text_exp_with_ranges), " ")
            let (impl, ok) = encoding_impls[key]
            if not ok or (impl.body != "") {
                continue
            }
            let (mutable d, err) = derive(el, syms, op.typ)
            if err != nil {
                return fmt::errorf("%s: %v", impl.name, err)
            }
            d.role = ROLE_SKIP
            {
                let (old, ok_1) = descs[key]
                if ok_1 and (fmt::sprint(old) != fmt::sprint(d)) {
                    return fmt::errorf("%s: derived two different descriptors:\n%+v\n%+v", impl.name, old, d)
                }
            }
            descs[key] = d
        }
    }
    return nil
}

// encoderLiteral returns the Go composite literal of the encField for d.
function encoder_literal(mutable d: DDesc, syms: &Symtab) -> (string, Error) {
    if (d.tsz_mode != "") or d.bitmask or d.fp8 or (d.fixed >= 0) or (d.fields.length() == 0) {
        return ("", fmt::errorf("the descriptor %+v depends on more than its own field", d))
    }
    let mutable parts: [string] = nil
    let add = function(f: string, a: [any]...) {
        parts = parts.appending(fmt::sprintf(f, a...))
    }
    let mutable ps: [string] = nil
    for f_1 in d.fields {
        ps = ps.appending(fmt::sprintf("{%d, %d}", f_1.lo, f_1.width))
    }
    add("parts: []encPart{%s}", strings::join(ps, ", "))
    if d.regfile == RF_PN {
        if not d.has_rng {
            (d.has_rng, d.min, d.max) = (true, 0, 15)
        }
        (d.min, d.max, d.bias) = (d.min + 16, d.max + 16, d.bias + 16)
    }
    if not d.has_rng and (d.table.length() == 0) and (d.modulo == 0) and ((d.bias != 0) or (d.stride > 1)) {
        (d.has_rng, d.min, d.max) = (true, d.bias, d.bias + (d.stride * (((1 as int64) << (d.width() as uint)) - 1)))
    }
    when d.regfile is {
        RF_Z => {
            add("reg: encRegZ")
        }
        RF_R32 | RF_R64 | RF_RAUTO => {
            add("reg: encRegR")
        }
        RF_V => {
            add("reg: encRegV")
        }
    }
    if d.sp {
        add("sp: true")
    }
    if d.zr {
        add("zr: true")
    }
    if d.signed {
        add("signed: true")
    }
    if d.has_rng {
        add("hasRange: true")
        add("min: %d", d.min)
        add("max: %d", d.max)
    }
    if d.bias != 0 {
        add("bias: %d", d.bias)
    }
    if d.stride > 1 {
        add("stride: %d", d.stride)
    }
    if d.modulo != 0 {
        add("modulo: %d", d.modulo)
    }
    if d.invert != 0 {
        add("invert: %d", d.invert)
    }
    if d.alt_bit >= 0 {
        add("altBit: %#x", (1 as uint32) << (d.alt_bit as uint))
        add("altShift: %d", d.alt_sh)
    }
    if d.table.length() > 0 {
        let mutable rows: [string] = nil
        let mutable flags = false
        for r in d.table {
            let sym = syms.all[r.sym]
            let (expr, ok) = encoder_syms[sym]
            if not ok {
                return ("", fmt::errorf("the table names %q, which the assembler does not pass to an encoder", sym))
            }
            rows = rows.appending(fmt::sprintf("{%s, %d}", expr, r.value))
            flags = flags or (sym == "UXTW") or (sym == "SXTW")
        }
        add("table: []encRow{%s}", strings::join(rows, ", "))
        if flags {
            add("flags: true")
        }
    }
    return ("encField{" + strings::join(parts, ", ") + "}", nil)
}
