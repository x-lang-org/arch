// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module arm64asm

import fmt
import math
import strconv
import strings

// sveGoSyntax renders an SVE instruction in Go assembler syntax.
//
// Two things differ from the GNU spelling. The mnemonic is the Go assembler's,
// which is data (sveOpGo). The operands are in the reverse order except for
// stores, whose ARM mnemonics all start with ST.
function sve_go_syntax(inst: Inst) -> string {
    let mutable args: [string] = nil
    for a in inst.args {
        if a == nil {
            break
        }
        args = args.appending(sve_go_arg(a))
    }
    if not strings::has_prefix(inst.op.string(), "ST") {
        {
            let (mutable i, mutable j) = (0, args.length() - 1)
            while i < j {
                (args[i], args[j]) = (args[j], args[i])
                (i, j) = (i + 1, j - 1)
            }
        }
    }
    let op = sve_op_go[inst.op - SVE_OP_BASE]
    if args.length() == 0 {
        return op
    }
    return op + " " + strings::join(args, ", ")
}

// goArrangement converts an ARM arrangement spelling to the Go assembler's: ARM
// writes the lane count first ("4S"), Go writes it last ("S4"). SVE's own
// arrangements are single letters and pass through.
function go_arrangement(a: Arrangement) -> string {
    let s = a.string()
    if s == "" {
        return s
    }
    if s[0] == '/' {
        return "." + s[1..]
    }
    let mutable i = 1
    while (i < s.length()) and (s[i] >= '0') and (s[i] <= '9') {
        i += 1
    }
    return "." + s[i..] + s[1..<i]
}

// goReg spells a register in Go assembler syntax.
//
// The Go assembler reserves R18 and R28 and names them R18_PLATFORM and g, and
// rejects the numeric spellings ("illegal or missing addressing mode for symbol
// R18"). plan9gpr, which the other instructions use, still writes the numeric
// forms, so SVE spells them itself to keep its output assemblable. The zero
// register is spelled ZR by plan9gpr, never R31.
function go_reg(r: Reg) -> string {
    if is_gpr(r) {
        when (r as uint16) & 31 is {
            18 => {
                return "R18_PLATFORM"
            }
            28 => {
                return "g"
            }
        }
        return plan9gpr(r)
    }
    if (B0 <= r) and (r <= Q31) {
        return fmt::sprintf("V%d", (r as uint16) & 31)
    }
    return r.string()
}

// sveGoArg renders one Arg in Go syntax. One case per Arg type the SVE tables
// produce; the memory cases all share Go's "<index-or-offset>(<base>)" shape.
function sve_go_arg(arg: Arg) -> string {
    when arg is {
        Reg as a => {
            return go_reg(a)
        }
        RegSP as a => {
            if ((a as uint16) & 31) == 31 {
                return "RSP"
            }
            return go_reg((a as Reg))
        }
        RegisterWithArrangement as a => {
            let (n, rng) = list_count(a.cnt)
            let mutable s = go_reg(a.r) + go_arrangement(a.a)
            if n == 0 {
                return s
            }
            let (base, size) = (file_base(a.r), file_size(a.r))
            let at = function(i: integer) -> string {
                let cur = base + (((((a.r as uint16) - (base as uint16)) + (i as uint16)) % size) as Reg)
                return go_reg(cur) + go_arrangement(a.a)
            }
            if rng {
                return "[" + at(0) + "-" + at((n as integer) - 1) + "]"
            }
            let mutable parts = ([string])::with_length(n)
            for i_1 in 0..<parts.length() {
                parts[i_1] = at(i_1)
            }
            return "[" + strings::join(parts, ", ") + "]"
        }
        RegisterWithArrangementAndIndex as a => {
            return fmt::sprintf("%s%s[%d]", go_reg(a.r), go_arrangement(a.a), a.index)
        }
        Imm64 as a => {
            if not a.decimal {
                return fmt::sprintf("$%d", a.imm)
            }
            return fmt::sprintf("$%d", (a.imm as int64))
        }
        ImmSigned as a => {
            return fmt::sprintf("$%d", (a as int64))
        }
        SveZeroFP => {
            return "$(0.0)"
        }
        Imm_fp as a => {
            let mutable v = math::ldexp(((16 + (a.pre as int64)) as float) / 16, (a.exp as integer))
            if a.s != 0 {
                v = -v
            }
            let mutable s_1 = strconv::format_float(v, 'g', -1, 64)
            if not strings::contains_any(s_1, ".eE") {
                s_1 += ".0"
            }
            return "$(" + s_1 + ")"
        }
        Imm_prfop as a => {
            return a.string()
        }
        VLGroup as a => {
            return fmt::sprintf("VLx%d", (a as uint8))
        }
        MemImmediate as a => {
            if a.imm == 0 {
                return fmt::sprintf("(%s)", sve_go_arg(a.base))
            }
            return fmt::sprintf("%d(%s)", a.imm, sve_go_arg(a.base))
        }
        MemScaledVL as a => {
            if a.imm < 0 {
                return fmt::sprintf("(-VL*%d)(%s)", -a.imm, sve_go_arg(a.base))
            }
            return fmt::sprintf("(VL*%d)(%s)", a.imm, sve_go_arg(a.base))
        }
        MemVectorBase as a => {
            if a.imm == 0 {
                return fmt::sprintf("(%s%s)", go_reg(a.base), go_arrangement(a.arr))
            }
            return fmt::sprintf("%d(%s%s)", a.imm, go_reg(a.base), go_arrangement(a.arr))
        }
        MemExtend as a => {
            return fmt::sprintf("(%s)(%s)", go_index(a.index, 0, a.extend, a.amount), sve_go_arg(a.base))
        }
        MemVectorIndex as a => {
            return fmt::sprintf("(%s)(%s)", go_index(a.index, a.idx_arr, a.extend, a.amount), go_mem_base(a.base, a.base_arr))
        }
    }
    return strings::to_upper(arg.string())
}

// goMemBase spells a memory base. A general-purpose base is "a GPR where 31 is
// the stack pointer", so it goes through the RegSP spelling; a vector base keeps
// its arrangement.
function go_mem_base(r: Reg, arr: Arrangement) -> string {
    if is_gpr(r) {
        return sve_go_arg((r as RegSP))
    }
    return go_reg(r) + go_arrangement(arr)
}

// goIndex spells a memory index in Go syntax: the register, then its arrangement
// and extend as a dotted suffix, then the shift as "<<n". Go writes an extended
// GPR index the same way the base+extend forms elsewhere in plan9x.go do.
function go_index(r: Reg, arr: Arrangement, ext: ExtShift, amt: uint8) -> string {
    let mutable s = go_reg(r) + go_arrangement(arr)
    if (ext != (0 as ExtShift)) and (ext != LSL_1) {
        s += "." + ext.string()
    }
    if amt != 0 {
        s += fmt::sprintf("<<%d", amt)
    }
    return s
}
