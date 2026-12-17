// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module armasm

import bytes
import fmt
import strings

let save_dot = strings::new_replacer(".F16", "_dot_F16", ".F32", "_dot_F32", ".F64", "_dot_F64", ".S32", "_dot_S32", ".U32", "_dot_U32", ".FXS", "_dot_S", ".FXU", "_dot_U", ".32", "_dot_32")

// GNUSyntax returns the GNU assembler syntax for the instruction, as defined by GNU binutils.
// This form typically matches the syntax defined in the ARM Reference Manual.
export function gnu_syntax(inst: Inst) -> string {
    let buf: bytes::Buffer = bytes::Buffer {}
    let mutable op = inst.op.string()
    op = save_dot.replace(op)
    op = strings::replace(op, ".", "", -1)
    op = strings::replace(op, "_dot_", ".", -1)
    op = strings::to_lower(op)
    buf.write_string(op)
    let mutable sep = " "
    for (i, arg) in inst.args {
        if arg == nil {
            break
        }
        let text = gnu_arg(&inst, i, arg)
        if text == "" {
            continue
        }
        buf.write_string(sep)
        sep = ", "
        buf.write_string(text)
    }
    return buf.string()
}

function gnu_arg(inst: &Inst, arg_index: integer, arg: Arg) -> string {
    when inst.op & ~(15 as Op) is {
        LDRD_EQ | LDREXD_EQ | STRD_EQ => {
            if arg_index == 1 {
                return ""
            }
        }
        STREXD_EQ => {
            if arg_index == 2 {
                return ""
            }
        }
    }
    when arg is {
        Imm as arg_1 => {
            when inst.op & ~(15 as Op) is {
                BKPT_EQ => {
                    return fmt::sprintf("%#04x", (arg_1 as uint32))
                }
                SVC_EQ => {
                    return fmt::sprintf("%#08x", (arg_1 as uint32))
                }
            }
            return fmt::sprintf("#%d", (arg_1 as int32))
        }
        ImmAlt as arg_1 => {
            return fmt::sprintf("#%d, %d", arg_1.val, arg_1.rot)
        }
        Mem as arg_1 => {
            let r = gnu_arg(inst, -1, arg_1.base)
            let mutable x = ""
            if arg_1.sign != 0 {
                x = ""
                if arg_1.sign < 0 {
                    x = "-"
                }
                x += gnu_arg(inst, -1, arg_1.index)
                if (arg_1.shift == SHIFT_LEFT) and (arg_1.count == 0) {
                } else if arg_1.shift == ROTATE_RIGHT_EXT {
                    x += ", rrx"
                } else {
                    x += fmt::sprintf(", %s #%d", strings::to_lower(arg_1.shift.string()), arg_1.count)
                }
            } else {
                x = fmt::sprintf("#%d", arg_1.offset)
            }
            when arg_1.mode is {
                ADDR_OFFSET => {
                    if x == "#0" {
                        return fmt::sprintf("[%s]", r)
                    }
                    return fmt::sprintf("[%s, %s]", r, x)
                }
                ADDR_PRE_INDEX => {
                    return fmt::sprintf("[%s, %s]!", r, x)
                }
                ADDR_POST_INDEX => {
                    return fmt::sprintf("[%s], %s", r, x)
                }
                ADDR_LDM => {
                    if x == "#0" {
                        return r
                    }
                }
                ADDR_LDM_WB => {
                    if x == "#0" {
                        return r + "!"
                    }
                }
            }
            return fmt::sprintf("[%s Mode(%d) %s]", r, (arg_1.mode as integer), x)
        }
        PCRel as arg_1 => {
            return fmt::sprintf(".%+#x", (arg_1 as int32) + 4)
        }
        Reg as arg_1 => {
            when inst.op & ~(15 as Op) is {
                LDREX_EQ => {
                    if arg_index == 0 {
                        return fmt::sprintf("r%d", (arg_1 as int32))
                    }
                }
            }
            when arg_1 is {
                R10 => {
                    return "sl"
                }
                R11 => {
                    return "fp"
                }
                R12 => {
                    return "ip"
                }
            }
        }
        RegList as arg_1 => {
            let buf: bytes::Buffer = bytes::Buffer {}
            fmt::fprintf(&buf, "{")
            let mutable sep = ""
            {
                let mutable i = 0
                while i < 16 {
                    if (arg_1 & (1 << (i as uint))) != 0 {
                        fmt::fprintf(&buf, "%s%s", sep, gnu_arg(inst, -1, (i as Reg)))
                        sep = ", "
                    }
                    i += 1
                }
            }
            fmt::fprintf(&buf, "}")
            return buf.string()
        }
        RegShift as arg_1 => {
            if (arg_1.shift == SHIFT_LEFT) and (arg_1.count == 0) {
                return gnu_arg(inst, -1, arg_1.reg)
            }
            if arg_1.shift == ROTATE_RIGHT_EXT {
                return gnu_arg(inst, -1, arg_1.reg) + ", rrx"
            }
            return fmt::sprintf("%s, %s #%d", gnu_arg(inst, -1, arg_1.reg), strings::to_lower(arg_1.shift.string()), arg_1.count)
        }
        RegShiftReg as arg_1 => {
            return fmt::sprintf("%s, %s %s", gnu_arg(inst, -1, arg_1.reg), strings::to_lower(arg_1.shift.string()), gnu_arg(inst, -1, arg_1.reg_count))
        }
    }
    return strings::to_lower(arg.string())
}
