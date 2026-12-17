// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module xeddata

import errors
import strings

// OperandVisibility describes operand visibility in XED terms.
export type OperandVisibility = integer

// VisExplicit is a default operand visibility.
// Explicit operand is "real" kind of operands that
// is shown in syntax and can be specified by the programmer.
export const VIS_EXPLICIT: OperandVisibility = 0
// VisImplicit is for fixed arg (like EAX); usually shown in syntax.
export const VIS_IMPLICIT: OperandVisibility = 1
// VisSuppressed is like VisImplicit, but not shown in syntax.
// In some very rare exceptions, they are also shown in syntax string.
export const VIS_SUPPRESSED: OperandVisibility = 2
// VisEcond is encoder-only conditions. Can be ignored.
export const VIS_ECOND: OperandVisibility = 3

// Operand holds data that is encoded inside
// instruction's "OPERANDS" field.
//
// Use NewOperand function to decode operand fields into Operand object.
export struct Operand {
    export name: string `json:"Name"`,
    export action: string `json:"Action"`,
    export width: string `json:"Width"`,
    export xtype: string `json:"Xtype"`,
    export attributes: {string: boolean} `json:"Attributes"`,
    export visibility: OperandVisibility `json:"Visibility"`,
}

let xed_visibilities = ({string: OperandVisibility}) { "EXPL": VIS_EXPLICIT, "IMPL": VIS_IMPLICIT, "SUPP": VIS_SUPPRESSED, "ECOND": VIS_ECOND }

// NewOperand decodes operand string.
//
// See "$XED/pysrc/opnds.py" to learn about fields format
// and valid combinations.
//
// Requires database with xtypes, widths, and extraWidths info.
export function new_operand(db: &Database, s: string) -> (&Operand, Error) {
    if db.widths == nil {
        return (nil, errors::new("Database.widths is nil"))
    }
    if db.extra_widths == nil {
        return (nil, errors::new("Database.extraWidths is nil"))
    }
    let fields = strings::split(s, ":")
    when fields.length() is {
        0 => {
            return (nil, errors::new("empty operand fields string"))
        }
        1 => {
            return (&Operand { name: fields[0] }, nil)
        }
    }
    let mutable op: Operand = Operand {}
    op.name = fields[0]
    op.action = fields[1]
    let mutable w: string = ""
    for f in fields[2..] {
        if (db.widths[f] != nil) and (w == "") {
            w = f
        } else {
            {
                let (vis, ok) = xed_visibilities[f]
                if ok {
                    op.visibility = vis
                } else {
                    {
                        let xtype = db.xtypes[f]
                        if xtype != nil {
                            op.xtype = f
                        } else {
                            if op.attributes == nil {
                                op.attributes = ({string: boolean})::new()
                            }
                            op.attributes[f] = true
                        }
                    }
                }
            }
        }
    }
    if w == "" {
        if op.nonterminal_name() {
            if strings::has_prefix(op.name_lhs(), "REG") {
                let rhs = op.name_rhs()
                if strings::has_prefix(rhs, "XED_REG_") {
                    w = db.extra_widths[rhs]
                } else if strings::has_suffix(rhs, "()") {
                    w = db.extra_widths[rhs]
                }
            }
        } else {
            w = db.extra_widths[op.name]
        }
    }
    if w != "" {
        op.width = w
        if (op.xtype == "") and (db.widths[w] != nil) {
            op.xtype = db.widths[w].xtype
        }
    }
    return (&op, nil)
}

// NonterminalName returns true if op.Name consist
// of LHS and RHS parts.
//
// RHS is non-terminal name lookup function expression.
// Example: "REG0=GPRv()" has "GPRv()" name lookup function.
export function (op: &Operand).nonterminal_name() -> boolean {
    return strings::contains(op.name, "=")
}

// NameLHS returns left hand side part of the non-terminal name.
// Example: NameLHS("REG0=GPRv()") => "REG0".
export function (op: &Operand).name_lhs() -> string {
    let (lhs, _, _) = strings::cut(op.name, "=")
    return lhs
}

// NameRHS returns right hand side part of the non-terminal name.
// Example: NameLHS("REG0=GPRv()") => "GPRv()".
export function (op: &Operand).name_rhs() -> string {
    let (_, rhs, _) = strings::cut(op.name, "=")
    return rhs
}

// IsVisible returns true for operands that are usually
// shown in syntax strings.
export function (op: &Operand).is_visible() -> boolean {
    return (op.visibility == VIS_EXPLICIT) or (op.visibility == VIS_IMPLICIT)
}
