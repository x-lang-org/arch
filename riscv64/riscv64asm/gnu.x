// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module riscv64asm

import strings

// GNUSyntax returns the GNU assembler syntax for the instruction, as defined by GNU binutils.
// This form typically matches the syntax defined in the RISC-V Instruction Set Manual. See
// https://github.com/riscv/riscv-isa-manual/releases/download/Ratified-IMAFDQC/riscv-spec-20191213.pdf
export function gnu_syntax(inst: Inst) -> string {
    let mutable has_vector_arg = false
    let mutable args: [string] = nil
    for a in inst.args {
        if a == nil {
            break
        }
        args = args.appending(strings::to_lower(a.string()))
        {
            let (r, ok) = try_as<Reg>(a)
            if ok {
                has_vector_arg = has_vector_arg or ((r >= V0) and (r <= V31))
            }
        }
    }
    if has_vector_arg {
        return gnu_vector_op(inst, args)
    }
    let mutable op = strings::to_lower(inst.op.string())
    label 'gnu_syntax_switch:
    when inst.op is {
        ADDI | ADDIW | ANDI | SLLI | SLLIW | SRAI | SRAIW | SRLI | SRLIW | XORI => {
            if inst.op == ADDI {
                if (assert_as<Reg>(inst.args[1]) == X0) and (assert_as<Reg>(inst.args[0]) != X0) {
                    op = "li"
                    args[1] = args[2]
                    args = args[..<args.length() - 1]
                    break
                }
                if assert_as<Simm>(inst.args[2]).imm == 0 {
                    if (assert_as<Reg>(inst.args[0]) == X0) and (assert_as<Reg>(inst.args[1]) == X0) {
                        op = "nop"
                        args = nil
                    } else {
                        op = "mv"
                        args = args[..<args.length() - 1]
                    }
                }
            }
            if (inst.op == ANDI) and (assert_as<Simm>(inst.args[2]).imm == 255) {
                op = "zext.b"
                args = args[..<args.length() - 1]
            }
            if (inst.op == ADDIW) and (assert_as<Simm>(inst.args[2]).imm == 0) {
                op = "sext.w"
                args = args[..<args.length() - 1]
            }
            if (inst.op == XORI) and (assert_as<Simm>(inst.args[2]).string() == "-1") {
                op = "not"
                args = args[..<args.length() - 1]
            }
        }
        ORI => {
            if assert_as<Reg>(inst.args[0]) == X0 {
                let mutable simm = assert_as<Simm>(inst.args[2])
                when simm.imm & 0b11111 is {
                    0 => {
                        op = "prefetch.i"
                    }
                    1 => {
                        op = "prefetch.r"
                    }
                    3 => {
                        op = "prefetch.w"
                    }
                    _ => {
                        break 'gnu_syntax_switch
                    }
                }
                simm.imm = simm.imm & ~(0b11111 as int32)
                args[0] = RegOffset { ofs_reg: assert_as<Reg>(inst.args[1]), ofs: simm }.string()
                args = args[..<args.length() - 2]
            }
        }
        ADD => {
            if assert_as<Reg>(inst.args[1]) == X0 {
                op = "mv"
                args[1] = args[2]
                args = args[..<args.length() - 1]
            }
        }
        BEQ => {
            if assert_as<Reg>(inst.args[1]) == X0 {
                op = "beqz"
                args[1] = args[2]
                args = args[..<args.length() - 1]
            }
        }
        BGE => {
            if assert_as<Reg>(inst.args[1]) == X0 {
                op = "bgez"
                args[1] = args[2]
                args = args[..<args.length() - 1]
            } else if assert_as<Reg>(inst.args[0]) == X0 {
                op = "blez"
                (args[0], args[1]) = (args[1], args[2])
                args = args[..<args.length() - 1]
            }
        }
        BLT => {
            if assert_as<Reg>(inst.args[1]) == X0 {
                op = "bltz"
                args[1] = args[2]
                args = args[..<args.length() - 1]
            } else if assert_as<Reg>(inst.args[0]) == X0 {
                op = "bgtz"
                (args[0], args[1]) = (args[1], args[2])
                args = args[..<args.length() - 1]
            }
        }
        BNE => {
            if assert_as<Reg>(inst.args[1]) == X0 {
                op = "bnez"
                args[1] = args[2]
                args = args[..<args.length() - 1]
            }
        }
        CSRRC => {
            if assert_as<Reg>(inst.args[0]) == X0 {
                op = "csrc"
                (args[0], args[1]) = (args[1], args[2])
                args = args[..<args.length() - 1]
            }
        }
        CSRRCI => {
            if assert_as<Reg>(inst.args[0]) == X0 {
                op = "csrci"
                (args[0], args[1]) = (args[1], args[2])
                args = args[..<args.length() - 1]
            }
        }
        CSRRS => {
            if assert_as<Reg>(inst.args[2]) == X0 {
                when assert_as<CSR>(inst.args[1]) is {
                    FCSR => {
                        op = "frcsr"
                        args = args[..<args.length() - 2]
                    }
                    FFLAGS => {
                        op = "frflags"
                        args = args[..<args.length() - 2]
                    }
                    FRM => {
                        op = "frrm"
                        args = args[..<args.length() - 2]
                    }
                    CYCLE => {
                        op = "rdcycle"
                        args = args[..<args.length() - 2]
                    }
                    INSTRET => {
                        op = "rdinstret"
                        args = args[..<args.length() - 2]
                    }
                    TIME => {
                        op = "rdtime"
                        args = args[..<args.length() - 2]
                    }
                    _ => {
                        op = "csrr"
                        args = args[..<args.length() - 1]
                    }
                }
            } else if assert_as<Reg>(inst.args[0]) == X0 {
                op = "csrs"
                (args[0], args[1]) = (args[1], args[2])
                args = args[..<args.length() - 1]
            }
        }
        CSRRSI => {
            if assert_as<Reg>(inst.args[0]) == X0 {
                op = "csrsi"
                (args[0], args[1]) = (args[1], args[2])
                args = args[..<args.length() - 1]
            }
        }
        CSRRW => {
            when assert_as<CSR>(inst.args[1]) is {
                FCSR => {
                    op = "fscsr"
                    if assert_as<Reg>(inst.args[0]) == X0 {
                        args[0] = args[2]
                        args = args[..<args.length() - 2]
                    } else {
                        args[1] = args[2]
                        args = args[..<args.length() - 1]
                    }
                }
                FFLAGS => {
                    op = "fsflags"
                    if assert_as<Reg>(inst.args[0]) == X0 {
                        args[0] = args[2]
                        args = args[..<args.length() - 2]
                    } else {
                        args[1] = args[2]
                        args = args[..<args.length() - 1]
                    }
                }
                FRM => {
                    op = "fsrm"
                    if assert_as<Reg>(inst.args[0]) == X0 {
                        args[0] = args[2]
                        args = args[..<args.length() - 2]
                    } else {
                        args[1] = args[2]
                        args = args[..<args.length() - 1]
                    }
                }
                CYCLE => {
                    if (assert_as<Reg>(inst.args[0]) == X0) and (assert_as<Reg>(inst.args[2]) == X0) {
                        op = "unimp"
                        args = nil
                    }
                }
                _ => {
                    if assert_as<Reg>(inst.args[0]) == X0 {
                        op = "csrw"
                        (args[0], args[1]) = (args[1], args[2])
                        args = args[..<args.length() - 1]
                    }
                }
            }
        }
        CSRRWI => {
            if assert_as<Reg>(inst.args[0]) == X0 {
                op = "csrwi"
                (args[0], args[1]) = (args[1], args[2])
                args = args[..<args.length() - 1]
            }
        }
        FENCE => {
            let fm = inst.enc >> 28
            let pred = assert_as<MemOrder>(inst.args[0]).string()
            let succ = assert_as<MemOrder>(inst.args[1]).string()
            if fm == 0b1000 {
                if (pred == "rw") and (succ == "rw") {
                    return "fence.tso"
                }
                return op
            }
            if (pred == "w") and (succ == "") {
                return "pause"
            }
            if (fm != 0) or (pred == "") or (succ == "") or ((pred == "iorw") and (succ == "iorw")) {
                return op
            }
        }
        FSGNJX_D => {
            if assert_as<Reg>(inst.args[1]) == assert_as<Reg>(inst.args[2]) {
                op = "fabs.d"
                args = args[..<args.length() - 1]
            }
        }
        FSGNJX_S => {
            if assert_as<Reg>(inst.args[1]) == assert_as<Reg>(inst.args[2]) {
                op = "fabs.s"
                args = args[..<args.length() - 1]
            }
        }
        FSGNJ_D => {
            if assert_as<Reg>(inst.args[1]) == assert_as<Reg>(inst.args[2]) {
                op = "fmv.d"
                args = args[..<args.length() - 1]
            }
        }
        FSGNJ_S => {
            if assert_as<Reg>(inst.args[1]) == assert_as<Reg>(inst.args[2]) {
                op = "fmv.s"
                args = args[..<args.length() - 1]
            }
        }
        FSGNJN_D => {
            if assert_as<Reg>(inst.args[1]) == assert_as<Reg>(inst.args[2]) {
                op = "fneg.d"
                args = args[..<args.length() - 1]
            }
        }
        FSGNJN_S => {
            if assert_as<Reg>(inst.args[1]) == assert_as<Reg>(inst.args[2]) {
                op = "fneg.s"
                args = args[..<args.length() - 1]
            }
        }
        JAL => {
            if assert_as<Reg>(inst.args[0]) == X0 {
                op = "j"
                args[0] = args[1]
                args = args[..<args.length() - 1]
            } else if assert_as<Reg>(inst.args[0]) == X1 {
                op = "jal"
                args[0] = args[1]
                args = args[..<args.length() - 1]
            }
        }
        JALR => {
            if (assert_as<Reg>(inst.args[0]) == X1) and (assert_as<RegOffset>(inst.args[1]).ofs.imm == 0) {
                args[0] = assert_as<RegOffset>(inst.args[1]).ofs_reg.string()
                args = args[..<args.length() - 1]
            }
            if assert_as<Reg>(inst.args[0]) == X0 {
                if (assert_as<RegOffset>(inst.args[1]).ofs_reg == X1) and (assert_as<RegOffset>(inst.args[1]).ofs.imm == 0) {
                    op = "ret"
                    args = nil
                } else if assert_as<RegOffset>(inst.args[1]).ofs.imm == 0 {
                    op = "jr"
                    args[0] = assert_as<RegOffset>(inst.args[1]).ofs_reg.string()
                    args = args[..<args.length() - 1]
                } else {
                    op = "jr"
                    args[0] = assert_as<RegOffset>(inst.args[1]).string()
                    args = args[..<args.length() - 1]
                }
            }
        }
        SLTIU => {
            if assert_as<Simm>(inst.args[2]).string() == "1" {
                op = "seqz"
                args = args[..<args.length() - 1]
            }
        }
        SLT => {
            if assert_as<Reg>(inst.args[1]) == X0 {
                op = "sgtz"
                args[1] = args[2]
                args = args[..<args.length() - 1]
            } else if assert_as<Reg>(inst.args[2]) == X0 {
                op = "sltz"
                args = args[..<args.length() - 1]
            }
        }
        SLTU => {
            if assert_as<Reg>(inst.args[1]) == X0 {
                op = "snez"
                args[1] = args[2]
                args = args[..<args.length() - 1]
            }
        }
        SUB => {
            if assert_as<Reg>(inst.args[1]) == X0 {
                op = "neg"
                args[1] = args[2]
                args = args[..<args.length() - 1]
            }
        }
        SUBW => {
            if assert_as<Reg>(inst.args[1]) == X0 {
                op = "negw"
                args[1] = args[2]
                args = args[..<args.length() - 1]
            }
        }
        VSETVLI | VSETIVLI => {
            (args[0], args[2]) = (args[2], strings::replace_all(args[0], " ", ""))
        }
        VSETVL => {
            (args[0], args[2]) = (args[2], args[0])
        }
    }
    if args != nil {
        op += " " + strings::join(args, ",")
    }
    return op
}

function gnu_vector_op(inst: Inst, mutable args: [string]) -> string {
    let mutable raw_args = inst.args[..]
    let mutable mask: string = ""
    let mutable op: string = ""
    if (inst.enc & (1 << 25)) == 0 {
        if implicit_mask(inst.op) {
            mask = "v0"
        } else {
            mask = "v0.t"
            args = args[1..]
            raw_args = raw_args[1..]
        }
    }
    if args.length() > 1 {
        if ((inst.enc & 0x7f) == 0x7) or ((inst.enc & 0x7f) == 0x27) {
            if args.length() >= 2 {
                (args[0], args[args.length() - 1]) = (args[args.length() - 1], args[0])
            }
            op = pseudo_rvv_load(inst.op)
        } else {
            (op, args) = pseudo_rvv_arith(inst.op, raw_args, args)
            if args.length() == 3 {
                if ima_or_fma(inst.op) {
                    (args[0], args[2]) = (args[2], args[0])
                } else {
                    (args[0], args[1], args[2]) = (args[2], args[0], args[1])
                }
            } else if args.length() == 2 {
                (args[0], args[1]) = (args[1], args[0])
            }
        }
    }
    if mask != "" {
        args = args.appending(mask)
    }
    if op == "" {
        op = inst.op.string()
    }
    op = strings::to_lower(op)
    return op + " " + strings::join(args, ",")
}
