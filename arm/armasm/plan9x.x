// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module armasm

import bytes
import encoding.binary
import fmt
import io
import math
import strings

// GoSyntax returns the Go assembler syntax for the instruction.
// The syntax was originally defined by Plan 9.
// The pc is the program counter of the instruction, used for expanding
// PC-relative addresses into absolute ones.
// The symname function queries the symbol table for the program
// being disassembled. Given a target address it returns the name and base
// address of the symbol containing the target, if any; otherwise it returns "", 0.
// The reader r should read from the text segment using text addresses
// as offsets; it is used to display pc-relative loads as constant loads.
export function go_syntax(inst: Inst, pc: uint64, mutable symname: (uint64) -> (string, uint64), text: io::ReaderAt) -> string {
    if symname == nil {
        symname = function(_: uint64) -> (string, uint64) {
            return ("", 0)
        }
    }
    let mutable args: [string] = nil
    for a in inst.args {
        if a == nil {
            break
        }
        args = args.appending(plan9_arg(&inst, pc, symname, a))
    }
    let mutable op = inst.op.string()
    when inst.op & ~(15 as Op) is {
        LDR_EQ | LDRB_EQ | LDRH_EQ | LDRSB_EQ | LDRSH_EQ | VLDR_EQ => {
            let (reg, _) = try_as<Reg>(inst.args[0])
            let (mem, _) = try_as<Mem>(inst.args[1])
            if ((inst.op & ~(15 as Op)) == LDR_EQ) and (reg == R15) and (mem.base == SP) and (mem.sign == 0) and (mem.mode == ADDR_POST_INDEX) {
                return fmt::sprintf("RET%s #%d", op[3..], mem.offset)
            }
            if (mem.base == PC) and (mem.sign == 0) and (mem.mode == ADDR_OFFSET) and (text != nil) {
                let addr = (pc as uint32) + 8 + (mem.offset as uint32)
                let buf = ([byte])::with_length(8)
                when inst.op & ~(15 as Op) is {
                    LDRB_EQ | LDRSB_EQ => {
                        {
                            let (_, err) = text.read_at(buf[..<1], (addr as int64))
                            if err != nil {
                                break
                            }
                        }
                        args[1] = fmt::sprintf("$%#x", buf[0])
                    }
                    LDRH_EQ | LDRSH_EQ => {
                        {
                            let (_, err_1) = text.read_at(buf[..<2], (addr as int64))
                            if err_1 != nil {
                                break
                            }
                        }
                        args[1] = fmt::sprintf("$%#x", binary::little_endian.uint16(buf))
                    }
                    LDR_EQ => {
                        {
                            let (_, err_2) = text.read_at(buf[..<4], (addr as int64))
                            if err_2 != nil {
                                break
                            }
                        }
                        let x = binary::little_endian.uint32(buf)
                        {
                            let (s, base) = symname((x as uint64))
                            if (s != "") and ((x as uint64) == base) {
                                args[1] = fmt::sprintf("$%s(SB)", s)
                            } else {
                                args[1] = fmt::sprintf("$%#x", x)
                            }
                        }
                    }
                    VLDR_EQ => {
                        when {
                            strings::has_prefix(args[0], "D") => {
                                {
                                    let (_, err_3) = text.read_at(buf, (addr as int64))
                                    if err_3 != nil {
                                        break
                                    }
                                }
                                args[1] = fmt::sprintf("$%f", math::float64frombits(binary::little_endian.uint64(buf)))
                            }
                            strings::has_prefix(args[0], "S") => {
                                {
                                    let (_, err_4) = text.read_at(buf[..<4], (addr as int64))
                                    if err_4 != nil {
                                        break
                                    }
                                }
                                args[1] = fmt::sprintf("$%f", math::float32frombits(binary::little_endian.uint32(buf)))
                            }
                            _ => {
                                panic(fmt::sprintf("wrong FP register: %v", inst))
                            }
                        }
                    }
                }
            }
        }
    }
    let mutable suffix = ""
    when inst.op & ~(15 as Op) is {
        PLD | PLI | PLD_W => {
            {
                let (mem_1, ok) = try_as<Mem>(inst.args[0])
                if ok {
                    (args[0], suffix) = mem_op_trans(mem_1)
                } else {
                    panic(fmt::sprintf("illegal instruction: %v", inst))
                }
            }
        }
        LDR_EQ | LDRB_EQ | LDRSB_EQ | LDRH_EQ | LDRSH_EQ | STR_EQ | STRB_EQ | STRH_EQ | VLDR_EQ | VSTR_EQ | LDREX_EQ | LDREXH_EQ | LDREXB_EQ => {
            {
                let (mem_2, ok_1) = try_as<Mem>(inst.args[1])
                if ok_1 {
                    (args[1], suffix) = mem_op_trans(mem_2)
                } else {
                    panic(fmt::sprintf("illegal instruction: %v", inst))
                }
            }
        }
        SWP_EQ | SWP_B_EQ | STREX_EQ | STREXB_EQ | STREXH_EQ => {
            {
                let (mem_3, ok_2) = try_as<Mem>(inst.args[2])
                if ok_2 {
                    (args[2], suffix) = mem_op_trans(mem_3)
                } else {
                    panic(fmt::sprintf("illegal instruction: %v", inst))
                }
            }
        }
    }
    {
        let (mutable i, mutable j) = (0, args.length() - 1)
        while i < j {
            (args[i], args[j]) = (args[j], args[i])
            (i, j) = (i + 1, j - 1)
        }
    }
    when inst.op & ~(15 as Op) is {
        SMLAWT_EQ | SMLAWB_EQ | MLA_EQ | MLA_S_EQ | MLS_EQ | SMMLA_EQ | SMMLS_EQ | SMLABB_EQ | SMLATB_EQ | SMLABT_EQ | SMLATT_EQ | SMLAD_EQ | SMLAD_X_EQ | SMLSD_EQ | SMLSD_X_EQ => {
            args = ([string]) { args[1], args[2], args[0], args[3] }
        }
    }
    when inst.op & ~(15 as Op) is {
        STREX_EQ | STREXB_EQ | STREXH_EQ | SWP_EQ | SWP_B_EQ => {
            args = ([string]) { args[1], args[0], args[2] }
        }
    }
    (op, args) = fp_trans(&inst, op, args)
    when inst.op & ~(15 as Op) is {
        MOV_EQ => {
            op = "MOVW" + op[3..]
        }
        LDR_EQ | MSR_EQ | MRS_EQ => {
            op = "MOVW" + op[3..] + suffix
        }
        VMRS_EQ | VMSR_EQ => {
            op = "MOVW" + op[4..] + suffix
        }
        LDRB_EQ | UXTB_EQ => {
            op = "MOVBU" + op[4..] + suffix
        }
        LDRSB_EQ => {
            op = "MOVBS" + op[5..] + suffix
        }
        SXTB_EQ => {
            op = "MOVBS" + op[4..] + suffix
        }
        LDRH_EQ | UXTH_EQ => {
            op = "MOVHU" + op[4..] + suffix
        }
        LDRSH_EQ => {
            op = "MOVHS" + op[5..] + suffix
        }
        SXTH_EQ => {
            op = "MOVHS" + op[4..] + suffix
        }
        STR_EQ => {
            op = "MOVW" + op[3..] + suffix
            (args[0], args[1]) = (args[1], args[0])
        }
        STRB_EQ => {
            op = "MOVB" + op[4..] + suffix
            (args[0], args[1]) = (args[1], args[0])
        }
        STRH_EQ => {
            op = "MOVH" + op[4..] + suffix
            (args[0], args[1]) = (args[1], args[0])
        }
        VSTR_EQ => {
            (args[0], args[1]) = (args[1], args[0])
        }
        _ => {
            op = op + suffix
        }
    }
    if args != nil {
        op += " " + strings::join(args, ", ")
    }
    return op
}

// assembler syntax for the various shifts.
// @x> is a lie; the assembler uses @> 0
// instead of @x> 1, but i wanted to be clear that it
// was a different operation (rotate right extended, not rotate right).
let plan9_shift = ([string]) { "<<", ">>", "->", "@>", "@x>" }

function plan9_arg(inst: &Inst, pc: uint64, symname: (uint64) -> (string, uint64), arg: Arg) -> string {
    when arg is {
        Endian => {
        }
        Imm as a => {
            return fmt::sprintf("$%d", (a as uint32))
        }
        Mem => {
        }
        PCRel as a => {
            let addr = (pc as uint32) + 8 + (a as uint32)
            {
                let (s, base) = symname((addr as uint64))
                if (s != "") and ((addr as uint64) == base) {
                    return fmt::sprintf("%s(SB)", s)
                }
            }
            return fmt::sprintf("%#x", addr)
        }
        Reg as a => {
            if a < 16 {
                return fmt::sprintf("R%d", (a as integer))
            }
        }
        RegList as a => {
            let buf: bytes::Buffer = bytes::Buffer {}
            let mutable start = -2
            let mutable end = -2
            fmt::fprintf(&buf, "[")
            let flush = function() {
                if start >= 0 {
                    if buf.len() > 1 {
                        fmt::fprintf(&buf, ",")
                    }
                    if start == end {
                        fmt::fprintf(&buf, "R%d", start)
                    } else {
                        fmt::fprintf(&buf, "R%d-R%d", start, end)
                    }
                    start = -2
                    end = -2
                }
            }
            {
                let mutable i = 0
                while i < 16 {
                    if (a & (1 << (i as uint))) != 0 {
                        if i == (end + 1) {
                            end += 1
                            i += 1
                            continue
                        }
                        start = i
                        end = i
                    } else {
                        flush()
                    }
                    i += 1
                }
            }
            flush()
            fmt::fprintf(&buf, "]")
            return buf.string()
        }
        RegShift as a => {
            return fmt::sprintf("R%d%s%d", (a.reg as integer), plan9_shift[a.shift], (a.count as integer))
        }
        RegShiftReg as a => {
            return fmt::sprintf("R%d%sR%d", (a.reg as integer), plan9_shift[a.shift], (a.reg_count as integer))
        }
    }
    return strings::to_upper(arg.string())
}

// convert memory operand from GNU syntax to Plan 9 syntax, for example,
// [r5] -> (R5)
// [r6, #4080] -> 0xff0(R6)
// [r2, r0, ror #1] -> (R2)(R0@>1)
// inst [r2, -r0, ror #1] -> INST.U (R2)(R0@>1)
// input:
//
//	a memory operand
//
// return values:
//
//	corresponding memory operand in Plan 9 syntax
//	.W/.P/.U suffix
function mem_op_trans(mem: Mem) -> (string, string) {
    let mutable suffix = ""
    when mem.mode is {
        ADDR_OFFSET | ADDR_LDM => {
        }
        ADDR_PRE_INDEX | ADDR_LDM_WB => {
            suffix = ".W"
        }
        ADDR_POST_INDEX => {
            suffix = ".P"
        }
    }
    let mutable off = ""
    if mem.offset != 0 {
        off = fmt::sprintf("%#x", mem.offset)
    }
    let base = fmt::sprintf("(R%d)", (mem.base as integer))
    let mutable index_1 = ""
    if mem.sign != 0 {
        let sign = ""
        if mem.sign < 0 {
            suffix += ".U"
        }
        let mutable shift = ""
        if mem.count != 0 {
            shift = fmt::sprintf("%s%d", plan9_shift[mem.shift], mem.count)
        }
        index_1 = fmt::sprintf("(%sR%d%s)", sign, (mem.index as integer), shift)
    }
    return (off + base + index_1, suffix)
}

struct GoFPInfo {
    op: Op,
    trans_args: [integer],
    gnu_name: string,
    go_name: string,
}

let fp_inst: [GoFPInfo] = ([GoFPInfo]) { GoFPInfo { op: VADD_EQ_F32, trans_args: ([integer]) { 2, 1, 0 }, gnu_name: "VADD", go_name: "ADDF" }, GoFPInfo { op: VADD_EQ_F64, trans_args: ([integer]) { 2, 1, 0 }, gnu_name: "VADD", go_name: "ADDD" }, GoFPInfo { op: VSUB_EQ_F32, trans_args: ([integer]) { 2, 1, 0 }, gnu_name: "VSUB", go_name: "SUBF" }, GoFPInfo { op: VSUB_EQ_F64, trans_args: ([integer]) { 2, 1, 0 }, gnu_name: "VSUB", go_name: "SUBD" }, GoFPInfo { op: VMUL_EQ_F32, trans_args: ([integer]) { 2, 1, 0 }, gnu_name: "VMUL", go_name: "MULF" }, GoFPInfo { op: VMUL_EQ_F64, trans_args: ([integer]) { 2, 1, 0 }, gnu_name: "VMUL", go_name: "MULD" }, GoFPInfo { op: VNMUL_EQ_F32, trans_args: ([integer]) { 2, 1, 0 }, gnu_name: "VNMUL", go_name: "NMULF" }, GoFPInfo { op: VNMUL_EQ_F64, trans_args: ([integer]) { 2, 1, 0 }, gnu_name: "VNMUL", go_name: "NMULD" }, GoFPInfo { op: VMLA_EQ_F32, trans_args: ([integer]) { 2, 1, 0 }, gnu_name: "VMLA", go_name: "MULAF" }, GoFPInfo { op: VMLA_EQ_F64, trans_args: ([integer]) { 2, 1, 0 }, gnu_name: "VMLA", go_name: "MULAD" }, GoFPInfo { op: VMLS_EQ_F32, trans_args: ([integer]) { 2, 1, 0 }, gnu_name: "VMLS", go_name: "MULSF" }, GoFPInfo { op: VMLS_EQ_F64, trans_args: ([integer]) { 2, 1, 0 }, gnu_name: "VMLS", go_name: "MULSD" }, GoFPInfo { op: VNMLA_EQ_F32, trans_args: ([integer]) { 2, 1, 0 }, gnu_name: "VNMLA", go_name: "NMULAF" }, GoFPInfo { op: VNMLA_EQ_F64, trans_args: ([integer]) { 2, 1, 0 }, gnu_name: "VNMLA", go_name: "NMULAD" }, GoFPInfo { op: VNMLS_EQ_F32, trans_args: ([integer]) { 2, 1, 0 }, gnu_name: "VNMLS", go_name: "NMULSF" }, GoFPInfo { op: VNMLS_EQ_F64, trans_args: ([integer]) { 2, 1, 0 }, gnu_name: "VNMLS", go_name: "NMULSD" }, GoFPInfo { op: VDIV_EQ_F32, trans_args: ([integer]) { 2, 1, 0 }, gnu_name: "VDIV", go_name: "DIVF" }, GoFPInfo { op: VDIV_EQ_F64, trans_args: ([integer]) { 2, 1, 0 }, gnu_name: "VDIV", go_name: "DIVD" }, GoFPInfo { op: VNEG_EQ_F32, trans_args: ([integer]) { 1, 0 }, gnu_name: "VNEG", go_name: "NEGF" }, GoFPInfo { op: VNEG_EQ_F64, trans_args: ([integer]) { 1, 0 }, gnu_name: "VNEG", go_name: "NEGD" }, GoFPInfo { op: VABS_EQ_F32, trans_args: ([integer]) { 1, 0 }, gnu_name: "VABS", go_name: "ABSF" }, GoFPInfo { op: VABS_EQ_F64, trans_args: ([integer]) { 1, 0 }, gnu_name: "VABS", go_name: "ABSD" }, GoFPInfo { op: VSQRT_EQ_F32, trans_args: ([integer]) { 1, 0 }, gnu_name: "VSQRT", go_name: "SQRTF" }, GoFPInfo { op: VSQRT_EQ_F64, trans_args: ([integer]) { 1, 0 }, gnu_name: "VSQRT", go_name: "SQRTD" }, GoFPInfo { op: VCMP_EQ_F32, trans_args: ([integer]) { 1, 0 }, gnu_name: "VCMP", go_name: "CMPF" }, GoFPInfo { op: VCMP_EQ_F64, trans_args: ([integer]) { 1, 0 }, gnu_name: "VCMP", go_name: "CMPD" }, GoFPInfo { op: VCMP_E_EQ_F32, trans_args: ([integer]) { 1, 0 }, gnu_name: "VCMP.E", go_name: "CMPF" }, GoFPInfo { op: VCMP_E_EQ_F64, trans_args: ([integer]) { 1, 0 }, gnu_name: "VCMP.E", go_name: "CMPD" }, GoFPInfo { op: VLDR_EQ, trans_args: ([integer]) { 1 }, gnu_name: "VLDR", go_name: "MOV" }, GoFPInfo { op: VSTR_EQ, trans_args: ([integer]) { 1 }, gnu_name: "VSTR", go_name: "MOV" }, GoFPInfo { op: VMOV_EQ_F32, trans_args: ([integer]) { 1, 0 }, gnu_name: "VMOV", go_name: "MOVF" }, GoFPInfo { op: VMOV_EQ_F64, trans_args: ([integer]) { 1, 0 }, gnu_name: "VMOV", go_name: "MOVD" }, GoFPInfo { op: VMOV_EQ32, trans_args: ([integer]) { 1, 0 }, gnu_name: "VMOV", go_name: "MOVW" }, GoFPInfo { op: VMOV_EQ, trans_args: ([integer]) { 1, 0 }, gnu_name: "VMOV", go_name: "MOVW" }, GoFPInfo { op: VCVT_EQ_F64_F32, trans_args: ([integer]) { 1, 0 }, gnu_name: "VCVT", go_name: "MOVFD" }, GoFPInfo { op: VCVT_EQ_F32_F64, trans_args: ([integer]) { 1, 0 }, gnu_name: "VCVT", go_name: "MOVDF" }, GoFPInfo { op: VCVT_EQ_F32_U32, trans_args: ([integer]) { 1, 0 }, gnu_name: "VCVT", go_name: "MOVWF.U" }, GoFPInfo { op: VCVT_EQ_F32_S32, trans_args: ([integer]) { 1, 0 }, gnu_name: "VCVT", go_name: "MOVWF" }, GoFPInfo { op: VCVT_EQ_S32_F32, trans_args: ([integer]) { 1, 0 }, gnu_name: "VCVT", go_name: "MOVFW" }, GoFPInfo { op: VCVT_EQ_U32_F32, trans_args: ([integer]) { 1, 0 }, gnu_name: "VCVT", go_name: "MOVFW.U" }, GoFPInfo { op: VCVT_EQ_F64_U32, trans_args: ([integer]) { 1, 0 }, gnu_name: "VCVT", go_name: "MOVWD.U" }, GoFPInfo { op: VCVT_EQ_F64_S32, trans_args: ([integer]) { 1, 0 }, gnu_name: "VCVT", go_name: "MOVWD" }, GoFPInfo { op: VCVT_EQ_S32_F64, trans_args: ([integer]) { 1, 0 }, gnu_name: "VCVT", go_name: "MOVDW" }, GoFPInfo { op: VCVT_EQ_U32_F64, trans_args: ([integer]) { 1, 0 }, gnu_name: "VCVT", go_name: "MOVDW.U" } }

// convert FP instructions from GNU syntax to Plan 9 syntax, for example,
// vadd.f32 s0, s3, s4 -> ADDF F0, S3, F2
// vsub.f64 d0, d2, d4 -> SUBD F0, F2, F4
// vldr s2, [r11] -> MOVF (R11), F1
// inputs: instruction name and arguments in GNU syntax
// return values: corresponding instruction name and arguments in Plan 9 syntax
function fp_trans(inst: &Inst, mutable op: string, mutable args: [string]) -> (string, [string]) {
    for fp in fp_inst {
        if (inst.op & ~(15 as Op)) == fp.op {
            op = strings::replace(op, ".F32", "", -1)
            op = strings::replace(op, ".F64", "", -1)
            op = strings::replace(op, ".S32", "", -1)
            op = strings::replace(op, ".U32", "", -1)
            op = strings::replace(op, ".32", "", -1)
            if (fp.op == VLDR_EQ) or (fp.op == VSTR_EQ) {
                when {
                    strings::has_prefix(args[fp.trans_args[0]], "D") => {
                        op = "MOVD" + op[fp.gnu_name.length()..]
                    }
                    strings::has_prefix(args[fp.trans_args[0]], "S") => {
                        op = "MOVF" + op[fp.gnu_name.length()..]
                    }
                    _ => {
                        panic(fmt::sprintf("wrong FP register: %v", inst))
                    }
                }
            } else {
                op = fp.go_name + op[fp.gnu_name.length()..]
            }
            for (ix, ri) in fp.trans_args {
                when {
                    strings::has_suffix(args[ri], "[1]") => {
                        break
                    }
                    strings::has_suffix(args[ri], "[0]") => {
                        args[ri] = strings::replace(args[ri], "[0]", "", -1)
                        {
                            args[ri] = "F" + args[ri][1..]
                        }
                    }
                    strings::has_prefix(args[ri], "D") => {
                        args[ri] = "F" + args[ri][1..]
                    }
                    strings::has_prefix(args[ri], "S") => {
                        if (assert_as<Reg>(inst.args[ix]) & 1) == 0 {
                            args[ri] = fmt::sprintf("F%d", (assert_as<Reg>(inst.args[ix]) - S0) / 2)
                        }
                    }
                    strings::has_prefix(args[ri], "$") => {
                        break
                    }
                    strings::has_prefix(args[ri], "R") => {
                        break
                    }
                    _ => {
                        panic(fmt::sprintf("wrong FP register: %v", inst))
                    }
                }
            }
            break
        }
    }
    return (op, args)
}
