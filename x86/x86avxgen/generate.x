// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import bytes
import log
import strings

// ytab is ytabList element.
struct Ytab {
    export zcase: string `json:"Zcase"`,
    export zoffset: integer `json:"Zoffset"`,
    export arg_list: string `json:"ArgList"`,
}

// ytabList is a named set of ytab objects.
// In asm6.go represented as []ytab.
struct YtabList {
    export name: string `json:"Name"`,
    export ytabs: [Ytab] `json:"Ytabs"`,
}

// optab describes instruction encodings for specific opcode.
struct Optab {
    export opcode: string `json:"Opcode"`,
    export ytab_list: &YtabList `json:"YtabList"`,
    export op_lines: [string] `json:"OpLines"`,
}

struct Generator {
    ctx: &Context,
    ytab_lists: {string: &YtabList},
}

// generateOptabs fills ctx.optabs and ctx.ytabLists with objects created
// from decoded instructions.
function generate_optabs(mutable ctx: &Context) {
    let gen = Generator { ctx: ctx, ytab_lists: ({string: &YtabList})::new() }
    let mutable optabs = ({string: &Optab})::new()
    for g in ctx.groups {
        optabs[g.opcode] = gen.generate_group(g)
    }
    ctx.optabs = optabs
    ctx.ytab_lists = gen.ytab_lists
}

// GenerateGroup converts g into optab.
// Populates internal ytab list map.
export function (gen: &Generator).generate_group(g: &InstGroup) -> &Optab {
    let mutable op_lines: [string] = nil
    for inst in g.list {
        op_lines = op_lines.appending(gen.generate_op_line(inst))
    }
    return &Optab { opcode: "A" + g.opcode, op_lines: op_lines, ytab_list: gen.intern_ytab_list(g) }
}

// generateOpLine returns string that describes opBytes for single instruction form.
function (gen: &Generator).generate_op_line(inst: &Instruction) -> string {
    let mutable parts = ([string]) { gen.prefix_expr(inst) }
    if inst.pset.is("EVEX") {
        parts = parts.appending(gen.evex_prefix_expr(inst))
    }
    parts = parts.appending(inst.enc.opbyte)
    if inst.enc.opdigit != "" {
        parts = parts.appending(inst.enc.opdigit)
    }
    return strings::join(parts, ", ")
}

function (gen: &Generator).prefix_expr(inst: &Instruction) -> string {
    let enc = inst.enc
    return gen.join_prefix_parts(([string]) { "avxEscape", enc.vex.l, enc.vex.p, enc.vex.m, enc.vex.w })
}

function (gen: &Generator).evex_prefix_expr(inst: &Instruction) -> string {
    let enc = inst.enc
    let mutable parts = ([string]) { enc.evex_scale, enc.evex_bcst_scale }
    if enc.evex.sae {
        parts = parts.appending("evexSaeEnabled")
    }
    if enc.evex.rounding {
        parts = parts.appending("evexRoundingEnabled")
    }
    if enc.evex.zeroing {
        parts = parts.appending("evexZeroingEnabled")
    }
    return gen.join_prefix_parts(parts)
}

// joinPrefixParts returns the Go OR-expression for every non-empty name.
// If every name is empty, returns "0".
function (gen: &Generator).join_prefix_parts(mutable names: [string]) -> string {
    let filter_empty_strings = function(xs: [string]) -> [string] {
        let mutable ys = xs[..<0]
        for x in xs {
            if x != "" {
                ys = ys.appending(x)
            }
        }
        return ys
    }
    names = filter_empty_strings(names)
    if names.length() == 0 {
        return "0"
    }
    return strings::join(names, "|")
}

// internYtabList returns ytabList for given group.
//
// Returned ytab lists are interned.
// Same ytab list can be returned for different groups.
function (mutable gen: &Generator).intern_ytab_list(g: &InstGroup) -> &YtabList {
    let mutable key: string = ""
    {
        let buf: bytes::Buffer = bytes::Buffer {}
        for inst in g.list {
            buf.write_string(inst.zform)
            buf.write_byte('=')
            buf.write_string(inst.ytype_list_string())
            buf.write_byte(';')
        }
        key = buf.string()
    }
    {
        let ylist = gen.ytab_lists[key]
        if ylist != nil {
            return ylist
        }
    }
    let mutable ytabs: [Ytab] = nil
    for inst_1 in g.list {
        let mutable zoffset = 2
        if inst_1.pset.is("EVEX") {
            zoffset += 1
        }
        if inst_1.enc.opdigit != "" {
            zoffset += 1
        }
        if inst_1.mask != nil {
            ytabs = ytabs.extend(gen.make_mask_ytabs(zoffset, inst_1))
        } else {
            ytabs = ytabs.appending(gen.make_ytab(zoffset, inst_1.zform, inst_1.args))
        }
    }
    let ylist_1 = &YtabList { name: "_y" + strings::to_lower(g.opcode), ytabs: ytabs }
    gen.ytab_lists[key] = ylist_1
    return ylist_1
}

let zcase_by_zform = ({string: string}) { "evex imm8 reg kmask reg/mem": "Zevex_i_r_k_rm", "evex imm8 reg reg/mem": "Zevex_i_r_rm", "evex imm8 reg/mem kmask reg": "Zevex_i_rm_k_r", "evex imm8 reg/mem kmask regV opdigit": "Zevex_i_rm_k_vo", "evex imm8 reg/mem reg": "Zevex_i_rm_r", "evex imm8 reg/mem regV opdigit": "Zevex_i_rm_vo", "evex imm8 reg/mem regV kmask reg": "Zevex_i_rm_v_k_r", "evex imm8 reg/mem regV reg": "Zevex_i_rm_v_r", "evex kmask reg/mem opdigit": "Zevex_k_rmo", "evex reg kmask reg/mem": "Zevex_r_k_rm", "evex reg reg/mem": "Zevex_r_v_rm", "evex reg regV kmask reg/mem": "Zevex_r_v_k_rm", "evex reg regV reg/mem": "Zevex_r_v_rm", "evex reg/mem kmask reg": "Zevex_rm_k_r", "evex reg/mem reg": "Zevex_rm_v_r", "evex reg/mem regV kmask reg": "Zevex_rm_v_k_r", "evex reg/mem regV reg": "Zevex_rm_v_r", "": "Zvex", "imm8 reg reg/mem": "Zvex_i_r_rm", "imm8 reg/mem reg": "Zvex_i_rm_r", "imm8 reg/mem regV opdigit": "Zvex_i_rm_vo", "imm8 reg/mem regV reg": "Zvex_i_rm_v_r", "reg reg/mem": "Zvex_r_v_rm", "reg regV reg/mem": "Zvex_r_v_rm", "reg/mem opdigit": "Zvex_rm_v_ro", "reg/mem reg": "Zvex_rm_v_r", "reg/mem regV opdigit": "Zvex_rm_r_vo", "reg/mem regV reg": "Zvex_rm_v_r", "reg/mem": "Zvex_rm_v_r", "regIH reg/mem regV reg": "Zvex_hr_rm_v_r", "regV reg/mem reg": "Zvex_v_rm_r" }

function (gen: &Generator).make_ytab(zoffset: integer, zform: string, args: [&Argument]) -> Ytab {
    let mutable ytypes: [string] = nil
    for arg in args {
        if arg.ytype != "Ynone" {
            ytypes = ytypes.appending(arg.ytype)
        }
    }
    let arg_list = strings::join(ytypes, ", ")
    let zcase = zcase_by_zform[zform]
    if zcase == "" {
        log::fatalf("no zcase for %q", zform)
    }
    return Ytab { zcase: zcase, zoffset: zoffset, arg_list: arg_list }
}

// makeMaskYtabs returns 2 ytabs created from instruction with MASK1() argument.
//
// This is required due to how masking is implemented in asm6.
// Single MASK1() instruction produces 2 ytabs, for example:
//  1. OP xmm, mem     | Yxr, Yxm         | Does not permit K arguments (K0 implied)
//  2. OP xmm, K2, mem | Yxr, Yknot0, Yxm | Does not permit K0 argument
//
// This function also exploits that both ytab entries have same opbytes,
// hence it is efficient to emit only one opbytes line and 0 Z-offset
// for first ytab object.
function (gen: &Generator).make_mask_ytabs(zoffset: integer, mutable inst: &Instruction) -> [Ytab] {
    let mutable k0: Ytab = Ytab {}
    {
        let zform = strings::replace(inst.zform, "MASK1() ", "", 1)
        inst.mask.ytype = "Ynone"
        k0 = gen.make_ytab(0, zform, inst.args)
    }
    let mutable knot0: Ytab = Ytab {}
    {
        let zform_1 = strings::replace(inst.zform, "MASK1() ", "kmask ", 1)
        inst.mask.ytype = "Yknot0"
        knot0 = gen.make_ytab(zoffset, zform_1, inst.args)
    }
    inst.mask.ytype = "MASK1()"
    return ([Ytab]) { k0, knot0 }
}
