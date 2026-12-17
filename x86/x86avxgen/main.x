// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import flag
import fmt
import log
import os
import sort
import strings
import "golang.org/x/arch/x86/xeddata"

// instGroup holds a list of instructions with same opcode.
struct InstGroup {
    opcode: string,
    list: [&Instruction],
}

// context is x86avxgen program execution state.
struct Context {
    db: &xeddata::Database,
    groups: [&InstGroup],
    optabs: {string: &Optab},
    ytab_lists: {string: &YtabList},
    xed_path: string,
}

function main() {
    log::set_prefix("x86avxgen: ")
    log::set_flags(log::LSHORTFILE)
    let ctx: Context = Context {}
    run_steps(&ctx, parse_flags, open_database, build_tables, print_tables)
}

function build_tables(ctx: &Context) {
    run_steps(ctx, decode_groups, merge_reg_mem, add_go_suffixes, merge_wig, assign_zforms, sort_groups, generate_optabs)
}

function run_steps(ctx: &Context, steps: [(&Context) -> unit]...) {
    for f in steps {
        f(ctx)
    }
}

function parse_flags(ctx: &Context) {
    flag::string_var(&ctx.xed_path, "xedPath", "./xedpath", "XED datafiles location")
    flag::parse()
}

function open_database(mutable ctx: &Context) {
    let (db, err) = xeddata::new_database(ctx.xed_path)
    if err != nil {
        log::fatalf("open database: %v", err)
    }
    ctx.db = db
}

// mergeRegMem merges reg-only with mem-only instructions.
// For example: {MOVQ reg, mem} + {MOVQ reg, reg} = {MOVQ reg, reg/mem}.
function merge_reg_mem(ctx: &Context) {
    let merge_key = function(inst: &Instruction) -> string {
        return strings::join(([string]) { fmt::sprint(inst.args.length()), inst.enc.opbyte, inst.enc.opdigit, inst.enc.vex.p, inst.enc.vex.l, inst.enc.vex.m, inst.enc.vex.w }, " ")
    }
    for g in ctx.groups {
        let mutable reg_only = ({string: &Instruction})::new()
        let mutable mem_only = ({string: &Instruction})::new()
        let mutable list = g.list[..<0]
        for inst_1 in g.list {
            when {
                inst_1.pset.is("RegOnly") => {
                    reg_only[merge_key(inst_1)] = inst_1
                }
                inst_1.pset.is("MemOnly") => {
                    mem_only[merge_key(inst_1)] = inst_1
                }
                _ => {
                    if inst_1.args.length() == 0 {
                        list = list.appending(inst_1)
                        continue
                    }
                    log::fatalf("%s: unexpected MOD value", inst_1)
                }
            }
        }
        for (k, m) in mem_only {
            let r = reg_only[k]
            if r != nil {
                let index = m.arg_index_by_zkind("reg/mem")
                let mutable arg = m.args[index]
                {
                    let ytype = r.args[index].ytype
                    when ytype is {
                        "Yrl" => {
                            arg.ytype = "Yml"
                        }
                        "Yxr" => {
                            arg.ytype = "Yxm"
                        }
                        "YxrEvex" => {
                            arg.ytype = "YxmEvex"
                        }
                        "Yyr" => {
                            arg.ytype = "Yym"
                        }
                        "YyrEvex" => {
                            arg.ytype = "YymEvex"
                        }
                        "Yzr" => {
                            arg.ytype = "Yzm"
                        }
                        "Yk" => {
                            arg.ytype = "Ykm"
                        }
                        _ => {
                            log::fatalf("%s: unexpected register type: %s", r, ytype)
                        }
                    }
                }
                m.enc.evex.sae = m.enc.evex.sae or r.enc.evex.sae
                m.enc.evex.rounding = m.enc.evex.rounding or r.enc.evex.rounding
                m.enc.evex.zeroing = m.enc.evex.zeroing or r.enc.evex.zeroing
                reg_only.remove(k)
            }
            list = list.appending(m)
        }
        for r_1 in reg_only.values() {
            list = list.appending(r_1)
        }
        g.list = list
    }
}

// mergeWIG merges [E]VEX.W0 + [E]VEX.W1 into [E]VEX.WIG.
function merge_wig(ctx: &Context) {
    let merge_key = function(inst: &Instruction) -> string {
        return strings::join(([string]) { fmt::sprint(inst.args.length()), inst.enc.opbyte, inst.enc.opdigit, inst.enc.vex.p, inst.enc.vex.l, inst.enc.vex.m }, " ")
    }
    for g in ctx.groups {
        let mutable w0map = ({string: &Instruction})::new()
        let mutable w1map = ({string: &Instruction})::new()
        let mutable list = g.list[..<0]
        for inst_1 in g.list {
            {
                let w = inst_1.enc.vex.w
                when w is {
                    "evexW0" | "vexW0" => {
                        w0map[merge_key(inst_1)] = inst_1
                    }
                    "evexW1" | "vexW1" => {
                        w1map[merge_key(inst_1)] = inst_1
                    }
                    _ => {
                        log::fatalf("%s: unexpected vex.W: %s", inst_1, w)
                    }
                }
            }
        }
        for (k, w0) in w0map {
            let w1 = w1map[k]
            if w1 != nil {
                w0.enc.vex.w = strings::replace(w0.enc.vex.w, "W0", "WIG", 1)
                w1map.remove(k)
            }
            list = list.appending(w0)
        }
        for w1_1 in w1map.values() {
            list = list.appending(w1_1)
        }
        g.list = list
    }
}

// assignZforms initializes zform field of every instruction in ctx.
function assign_zforms(ctx: &Context) {
    for g in ctx.groups {
        for inst in g.list {
            let mutable parts: [string] = nil
            if inst.pset.is("EVEX") {
                parts = parts.appending("evex")
            }
            for arg in inst.args {
                parts = parts.appending(arg.zkind)
            }
            if inst.enc.opdigit != "" {
                parts = parts.appending("opdigit")
            }
            inst.zform = strings::join(parts, " ")
        }
    }
}

// sortGroups sorts each instruction group by opcode as well as instructions
// inside groups by special rules (see below).
//
// The order of instructions inside group determine ytab
// elements order inside ytabList.
//
// We want these rules to be satisfied:
//   - EVEX-encoded entries go after VEX-encoded entries.
//     This way, VEX forms are selected over EVEX variants.
//   - EVEX forms with SAE/RC must go before forms without them.
//     This helps to avoid problems with reg-reg instructions
//     that encode either of them in ModRM.R/M which causes
//     ambiguity in ytabList (more than 1 ytab can match args).
//     If first matching ytab has SAE/RC, problem will not occur.
//   - Memory argument position affects order.
//     Required to be in sync with XED encoder when there
//     are multiple choices of how to encode instruction.
function sort_groups(ctx: &Context) {
    sort::slice_stable(ctx.groups, function(i: integer, j: integer) -> boolean {
        return ctx.groups[i].opcode < ctx.groups[j].opcode
    })
    for g in ctx.groups {
        sort_inst_list(g.list)
    }
}

function sort_inst_list(insts: [&Instruction]) {
    let mutable order = ({&Instruction: string})::new()
    for inst in insts {
        let mutable enc_tag = 'a'
        if inst.pset.is("EVEX") {
            enc_tag = 'b'
        }
        let mutable mem_tag = 'a'
        {
            let index = inst.arg_index_by_zkind("reg/mem")
            if index != -1 {
                mem_tag = 'z' - (index as character)
            }
        }
        let mutable rcsae_tag = 'a'
        if not (inst.enc.evex.sae or inst.enc.evex.rounding) {
            rcsae_tag = 'b'
        }
        order[inst] = fmt::sprintf("%c%c%c %s", enc_tag, mem_tag, rcsae_tag, inst.ytype_list_string())
    }
    sort::slice_stable(insts, function(i: integer, j: integer) -> boolean {
        return order[insts[i]] < order[insts[j]]
    })
}

// addGoSuffixes splits some groups into several groups by introducing a suffix.
// For example, ANDN group becomes ANDNL and ANDNQ (ANDN becomes empty itself).
// Empty groups are removed.
function add_go_suffixes(mutable ctx: &Context) {
    let mutable opcode_suffix_matchers: {string: [string]} = nil
    {
        let op_xy = ([string]) { "VL=0", "X", "VL=1", "Y" }
        let op_xyz = ([string]) { "VL=0", "X", "VL=1", "Y", "VL=2", "Z" }
        let op_q = ([string]) { "REXW=1", "Q" }
        let op_lq = ([string]) { "REXW=0", "L", "REXW=1", "Q" }
        opcode_suffix_matchers = ({string: [string]}) { "VCVTPD2DQ": op_xy, "VCVTPD2PS": op_xy, "VCVTTPD2DQ": op_xy, "VCVTQQ2PS": op_xy, "VCVTUQQ2PS": op_xy, "VCVTPD2UDQ": op_xy, "VCVTTPD2UDQ": op_xy, "VFPCLASSPD": op_xyz, "VFPCLASSPS": op_xyz, "VCVTSD2SI": op_q, "VCVTTSD2SI": op_q, "VCVTTSS2SI": op_q, "VCVTSS2SI": op_q, "VCVTSD2USI": op_lq, "VCVTSS2USI": op_lq, "VCVTTSD2USI": op_lq, "VCVTTSS2USI": op_lq, "VCVTUSI2SD": op_lq, "VCVTUSI2SS": op_lq, "VCVTSI2SD": op_lq, "VCVTSI2SS": op_lq, "ANDN": op_lq, "BEXTR": op_lq, "BLSI": op_lq, "BLSMSK": op_lq, "BLSR": op_lq, "BZHI": op_lq, "MULX": op_lq, "PDEP": op_lq, "PEXT": op_lq, "RORX": op_lq, "SARX": op_lq, "SHLX": op_lq, "SHRX": op_lq }
    }
    let mutable new_groups = ({string: [&Instruction]})::new()
    for g in ctx.groups {
        let kv = opcode_suffix_matchers[g.opcode]
        if kv == nil {
            continue
        }
        let mutable list = g.list[..<0]
        for inst in g.list {
            let new_op = inst.opcode + inst.pset.match(kv...)
            if new_op != inst.opcode {
                inst.opcode = new_op
                new_groups[new_op] = new_groups[new_op].appending(inst)
            } else {
                list = list.appending(inst)
            }
        }
        g.list = list
    }
    let mutable groups = ctx.groups[..<0]
    for g_1 in ctx.groups {
        if g_1.list.length() != 0 {
            groups = groups.appending(g_1)
        }
    }
    for (op, insts) in new_groups {
        groups = groups.appending(&InstGroup { opcode: op, list: insts })
    }
    ctx.groups = groups
}

function print_tables(ctx: &Context) {
    write_tables(os::stdout, ctx)
}
