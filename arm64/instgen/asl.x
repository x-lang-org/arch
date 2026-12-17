// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// The decode pseudocode of an iclass can declare a word invalid on a field that
// the form's row in the decoder tables leaves free. The row of PRFB with a scalar
// index matches any Rm, so 0x841fde84 (Rm = 31) would decode as
// prfb pldl3keep, p7, [x20, xzr]. Its pseudocode says
//
//	if Rm == '11111' then EndOfDecode(Decode_UNDEF); end;
//
// This file compiles each such condition into a test of the word, here
// w&0x1f0000 == 0x1f0000. Forms with the same conditions share a class, whose
// number goes in the reject field of their sveForms rows, and the generated
// sveRejected runs the class's tests. instgen stops on a condition it cannot
// compile.

module main

import fmt
import regexp
import sort
import strconv
import strings
import "golang.org/x/arch/arm64/instgen/xmlspec"

// aslMaxVL is the maximum vector length, in bits, that the conditions on
// MaxImplementedAnyVL are evaluated against: the largest that SVE allows.
const ASL_MAX_VL = 2048

// A statement "if cond then body end;", with the body running to the end of
// the statement or to the next elsif or else. The pseudocode is not parsed
// as a language; the statements that matter all have this shape, and the
// expression form "let x = if c then a else b;" has no reject in its body
// and falls out at the next step.
let re_asl_if = regexp::must_compile("(?s)\\bif\\s+(.+?)\\s+then\\s*(.*?)(?:\\bend;|\\belsif\\b|\\belse\\b)")
// A body declares the instance invalid if it ends the decode.
let re_asl_reject = regexp::must_compile("EndOfDecode\\s*\\(|\\bUNDEFINED\\b")
let re_asl_nested = regexp::must_compile("\\bif\\b")
// A local alias for a field or a concatenation of fields, which is how the
// narrowing instructions name tszh::tszl.
let re_asl_let = regexp::must_compile("let\\s+(\\w+)\\s*:\\s*bits\\(\\d+\\)\\s*=\\s*([\\w:\\[\\]]+)\\s*;")

// rejectConditions returns the conditions in the decode pseudocode that end the
// decode, each with its white space normalized. It is an error if a statement
// that ends the decode is not directly inside such an if: in an elsif or else
// branch, or inside a nested if, which the pattern above would drop or truncate.
function reject_conditions(decode: string) -> ([string], Error) {
    let mutable out: [string] = nil
    for m in re_asl_if.find_all_string_submatch(decode, -1) {
        if not re_asl_reject.match_string(m[2]) {
            continue
        }
        if re_asl_nested.match_string(m[2]) {
            return (nil, fmt::errorf("a reject inside a nested if: %q", m[0]))
        }
        out = out.appending(strings::join(strings::fields(m[1]), " "))
    }
    {
        let n = re_asl_reject.find_all_string(decode, -1).length()
        if n != out.length() {
            return (nil, fmt::errorf("%d statements end the decode and %d of them are directly inside an if", n, out.length()))
        }
    }
    return (out, nil)
}

// aslBits is a value made of bits of the instruction word, most significant
// first: aslBits{23, 22} is the field size.
type AslBits = [integer]

// aslNode is a boolean expression over the instruction word.
interface AslNode {
    private function asl_node()
}

type AslConst = boolean
// aslMatch is w&mask == value, or w&mask != value if ne is set.
struct AslMatch {
    mask: uint32,
    value: uint32,
    ne: boolean,
}
struct AslNot {
    x: AslNode,
}
type AslAnd = [AslNode]
type AslOr = [AslNode]

function (self_recv: AslConst).asl_node() {
}

function (self_recv: AslMatch).asl_node() {
}

function (self_recv: AslNot).asl_node() {
}

function (self_recv: AslAnd).asl_node() {
}

function (self_recv: AslOr).asl_node() {
}

function mk_not(mutable x: AslNode) -> AslNode {
    when x is {
        AslConst as x_1 => {
            return not x_1
        }
        AslMatch as x_1 => {
            x_1.ne = not x_1.ne
            return x_1
        }
        AslNot as x_1 => {
            return x_1.x
        }
    }
    return AslNot { x: x }
}

function mk_and(xs: [AslNode]...) -> AslNode {
    let mutable out: AslAnd = nil
    for x in xs {
        when x is {
            AslConst as x_1 => {
                if not x_1 {
                    return (false as AslConst)
                }
            }
            AslAnd as x_1 => {
                out = out.extend(x_1)
            }
            _ => {
                let x_1 = x
                out = out.appending(x_1)
            }
        }
    }
    when out.length() is {
        0 => {
            return (true as AslConst)
        }
        1 => {
            return out[0]
        }
    }
    return out
}

function mk_or(xs: [AslNode]...) -> AslNode {
    let mutable out: AslOr = nil
    for x in xs {
        when x is {
            AslConst as x_1 => {
                if x_1 {
                    return (true as AslConst)
                }
            }
            AslOr as x_1 => {
                out = out.extend(x_1)
            }
            _ => {
                let x_1 = x
                out = out.appending(x_1)
            }
        }
    }
    when out.length() is {
        0 => {
            return (false as AslConst)
        }
        1 => {
            return out[0]
        }
    }
    return out
}

struct AslTok {
    kind: byte,
    text: string,
}

let re_asl_tok = regexp::must_compile("^(?:([A-Za-z_]\\w*)|(\\d+)|'([01x]*)'|(::|&&|\\|\\||==|!=|<=|>=|[<>!(){}\\[\\],:]))")

function asl_lex(mutable s: string) -> ([AslTok], Error) {
    let mutable toks: [AslTok] = nil
    {
        s = strings::trim_space(s)
        while s != "" {
            let m = re_asl_tok.find_string_submatch(s)
            if m == nil {
                return (nil, fmt::errorf("unexpected %q", s))
            }
            when {
                (m[1] != "") => {
                    toks = toks.appending(AslTok { kind: 'i', text: m[1] })
                }
                (m[2] != "") => {
                    toks = toks.appending(AslTok { kind: 'n', text: m[2] })
                }
                (m[4] != "") => {
                    toks = toks.appending(AslTok { kind: 'p', text: m[4] })
                }
                _ => {
                    toks = toks.appending(AslTok { kind: 'b', text: m[3] })
                }
            }
            s = s[m[0].length()..]
            s = strings::trim_space(s)
        }
    }
    return (toks, nil)
}

struct AslParser {
    toks: [AslTok],
    pos: integer,
    fields: {string: xmlspec::IRField},
    aliases: {string: AslBits},
}

function (p: &AslParser).peek() -> AslTok {
    if p.pos < p.toks.length() {
        return p.toks[p.pos]
    }
    return AslTok {}
}

function (mutable p: &AslParser).next() -> AslTok {
    let t = p.peek()
    if p.pos < p.toks.length() {
        p.pos += 1
    }
    return t
}

function (mutable p: &AslParser).punct(s: string) -> boolean {
    {
        let t = p.peek()
        if (t.kind == 'p') and (t.text == s) {
            p.pos += 1
            return true
        }
    }
    return false
}

function (p: &AslParser).expect(s: string) -> Error {
    if not p.punct(s) {
        return fmt::errorf("expected %q, found %q", s, p.peek().text)
    }
    return nil
}

// compileCondition parses one condition, which has this grammar:
//
//	or      = and { "||" and }
//	and     = unary { "&&" unary }
//	unary   = "!" unary | "(" or ")" | atom
//	atom    = field "==" bits | field "!=" bits | field "IN" "{" bits {"," bits} "}"
//	        | "IsFeatureImplemented" "(" name ")" | "Have" name "(" ")"
//	        | "MaxImplementedAnyVL" "(" ")" relop number
//	field   = term { "::" term }
//	term    = name [ "[" hi [ ":" lo ] "]" ]
//
// A name is a box of the register diagram, or an alias that the pseudocode binds
// with "let name : bits(n) = field;". A bits literal may contain x, for a bit
// that does not matter.
//
// Every feature is taken to be implemented, as objdump and llvm-mc assume, and
// the maximum vector length to be aslMaxVL, so the tests of features and of
// MaxImplementedAnyVL never reject. A disassembler reads other machines'
// binaries, so it must not refuse an instruction that this machine lacks.
function compile_condition(cond: string, fields: {string: xmlspec::IRField}, aliases: {string: AslBits}) -> (AslNode, Error) {
    let (toks, mutable err) = asl_lex(cond)
    if err != nil {
        return (nil, err)
    }
    let p = &AslParser { toks: toks, fields: fields, aliases: aliases }
    let (n, _tmp) = p.or()
    err = _tmp
    if err != nil {
        return (nil, err)
    }
    {
        let t = p.peek()
        if t.kind != 0 {
            return (nil, fmt::errorf("unexpected %q after the condition", t.text))
        }
    }
    return (n, nil)
}

function (p: &AslParser).or() -> (AslNode, Error) {
    let mutable xs: [AslNode] = nil
    loop {
        let (x, err) = p.and()
        if err != nil {
            return (nil, err)
        }
        xs = xs.appending(x)
        if not p.punct("||") {
            return (mk_or(xs...), nil)
        }
    }
}

function (p: &AslParser).and() -> (AslNode, Error) {
    let mutable xs: [AslNode] = nil
    loop {
        let (x, err) = p.unary()
        if err != nil {
            return (nil, err)
        }
        xs = xs.appending(x)
        if not p.punct("&&") {
            return (mk_and(xs...), nil)
        }
    }
}

function (p: &AslParser).unary() -> (AslNode, Error) {
    if p.punct("!") {
        let (x, err) = p.unary()
        if err != nil {
            return (nil, err)
        }
        return (mk_not(x), nil)
    }
    if p.punct("(") {
        let (x_1, err_1) = p.or()
        if err_1 != nil {
            return (nil, err_1)
        }
        {
            let err_2 = p.expect(")")
            if err_2 != nil {
                return (nil, err_2)
            }
        }
        return (x_1, nil)
    }
    return p.atom()
}

function (p: &AslParser).atom() -> (AslNode, Error) {
    let t = p.peek()
    if t.kind != 'i' {
        return (nil, fmt::errorf("expected a condition, found %q", t.text))
    }
    {
        let n = p.pos + 1
        if (n < p.toks.length()) and (p.toks[n].kind == 'p') and (p.toks[n].text == "(") {
            return p.call()
        }
    }
    let (bits, err) = p.field()
    if err != nil {
        return (nil, err)
    }
    let op = p.next()
    when {
        ((op.kind == 'p') and ((op.text == "==") or (op.text == "!="))) => {
            let lit = p.next()
            if lit.kind != 'b' {
                return (nil, fmt::errorf("expected a bit pattern after %s, found %q", op.text, lit.text))
            }
            let (m, err_1) = asl_pattern(bits, lit.text)
            if err_1 != nil {
                return (nil, err_1)
            }
            if op.text == "!=" {
                return (mk_not(m), nil)
            }
            return (m, nil)
        }
        ((op.kind == 'i') and (op.text == "IN")) => {
            {
                let err_2 = p.expect("{")
                if err_2 != nil {
                    return (nil, err_2)
                }
            }
            let mutable alts: [AslNode] = nil
            loop {
                let lit_1 = p.next()
                if lit_1.kind != 'b' {
                    return (nil, fmt::errorf("expected a bit pattern in the set, found %q", lit_1.text))
                }
                let (m_1, err_3) = asl_pattern(bits, lit_1.text)
                if err_3 != nil {
                    return (nil, err_3)
                }
                alts = alts.appending(m_1)
                if p.punct(",") {
                    continue
                }
                {
                    let err_4 = p.expect("}")
                    if err_4 != nil {
                        return (nil, err_4)
                    }
                }
                return (mk_or(alts...), nil)
            }
        }
    }
    return (nil, fmt::errorf("expected ==, != or IN after a field, found %q", op.text))
}

// call handles the predicates that do not depend on the word.
function (p: &AslParser).call() -> (AslNode, Error) {
    let name = p.next().text
    p.next()
    when {
        (name == "IsFeatureImplemented") => {
            {
                let t = p.next()
                if (t.kind != 'i') or not strings::has_prefix(t.text, "FEAT_") {
                    return (nil, fmt::errorf("IsFeatureImplemented of %q", t.text))
                }
            }
            {
                let err = p.expect(")")
                if err != nil {
                    return (nil, err)
                }
            }
            return ((true as AslConst), nil)
        }
        strings::has_prefix(name, "Have") => {
            {
                let err_1 = p.expect(")")
                if err_1 != nil {
                    return (nil, err_1)
                }
            }
            return ((true as AslConst), nil)
        }
        (name == "MaxImplementedAnyVL") => {
            {
                let err_2 = p.expect(")")
                if err_2 != nil {
                    return (nil, err_2)
                }
            }
            let (op, n) = (p.next(), p.next())
            let (v, err_3) = strconv::atoi(n.text)
            if (op.kind != 'p') or (n.kind != 'n') or (err_3 != nil) {
                return (nil, fmt::errorf("MaxImplementedAnyVL() compared with %q %q", op.text, n.text))
            }
            when op.text is {
                "<" => {
                    return (((ASL_MAX_VL < v) as AslConst), nil)
                }
                "<=" => {
                    return (((ASL_MAX_VL <= v) as AslConst), nil)
                }
                ">" => {
                    return (((ASL_MAX_VL > v) as AslConst), nil)
                }
                ">=" => {
                    return (((ASL_MAX_VL >= v) as AslConst), nil)
                }
                "==" => {
                    return (((ASL_MAX_VL == v) as AslConst), nil)
                }
                "!=" => {
                    return (((ASL_MAX_VL != v) as AslConst), nil)
                }
            }
            return (nil, fmt::errorf("MaxImplementedAnyVL() %s", op.text))
        }
    }
    return (nil, fmt::errorf("unknown function %s", name))
}

// field parses term { "::" term }.
function (p: &AslParser).field() -> (AslBits, Error) {
    let mutable out: AslBits = nil
    loop {
        let (b, err) = p.term()
        if err != nil {
            return (nil, err)
        }
        out = out.extend(b)
        if not p.punct("::") {
            return (out, nil)
        }
    }
}

// term parses a name with an optional bit slice. Bits are numbered from the least
// significant, as in the pseudocode, so name[0] is the lowest bit of the name.
function (p: &AslParser).term() -> (AslBits, Error) {
    let t = p.next()
    if t.kind != 'i' {
        return (nil, fmt::errorf("expected a field, found %q", t.text))
    }
    let (bits, err) = asl_resolve(t.text, p.fields, p.aliases)
    if err != nil {
        return (nil, err)
    }
    if not p.punct("[") {
        return (bits, nil)
    }
    let hi = p.next()
    let mutable lo = hi
    if p.punct(":") {
        lo = p.next()
    }
    let (h, err_h) = strconv::atoi(hi.text)
    let (l, err_l) = strconv::atoi(lo.text)
    if (err_h != nil) or (err_l != nil) or (l > h) or (h >= bits.length()) {
        return (nil, fmt::errorf("bad slice of %s", t.text))
    }
    {
        let err_1 = p.expect("]")
        if err_1 != nil {
            return (nil, err_1)
        }
    }
    return (bits[bits.length() - 1 - h..<bits.length() - l], nil)
}

function asl_resolve(name: string, fields: {string: xmlspec::IRField}, aliases: {string: AslBits}) -> (AslBits, Error) {
    {
        let (mutable b, ok) = aliases[name]
        if ok {
            return (b, nil)
        }
    }
    let (f, ok_1) = fields[name]
    if not ok_1 {
        return (nil, fmt::errorf("unknown field %q", name))
    }
    let mutable b_1: AslBits = nil
    {
        let mutable i = f.hi - 1
        while i >= f.lo {
            b_1 = b_1.appending(i)
            i -= 1
        }
    }
    return (b_1, nil)
}

// aslPattern compares the bits with a pattern written most significant first.
function asl_pattern(bits: AslBits, pat: string) -> (AslNode, Error) {
    if pat.length() != bits.length() {
        return (nil, fmt::errorf("pattern '%s' for %d bits", pat, bits.length()))
    }
    let mutable m: AslMatch = AslMatch {}
    for (i, c) in pat {
        let bit = (1 as uint32) << (bits[i] as uint)
        when c is {
            '0' => {
                m.mask |= bit
            }
            '1' => {
                m.mask |= bit
                m.value |= bit
            }
        }
    }
    if m.mask == 0 {
        return ((true as AslConst), nil)
    }
    return (m, nil)
}

// aslAliases collects the aliases that the pseudocode binds before it uses them.
// An alias whose right-hand side is not a field, a slice or a concatenation of
// such is not recorded, and a condition that uses it fails to compile.
function asl_aliases(decode: string, fields: {string: xmlspec::IRField}) -> {string: AslBits} {
    let mutable out = ({string: AslBits})::new()
    for m in re_asl_let.find_all_string_submatch(decode, -1) {
        let mutable p = &AslParser { aliases: out, fields: fields }
        let (toks, err) = asl_lex(m[2])
        if err != nil {
            continue
        }
        p.toks = toks
        {
            let (b, err_1) = p.field()
            if (err_1 == nil) and (p.peek().kind == 0) {
                out[m[1]] = b
            }
        }
    }
    return out
}

// goExpr returns n as a Go expression over w, parenthesized as its context needs:
// prec is 2 inside an && and 1 inside an ||.
function go_expr(n: AslNode, prec: integer) -> string {
    when n is {
        AslConst as n_1 => {
            return strconv::format_bool((n_1 as boolean))
        }
        AslMatch as n_1 => {
            let mutable op = "=="
            if n_1.ne {
                op = "!="
            }
            return fmt::sprintf("w&%#x %s %s", n_1.mask, op, hex_or_zero(n_1.value))
        }
        AslNot as n_1 => {
            return "!(" + go_expr(n_1.x, 0) + ")"
        }
        AslAnd as n_1 => {
            return join_expr(n_1, " && ", 2)
        }
        AslOr as n_1 => {
            let s = join_expr(n_1, " || ", 1)
            if prec > 1 {
                return "(" + s + ")"
            }
            return s
        }
    }
    panic(fmt::sprintf("goExpr: %T", n))
}

function join_expr(xs: [AslNode], sep: string, prec: integer) -> string {
    let mutable parts = ([string])::with_length(xs.length())
    for (i, x) in xs {
        parts[i] = go_expr(x, prec)
    }
    return strings::join(parts, sep)
}

function hex_or_zero(v: uint32) -> string {
    if v == 0 {
        return "0"
    }
    return fmt::sprintf("%#x", v)
}

// aslGuard is one reject condition: the pseudocode that states it, and the test
// of the word that it compiles to.
struct AslGuard {
    export asl: string `json:"ASL"`,
    export expr: AslNode `json:"Expr"`,
}

// aslStats counts what became of the conditions that end the decode.
struct AslStats {
    export conditions: integer `json:"Conditions"`,
    export emitted: integer `json:"Emitted"`,
    export satisfied: integer `json:"Satisfied"`,
}

// iclassGuards returns the reject constraints of an iclass, in the order the
// pseudocode states them. A condition that the grammar does not cover is an
// error: dropping it would make the decoder accept what the architecture
// forbids, silently.
function iclass_guards(ic: xmlspec::IRIclass) -> ([AslGuard], AslStats, Error) {
    let mutable gs: [AslGuard] = nil
    let mutable st: AslStats = AslStats {}
    if ic.decode == "" {
        return (nil, st, nil)
    }
    let aliases = asl_aliases(ic.decode, ic.fields)
    let (conds, err) = reject_conditions(ic.decode)
    if err != nil {
        return (nil, st, fmt::errorf("iclass %s: %v", ic.name, err))
    }
    for cond in conds {
        st.conditions += 1
        let (n, err_1) = compile_condition(cond, ic.fields, aliases)
        if err_1 != nil {
            return (nil, st, fmt::errorf("iclass %s: %q: %v", ic.name, cond, err_1))
        }
        {
            let (c, ok) = try_as<AslConst>(n)
            if ok and not (c as boolean) {
                st.satisfied += 1
                continue
            }
        }
        st.emitted += 1
        gs = gs.appending(AslGuard { asl: cond, expr: n })
    }
    return (gs, st, nil)
}

// guardKey identifies a list of guards, so that forms with the same constraints
// can share a case of the generated switch. The pseudocode is not enough: it names
// fields, and the same name is a different place in the word in different iclasses.
function guard_key(gs: [AslGuard]) -> string {
    let b: strings::Builder = strings::Builder {}
    for g in gs {
        b.write_string(g.asl)
        b.write_byte(0)
    }
    b.write_string(guard_expr(gs))
    return b.string()
}

// guardExpr is the test of the word that rejects it under any of the guards.
function guard_expr(gs: [AslGuard]) -> string {
    let mutable xs = ([AslNode])::with_length(gs.length())
    for (i, g) in gs {
        xs[i] = g.expr
    }
    return go_expr(mk_or(xs...), 0)
}

// guardCase is one case of the generated switch.
struct GuardCase {
    export forms: [integer] `json:"Forms"`,
    export guards: [AslGuard] `json:"Guards"`,
}

// groupGuards groups the forms that share their constraints, in the order of
// each group's first form. perForm[i] is the guards of form i.
function group_guards(per_form: [[AslGuard]]) -> [GuardCase] {
    let mutable idx = ({string: integer})::new()
    let mutable cases: [GuardCase] = nil
    for (i, gs) in per_form {
        if gs.length() == 0 {
            continue
        }
        let k = guard_key(gs)
        let (mutable j, ok) = idx[k]
        if not ok {
            j = cases.length()
            idx[k] = j
            cases = cases.appending(GuardCase { guards: gs })
        }
        cases[j].forms = cases[j].forms.appending(i)
    }
    sort::slice_stable(cases, function(a: integer, b: integer) -> boolean {
        return cases[a].forms[0] < cases[b].forms[0]
    })
    return cases
}
