// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X86map constructs the x86 opcode map from the instruction set CSV file.
//
// Usage:
//
//	x86map [-fmt=format] x86.csv
//
// The known output formats are:
//
//	text (default) - print decoding tree in text form
//	decoder - print decoding tables for the x86asm package
//	scanner - print scanning tables for x86scan package

module main

import bufio
import bytes
import encoding.csv
import flag
import fmt
import io
import log
import os
import sort
import strconv
import strings

let format = flag::string_val("fmt", "text", "output format: text, decoder")

let mutable input_file: string

function usage() {
    fmt::fprintf(os::stderr, "usage: x86map [-fmt=format] x86.csv\n")
    os::exit(2)
}

function main() {
    log::set_flags(0)
    log::set_prefix("x86map: ")
    flag::usage = usage
    flag::parse()
    if flag::n_arg() != 1 {
        usage()
    }
    input_file = flag::arg(0)
    let mutable print_1: (&Prog) -> unit = nil
    when *format is {
        _ => {
            log::fatalf("unknown output format %q", *format)
        }
        "text" => {
            print_1 = print_text
        }
        "decoder" => {
            print_1 = print_decoder
        }
        "scanner" => {
            print_1 = print_scanner
        }
    }
    let (p, err) = read_csv(flag::arg(0))
    if err != nil {
        log::fatal(err)
    }
    print_1(p)
}

// readCSV reads the CSV file and returns the corresponding Prog.
// It may print details about problems to standard error using the log package.
function read_csv(file: string) -> (&Prog, Error) {
    let (f, mutable err) = os::open(file)
    if err != nil {
        return (nil, err)
    }
    let b = bufio::new_reader(f)
    loop {
        let (c, mutable err_1) = b.read_byte()
        if err_1 != nil {
            break
        }
        if c == '\n' {
            continue
        }
        if c == '#' {
            b.read_bytes('\n')
            continue
        }
        b.unread_byte()
        break
    }
    let (table, _tmp) = csv::new_reader(b).read_all()
    err = _tmp
    if err != nil {
        return (nil, fmt::errorf("parsing %s: %v", file, err))
    }
    if table.length() == 0 {
        return (nil, fmt::errorf("empty csv input"))
    }
    if table[0].length() < 6 {
        return (nil, fmt::errorf("csv too narrow: need at least six columns"))
    }
    let p = &Prog {}
    for row in table {
        add(p, row[0], row[1], row[2], row[3], row[4], row[5])
    }
    check(p)
    return (p, nil)
}

// A Prog is a single node in the tree representing the instruction format.
// Collectively the tree of nodes form a kind of program for decoding.
// Each Prog has a single action, identifying the kind of node it is,
// and then children to be executed according to the action.
// For example, the Prog with Action="decode" has children named for each
// possible next byte in the input, and those children are the decoding
// tree to execute for the corresponding bytes.
export struct Prog {
    export path: string `json:"Path"`,
    export action: string `json:"Action"`,
    export child: {string: &Prog} `json:"Child"`,
    export pc: integer `json:"PC"`,
    export tail_id: integer `json:"TailID"`,
}

// keys returns the child keys in sorted order.
function (p: &Prog).keys() -> [string] {
    let mutable keys: [string] = nil
    for key in p.child.keys() {
        keys = keys.appending(key)
    }
    sort::strings(keys)
    return keys
}

// findChildLeaf finds a leaf node in the subtree rooted at p
// and returns that node's full path. The path is useful in error
// messages as an example of where a particular subtree is headed.
function (mutable p: &Prog).find_child_leaf() -> string {
    loop {
        if p.child.length() == 0 {
            return p.path
        }
        p = p.child[p.keys()[0]]
    }
}

// walk advances from p to apply the given action and key.
// If p has no action yet, the action is recorded as p.Action.
// Otherwise the action must match p's action: every node in the
// tree can have at most one action, although possibly with many
// alternative keys.
// If p already has an alternative with the given key, walk returns
// that preexisting subtree. Otherwise walk allocates a new Prog
// representing that subtree and returns that node.
function (mutable p: &Prog).walk(action: string, key: string, text: string, opcode: string) -> &Prog {
    if p.action == "" {
        p.action = action
    } else if p.action != action {
        log::printf("%s; %s: conflicting paths %s and %s|%s %s\n", text, opcode, p.find_child_leaf(), p.path, action, key)
        return &Prog {}
    }
    let mutable q = p.child[key]
    if q == nil {
        if p.child == nil {
            p.child = ({string: &Prog})::new()
        }
        q = &Prog {}
        q.path = fmt::sprintf("%s|%s %s", p.path, action, key)
        p.child[key] = q
    }
    return q
}

// add adds a single instructions to the tree rooted at root.
// The string arguments match the CSV: instruction mnemonic,
// opcode encoding, validity in 32- and 64-bit modes, CPUID
// feature set (ignored), and additional tags.
//
// In effect, add adds a new path through the tree leading to
// the given instruction, but it reuses as much of the existing
// tree structure as possible. For example if there have already
// been instructions added starting with 0F and this instruction
// also starts with 0F, that 0F subtree node is reused instead of
// allocating a parallel one. To maximize the reuse, the check action
// sequence along the path being added is the same for every instruction:
// encoding pieces needed to make a decision, 64-bit mode check,
// rex check, prefix check, address size check, data size check,
// register vs memory argument check. Once all those checks have
// been applied, the assumption is that we have uniquely identified
// an instruction, and at that point it is okay to diverge from the
// uniform pattern to set the opcode and read the specific arguments
// corresponding to the instruction at hand.
//
// The maximimal reuse of the existing tree means that the tree
// resulting from all adds have been done amounts to a decision tree.
// There is one detail that makes it non-deterministic: some checks
// do not matter to some instructions and those are recorded as "any" keys.
// If you are decoding and there is a key for the specific thing you are
// seeing as well as the "any" key, both must be considered. To avoid
// adding complexity to the decoder execution, the 'check' function
// removes this case by merging "any" trees into specific keys when
// present.
function add(root: &Prog, text: string, opcode: string, valid32: string, valid64: string, cpuid: string, mutable tags: string) {
    if strings::contains(tags, "pseudo") {
        return
    }
    if strings::contains(opcode, "REX.W") {
        if not strings::contains(tags, "operand64") {
            if tags != "" {
                tags += ","
            }
            tags += "operand64"
        }
    }
    if strings::count(tags, "operand") > 1 {
        let mutable f = strings::split(tags, ",")
        let mutable ops: [string] = nil
        let mutable w = 0
        for tag in f {
            if strings::has_prefix(tag, "operand") {
                ops = ops.appending(tag)
            } else {
                if strings::contains(tag, "operand") {
                    log::fatalf("unknown tag %q", tag)
                }
                f[w] = tag
                w += 1
            }
        }
        f = f[..<w]
        for op in ops {
            add(root, text, opcode, valid32, valid64, cpuid, strings::join(f.appending(op), ","))
        }
        return
    }
    let mutable p = root
    let walk = function(action: string, item: string) {
        p = p.walk(action, item, text, opcode)
    }
    if strings::has_prefix(opcode, "VEX") {
        return
    }
    let mutable rex: string = ""
    let mutable prefix: string = ""
    let mutable encoding = strings::fields(opcode)
    if (encoding.length() > 0) and strings::has_prefix(encoding[0], "REX") {
        rex = encoding[0]
        encoding = encoding[1..]
        if (encoding.length() > 0) and (encoding[0] == "+") {
            encoding = encoding[1..]
        }
    }
    if (encoding.length() > 0) and is_prefix[encoding[0]] {
        prefix = encoding[0]
        encoding = encoding[1..]
    }
    if (rex == "") and (encoding.length() > 0) and strings::has_prefix(encoding[0], "REX") {
        rex = encoding[0]
        if rex == "REX" {
            log::printf("REX without REX.W: %s %s", text, opcode)
        }
        encoding = encoding[1..]
        if (encoding.length() > 0) and (encoding[0] == "+") {
            encoding = encoding[1..]
        }
    }
    if (encoding.length() > 0) and is_prefix[encoding[0]] {
        log::printf("%s %s: too many prefixes", text, opcode)
        return
    }
    let mutable have_mod_rm: boolean = false
    let mutable have_plus: boolean = false
    let mutable used_reg: string = ""
    while (encoding.length() > 0) and (is_hex(encoding[0]) or is_slash_num(encoding[0])) {
        let mutable key = encoding[0]
        if is_slash_num(key) {
            if used_reg != "" {
                log::printf("%s %s: multiple modrm checks", text, opcode)
            }
            have_mod_rm = true
            used_reg = key
        }
        {
            let i = strings::index(key, "+")
            if i >= 0 {
                key = key[..<i + 1]
                have_plus = true
            }
        }
        walk("decode", key)
        encoding = encoding[1..]
    }
    if valid32 != "V" {
        walk("is64", "1")
    } else if valid64 != "V" {
        walk("is64", "0")
    } else {
        walk("is64", "any")
    }
    if prefix == "" {
        prefix = "0"
    }
    walk("prefix", prefix)
    if strings::contains(tags, "address16") {
        walk("addrsize", "16")
    } else if strings::contains(tags, "address32") {
        walk("addrsize", "32")
    } else if strings::contains(tags, "address64") {
        walk("addrsize", "64")
    } else {
        walk("addrsize", "any")
    }
    if strings::contains(tags, "operand16") {
        walk("datasize", "16")
    } else if strings::contains(tags, "operand32") {
        walk("datasize", "32")
    } else if strings::contains(tags, "operand64") {
        walk("datasize", "64")
    } else {
        walk("datasize", "any")
    }
    if (encoding.length() > 0) and (encoding[0] == "/r") {
        have_mod_rm = true
    }
    if have_mod_rm {
        if strings::contains(tags, "modrm_regonly") {
            walk("ismem", "0")
        } else if strings::contains(tags, "modrm_memonly") {
            walk("ismem", "1")
        } else {
            walk("ismem", "any")
        }
    }
    walk("op", strings::fields(text)[0])
    if (encoding.length() > 0) and strings::has_prefix(encoding[0], "VEX") {
        for field in encoding[2..] {
            walk("read", field)
        }
    } else {
        for field_1 in encoding {
            walk("read", field_1)
        }
    }
    let mutable used_rm: string = ""
    for arg in strings::fields(text)[1..] {
        arg = strings::trim_right(arg, ",")
        if uses_reg[arg] and not have_mod_rm and not have_plus {
            log::printf("%s %s: no modrm field to use for %s", text, opcode, arg)
            continue
        }
        if uses_rm[arg] and not have_mod_rm {
            log::printf("%s %s: no modrm field to use for %s", text, opcode, arg)
            continue
        }
        if uses_reg[arg] {
            if used_reg != "" {
                log::printf("%s %s: modrm reg field used by both %s and %s", text, opcode, used_reg, arg)
                continue
            }
            used_reg = arg
        }
        if uses_rm[arg] {
            if used_rm != "" {
                log::printf("%s %s: modrm r/m field used by both %s and %s", text, opcode, used_rm, arg)
                continue
            }
            used_rm = arg
        }
        walk("arg", arg)
    }
    walk("match", "!")
}

// allKeys records the list of all possible child keys for actions that support "any".
let all_keys = ({string: [string]}) { "is64": ([string]) { "0", "1" }, "ismem": ([string]) { "0", "1" }, "addrsize": ([string]) { "16", "32", "64" }, "datasize": ([string]) { "16", "32", "64" } }

// check checks that the program tree is well-formed.
// It also merges "any" keys into specific decoding keys in order to
// create an invariant that a particular check node either has a
// single "any" child - making it a no-op - or has no "any" children.
// See the discussion of "any" in the comment for add above.
function check(mutable p: &Prog) {
    if (p.child["any"] != nil) and (p.child.length() > 1) {
        for key in p.keys() {
            if key != "any" {
                merge_copy(p.child[key], p.child["any"])
            }
        }
        if all_keys[p.action] == nil {
            log::printf("%s: unknown key space for %s=any", p.path, p.action)
        }
        for key_1 in all_keys[p.action] {
            if p.child[key_1] == nil {
                p.child[key_1] = p.child["any"]
            }
        }
        p.child.remove("any")
    }
    for q in p.child.values() {
        check(q)
    }
    when p.action is {
        "op" | "read" | "arg" => {
            if p.child.length() > 1 {
                log::printf("%s: multiple children for action=%s: %v", p.path, p.action, p.keys())
            }
        }
    }
}

// mergeCopy merges a copy of the tree rooted at src into dst.
// It is only used once no more paths will be added to the tree,
// so it is safe to introduce cross-links that make the program
// a dag rather than a tree.
function merge_copy(mutable dst: &Prog, src: &Prog) {
    if dst.action != src.action {
        log::printf("cannot merge %s|%s and %s|%s", dst.path, dst.action, src.path, src.action)
        return
    }
    for key in src.keys() {
        if dst.child[key] == nil {
            dst.child[key] = src.child[key]
        } else {
            merge_copy(dst.child[key], src.child[key])
        }
    }
}

// set returns a map mapping each of the words in all to true.
function set(all: string) -> {string: boolean} {
    let mutable m = ({string: boolean})::new()
    for f in strings::fields(all) {
        m[f] = true
    }
    return m
}

// isPrefix records the x86 opcode prefix bytes.
let is_prefix = set("\n\t26\n\t2E\n\t36\n\t3E\n\t64\n\t65\n\t66\n\t67\n\tF0\n\tF2\n\tF3\n")

// usesReg records the argument codes that use the modrm reg field.
let uses_reg = set("\n\tr8\n\tr16\n\tr32\n\tr64\n")

// usesRM records the argument codes that use the modrm r/m field.
let uses_rm = set("\n\tr/m8\n\tr/m16\n\tr/m32\n\tr/m64\n")

let is_vex_encodable_prefix = set("\n\t0F\n\t0F38\n\t0F3A\n\t66\n\tF3\n\tF2\n")

// isHex reports whether the argument is a two digit hex number
// possibly followed by a +foo suffix.
function is_hex(mutable s: string) -> boolean {
    {
        let mutable i = strings::index(s, "+")
        if i >= 0 {
            s = s[..<i]
        }
    }
    if s.length() != 2 {
        return false
    }
    {
        let mutable i_1 = 0
        while i_1 < s.length() {
            let c = s[i_1]
            if (('0' <= c) and (c <= '9')) or (('A' <= c) and (c <= 'F')) {
                i_1 += 1
                continue
            }
            return false
            i_1 += 1
        }
    }
    return true
}

// isSlashNum reports whether the argument is /n for some number n in [0,7].
function is_slash_num(s: string) -> boolean {
    return (s.length() == 2) and (s[0] == '/') and ('0' <= s[1]) and (s[1] <= '7')
}

// mergeTail is supposed to merge common subtrees (program tails),
// reducing the size of the final program code.
// It identifies the subtrees using a bottom-up canonicalization.
//
// THIS CODE DOES NOT WORK. IT NEEDS TO BE DEBUGGED.
function merge_tail(mutable p: &Prog, mutable emitted: {string: &Prog}) -> &Prog {
    if emitted == nil {
        emitted = ({string: &Prog})::new()
    }
    if p.action == "match" {
        return p
    }
    for key in p.keys() {
        p.child[key] = merge_tail(p.child[key], emitted)
    }
    let mutable op = ""
    for key_1 in p.keys() {
        let q = p.child[key_1]
        if (q.action != "op") or (q.child.length() > 1) {
            op = ""
            break
        }
        let qop = q.keys()[0]
        if op == "" {
            op = qop
        } else if op != qop {
            op = ""
            break
        }
    }
    if op != "" {
        let mutable p1 = &Prog {}
        *p1 = *p
        for key_2 in p.keys() {
            p1.child[key_2] = p.child[key_2].child[op]
        }
        p.action = "op"
        p.child = ({string: &Prog}) { op: p1 }
    }
    let buf: bytes::Buffer = bytes::Buffer {}
    fmt::fprintf(&buf, "%s\n", p.action)
    for key_3 in p.keys() {
        fmt::fprintf(&buf, "%s %d\n", key_3, p.child[key_3].tail_id)
    }
    let key_4 = buf.string()
    {
        let q_1 = emitted[key_4]
        if q_1 != nil {
            return q_1
        }
    }
    emitted[key_4] = p
    p.tail_id = emitted.length()
    return p
}

// printText prints the tree in textual form.
function print_text(p: &Prog) {
    print_tree(os::stdout, p, 0, false)
}

let tabs = strings::repeat("    ", 100)

function print_tree(w: io::Writer, mutable p: &Prog, depth: integer, compact: boolean) {
    if compact and (p.child.length() == 1) {
        fmt::fprintf(w, "%.*s%s", 4 * depth, tabs, p.action)
        while p.child.length() == 1 {
            let key = p.keys()[0]
            let child = p.child[key]
            fmt::fprintf(w, " %s %s", key, child.action)
            p = child
        }
        fmt::fprintf(w, "\n")
    } else {
        fmt::fprintf(w, "%.*s%s\n", 4 * depth, tabs, p.action)
    }
    for key_1 in p.keys() {
        fmt::fprintf(w, "%.*s%s\n", 4 * (depth + 1), tabs, key_1)
        print_tree(w, p.child[key_1], depth + 2, compact)
    }
}

// printDecoder prints a Go array containing the decoder program.
// It runs in two passes, both of which traverse and could generate
// the entire program. The first pass records the PC for each Prog node,
// and the second pass emits the actual program, using the PCs as jump
// targets in the places where the program is a dag rather than a tree.
function print_decoder(p: &Prog) {
    let op_map = ({string: boolean}) { "PAUSE": true }
    print_decoder_pass(p, 1, false, op_map)
    fmt::printf("// Code generated by x86map -fmt=decoder %s DO NOT EDIT.\n", input_file)
    fmt::printf("\n")
    fmt::printf("package x86asm\n\n")
    fmt::printf("var decoder = [...]uint16{\n\tuint16(xFail),\n")
    print_decoder_pass(p, 1, true, op_map)
    fmt::printf("}\n\n")
    let mutable ops: [string] = nil
    for op in op_map.keys() {
        ops = ops.appending(op)
    }
    sort::strings(ops)
    fmt::printf("const (\n")
    fmt::printf("\t_ Op = iota\n\n")
    let mutable last = ""
    for op_1 in ops {
        fmt::printf("\t%s\n", op_1)
        last = op_1
    }
    fmt::printf(")\n\n")
    fmt::printf("const maxNonAVXOp = %s\n\n", last)
    fmt::printf("var opNames = [...]string{\n")
    for op_2 in ops {
        fmt::printf("\t%s: \"%s\",\n", op_2, op_2)
    }
    fmt::printf("}\n")
}

// printScanner prints the decoding table for a scanner.
// The scanner can identify instruction boundaries but does not do
// full decoding. It is meant to be lighter weight than the x86asm
// decoder tables.
function print_scanner(p: &Prog) {
    walk_scan_tree(p, -1)
    let mutable out: [uint16] = nil
    out = out.appending(0)
    emit_scan_func(p, &out)
    fmt::printf("var scanProg = []uint16{\n")
    fmt::printf("\t/*0*/ 0, // dead\n")
    {
        let mutable i = 1
        while i < out.length() {
            fmt::printf("\t/*%d*/ ", i)
            when out[i] is {
                _ => {
                    log::fatalf("malformed program %#x", out[i])
                }
                SCAN_MATCH => {
                    fmt::printf("scanMatch,\n")
                    i += 1
                    continue
                }
                SCAN_JUMP => {
                    fmt::printf("scanJump, %d,\n", out[i + 1])
                    i += 1
                    i += 1
                    continue
                }
                SCAN_SWITCH_BYTE => {
                    fmt::printf("scanSwitchByte,\n")
                    {
                        let mutable j = 0
                        while j < (256 / 8) {
                            fmt::printf("\t")
                            fmt::printf("/* %#02x-%#02x */", j * 8, (j * 8) + 7)
                            {
                                let mutable k = 0
                                while k < 8 {
                                    fmt::printf(" %d,", out[i + 1 + (j * 8) + k])
                                    k += 1
                                }
                            }
                            fmt::printf("\n")
                            j += 1
                        }
                    }
                    i += 256
                    i += 1
                    continue
                }
                SCAN_SWITCH_SLASH => {
                    fmt::printf("scanSwitchSlash, %d,\n", out[i + 1])
                    let n = (out[i + 1] as integer)
                    {
                        let mutable j_1 = 0
                        while j_1 < n {
                            fmt::printf("\t/* byte */ %#x, %d,\n", out[i + 2 + (2 * j_1)], out[i + 2 + (2 * j_1) + 1])
                            j_1 += 1
                        }
                    }
                    {
                        let mutable j_2 = 0
                        while j_2 < 8 {
                            fmt::printf("\t/* /%d */ %d,\n", j_2, out[i + 2 + (2 * n) + j_2])
                            j_2 += 1
                        }
                    }
                    i += 1 + (2 * n) + 8
                    i += 1
                    continue
                }
                SCAN_SWITCH_PREFIX => {
                    fmt::printf("scanSwitchPrefix, %d,\n", out[i + 1])
                    let n_1 = (out[i + 1] as integer)
                    {
                        let mutable j_3 = 0
                        while j_3 < n_1 {
                            fmt::printf("\t/* prefix */ %#x, %d,\n", out[i + 2 + (2 * j_3)], out[i + 2 + (2 * j_3) + 1])
                            j_3 += 1
                        }
                    }
                    i += 1 + (2 * n_1)
                    i += 1
                    continue
                }
                SCAN_SWITCH_IS64 => {
                    fmt::printf("scanSwitchIs64, %d, %d\n", out[i + 1], out[i + 2])
                    i += 2
                    i += 1
                    continue
                }
                SCAN_SWITCH_DATASIZE => {
                    fmt::printf("scanSwitchDatasize, %d, %d, %d\n", out[i + 1], out[i + 2], out[i + 3])
                    i += 3
                    i += 1
                    continue
                }
                SCAN_SWITCH_IS_MEM => {
                    fmt::printf("scanSwitchIsMem, %d, %d\n", out[i + 1], out[i + 2])
                    i += 2
                    i += 1
                    continue
                }
                SCAN_READ_MOD_RM => {
                    fmt::printf("scanReadModRM,\n")
                    i += 1
                    continue
                }
                SCAN_READ_IB => {
                    fmt::printf("scanReadIB,\n")
                    i += 1
                    continue
                }
                SCAN_READ_IW => {
                    fmt::printf("scanReadIW,\n")
                    i += 1
                    continue
                }
                SCAN_READ_IWD => {
                    fmt::printf("scanReadIWD,\n")
                    i += 1
                    continue
                }
                SCAN_READ_IWDO => {
                    fmt::printf("scanReadIWDO,\n")
                    i += 1
                    continue
                }
                SCAN_READ_CWD => {
                    fmt::printf("scanReadCWD,\n")
                    i += 1
                    continue
                }
                SCAN_READ_CB => {
                    fmt::printf("scanReadCB,\n")
                    i += 1
                    continue
                }
                SCAN_READ_CDP => {
                    fmt::printf("scanReadCDP,\n")
                    i += 1
                    continue
                }
                SCAN_READ_CM => {
                    fmt::printf("scanReadCM,\n")
                    i += 1
                    continue
                }
            }
            i += 1
        }
    }
    fmt::printf("}\n")
}

function walk_scan_tree(mutable p: &Prog, mutable is64: integer) {
    let keys = p.keys()
    for key in keys {
        if p.action == "is64" {
            when key is {
                "0" => {
                    is64 = 0
                }
                "1" => {
                    is64 = 1
                }
            }
        }
        walk_scan_tree(p.child[key], is64)
    }
    when p.action is {
        "read" | "match" => {
            return
        }
        "decode" => {
            if (keys.length() >= 8) and (keys[0] == "/0") and (keys[7] == "/7") and all_same(p, keys) {
                p.action = "read"
                p.child = ({string: &Prog}) { "/r": p.child[keys[0]] }
                return
            }
        }
        "op" | "arg" => {
            *p = *p.child[keys[0]]
            return
        }
        "prefix" => {
            if (keys.length() >= 1) and (keys[0] == "0") and all_same(p, keys) {
                *p = *p.child[keys[0]]
                return
            }
        }
        "is64" | "addrsize" | "datasize" | "ismem" => {
            if (keys.length() == 1) and (keys[0] == "any") {
                *p = *p.child[keys[0]]
                return
            }
            let mutable nkey = all_keys[p.action].length()
            if p.action == "addrsize" {
                nkey = 2
            }
            if (p.action == "datasize") and (is64 == 0) {
                nkey = 2
            }
            if (keys.length() == nkey) and all_same(p, keys) {
                *p = *p.child[keys[0]]
                return
            }
        }
    }
    when p.action is {
        "datasize" => {
            if ((keys.length() == 2) and (is64 == 0)) or (keys.length() == 3) {
                if (tree_text(p.child["16"]) == "read iw match ! \n") and (tree_text(p.child["32"]) == "read id match ! \n") and ((keys.length() == 2) or (tree_text(p.child["64"]) == "read id match ! \n")) {
                    p.action = "read"
                    p.child = ({string: &Prog}) { "iwd/d": p.child["16"].child["iw"] }
                    return
                }
                if (keys.length() == 3) and (tree_text(p.child["16"]) == "read iw match ! \n") and (tree_text(p.child["32"]) == "read id match ! \n") and (tree_text(p.child["64"]) == "read io match ! \n") {
                    p.action = "read"
                    p.child = ({string: &Prog}) { "iwdo/d": p.child["16"].child["iw"] }
                    return
                }
                if (tree_text(p.child["16"]) == "read /r read iw match ! \n") and (tree_text(p.child["32"]) == "read /r read id match ! \n") and ((keys.length() == 2) or (tree_text(p.child["64"]) == "read /r read id match ! \n")) {
                    p.action = "read"
                    p.child = ({string: &Prog}) { "/r": &Prog { action: "read", child: ({string: &Prog}) { "iwd/d": p.child["16"].child["/r"].child["iw"] } } }
                    return
                }
                if (tree_text(p.child["16"]) == "read cw match ! \n") and (tree_text(p.child["32"]) == "read cd match ! \n") and ((keys.length() == 2) or (tree_text(p.child["64"]) == "read cd match ! \n")) {
                    p.action = "read"
                    p.child = ({string: &Prog}) { "cwd/d": p.child["16"].child["cw"] }
                    return
                }
                if (tree_text(p.child["16"]) == "read cd match ! \n") and (tree_text(p.child["32"]) == "read cp match ! \n") and ((keys.length() == 2) or (tree_text(p.child["64"]) == "read cp match ! \n")) {
                    p.action = "read"
                    p.child = ({string: &Prog}) { "cdp/d": p.child["16"].child["cd"] }
                    return
                }
                fmt::printf("!! %q\n", tree_text(p.child["16"]))
            }
        }
        "is64" => {
            if (keys.length() == 2) and (tree_text(p.child["0"]) == "read cwd/d match ! \n") and (tree_text(p.child["1"]) == "read cd match ! \n") {
                *p = *p.child["0"]
                return
            }
            if (keys.length() == 2) and (tree_text(p.child["0"]) == "read iwd/d match ! \n") and (tree_text(p.child["1"]) == "read iwdo/d match ! \n") {
                *p = *p.child["1"]
                return
            }
        }
    }
}

function tree_text(p: &Prog) -> string {
    let buf: bytes::Buffer = bytes::Buffer {}
    print_tree(&buf, p, 0, true)
    return buf.string()
}

function all_same(p: &Prog, keys: [string]) -> boolean {
    let mutable tree: string = ""
    for (i, key) in keys {
        if i == 0 {
            tree = tree_text(p.child[key])
            continue
        }
        if tree_text(p.child[key]) != tree {
            return false
        }
    }
    return true
}

let mutable scan_cache = ({string: uint16})::new()

const _: uint16 = 0
const SCAN_MATCH: uint16 = 1
const SCAN_JUMP: uint16 = 2
const SCAN_SWITCH_BYTE: uint16 = 3
const SCAN_SWITCH_SLASH: uint16 = 4
const SCAN_SWITCH_IS64: uint16 = 5
const SCAN_SWITCH_DATASIZE: uint16 = 6
const SCAN_SWITCH_IS_MEM: uint16 = 7
const SCAN_SWITCH_PREFIX: uint16 = 8
const SCAN_READ_MOD_RM: uint16 = 9
const SCAN_READ_IB: uint16 = 10
const SCAN_READ_IW: uint16 = 11
const SCAN_READ_IWD: uint16 = 12
const SCAN_READ_IWDO: uint16 = 13
const SCAN_READ_CWD: uint16 = 14
const SCAN_READ_CB: uint16 = 15
const SCAN_READ_CDP: uint16 = 16
const SCAN_READ_CM: uint16 = 17

function decode_key_plus(mutable key: string) -> (integer, integer) {
    let mutable n: integer = 0
    _ = n
    n = 1
    if strings::has_suffix(key, "+") {
        n = 8
        key = key[..<key.length() - 1]
    }
    let (v, err) = strconv::parse_uint(key, 16, 8)
    if err != nil {
        log::fatalf("unexpected decode key %q", key)
    }
    return ((v as integer), n)
}

function decode_key(key: string) -> integer {
    let (val, n) = decode_key_plus(key)
    if n != 1 {
        log::panicf("unexpected decode key+ %q", key)
    }
    return val
}

function emit_scan_func(p: &Prog, out: &[uint16]) -> uint16 {
    let keys = p.keys()
    let text = tree_text(p)
    {
        let (mutable off, ok) = scan_cache[text]
        if ok {
            return off
        }
    }
    let start = ((*out).length() as uint16)
    scan_cache[text] = start
    when p.action is {
        "decode" => {
            if keys[0][0] != '/' {
                *out = (*out).appending(SCAN_SWITCH_BYTE)
                let mutable off_1 = (*out).length()
                {
                    let mutable i = 0
                    while i < 256 {
                        *out = (*out).appending(0)
                        i += 1
                    }
                }
                for key in keys {
                    let (val, mutable n) = decode_key_plus(key)
                    let dst = emit_scan_func(p.child[key], out)
                    {
                        let mutable j = 0
                        while j < n {
                            (*out)[off_1 + val + j] = dst
                            j += 1
                        }
                    }
                }
                return start
            }
            let mutable n_1 = keys.length()
            while (n_1 > 0) and (keys[n_1 - 1][0] != '/') {
                n_1 -= 1
            }
            let mutable total = 0
            {
                let mutable i_1 = n_1
                while i_1 < keys.length() {
                    let key_1 = keys[i_1]
                    let (_, mutable n_2) = decode_key_plus(key_1)
                    total += n_2
                    i_1 += 1
                }
            }
            *out = (*out).appending_all([SCAN_SWITCH_SLASH, (total as uint16)])
            let mutable off_2 = (*out).length()
            {
                let mutable i_2 = 0
                while i_2 < total {
                    *out = (*out).appending_all([0, 0])
                    i_2 += 1
                }
            }
            {
                let mutable i_3 = 0
                while i_3 < 8 {
                    *out = (*out).appending(0)
                    i_3 += 1
                }
            }
            {
                let mutable i_4 = n_1
                while i_4 < keys.length() {
                    let key_2 = keys[i_4]
                    let (val_1, valn) = decode_key_plus(key_2)
                    let targ = emit_scan_func(p.child[key_2], out)
                    {
                        let mutable j_1 = 0
                        while j_1 < valn {
                            (*out)[off_2] = ((val_1 + j_1) as uint16)
                            off_2 += 1
                            (*out)[off_2] = targ
                            off_2 += 1
                            j_1 += 1
                        }
                    }
                    i_4 += 1
                }
            }
            {
                let mutable i_5 = 0
                while i_5 < n_1 {
                    let key_3 = keys[i_5]
                    if (key_3.length() != 2) or (key_3[0] != '/') or (key_3[1] < '0') or ('8' <= key_3[1]) {
                        log::fatalf("unexpected decode key %q", key_3)
                    }
                    (*out)[off_2 + ((key_3[1] - '0') as integer)] = emit_scan_func(p.child[key_3], out)
                    i_5 += 1
                }
            }
            return start
        }
        "read" => {
            when keys[0] is {
                _ => {
                    log::fatalf("unexpected read %q", keys[0])
                }
                "/r" => {
                    *out = (*out).appending(SCAN_READ_MOD_RM)
                }
                "ib" => {
                    *out = (*out).appending(SCAN_READ_IB)
                }
                "iw" => {
                    *out = (*out).appending(SCAN_READ_IW)
                }
                "cb" => {
                    *out = (*out).appending(SCAN_READ_CB)
                }
                "cm" => {
                    *out = (*out).appending(SCAN_READ_CM)
                }
                "iwd/d" => {
                    *out = (*out).appending(SCAN_READ_IWD)
                }
                "iwdo/d" => {
                    *out = (*out).appending(SCAN_READ_IWDO)
                }
                "cwd/d" => {
                    *out = (*out).appending(SCAN_READ_CWD)
                }
                "cdp/d" => {
                    *out = (*out).appending(SCAN_READ_CDP)
                }
            }
            let next = p.child[keys[0]]
            if next.action == "match" {
                *out = (*out).appending(SCAN_MATCH)
            } else {
                *out = (*out).appending_all([SCAN_JUMP, 0])
                let mutable off_3 = (*out).length()
                (*out)[off_3 - 1] = emit_scan_func(next, out)
            }
            return start
        }
        "match" => {
            *out = (*out).appending(SCAN_MATCH)
            return start
        }
        "is64" => {
            *out = (*out).appending_all([SCAN_SWITCH_IS64, 0, 0])
            {
                let next_1 = p.child["0"]
                if next_1 != nil {
                    (*out)[start + 1] = emit_scan_func(next_1, out)
                }
            }
            {
                let next_2 = p.child["1"]
                if next_2 != nil {
                    (*out)[start + 2] = emit_scan_func(next_2, out)
                }
            }
            return start
        }
        "ismem" => {
            *out = (*out).appending_all([SCAN_SWITCH_IS_MEM, 0, 0])
            {
                let next_3 = p.child["0"]
                if next_3 != nil {
                    (*out)[start + 1] = emit_scan_func(next_3, out)
                }
            }
            {
                let next_4 = p.child["1"]
                if next_4 != nil {
                    (*out)[start + 2] = emit_scan_func(next_4, out)
                }
            }
            return start
        }
        "datasize" => {
            *out = (*out).appending_all([SCAN_SWITCH_DATASIZE, 0, 0, 0])
            {
                let next_5 = p.child["16"]
                if next_5 != nil {
                    (*out)[start + 1] = emit_scan_func(next_5, out)
                }
            }
            {
                let next_6 = p.child["32"]
                if next_6 != nil {
                    (*out)[start + 2] = emit_scan_func(next_6, out)
                }
            }
            {
                let next_7 = p.child["64"]
                if next_7 != nil {
                    (*out)[start + 3] = emit_scan_func(next_7, out)
                }
            }
            return start
        }
        "prefix" => {
            *out = (*out).appending_all([SCAN_SWITCH_PREFIX, (keys.length() as uint16)])
            let mutable n_3 = keys.length()
            {
                let mutable i_6 = 0
                while i_6 < n_3 {
                    *out = (*out).appending_all([(decode_key(keys[i_6]) as uint16), 0])
                    i_6 += 1
                }
            }
            {
                let mutable i_7 = 0
                while i_7 < n_3 {
                    (*out)[(start as integer) + 2 + (2 * i_7) + 1] = emit_scan_func(p.child[keys[i_7]], out)
                    i_7 += 1
                }
            }
            return start
        }
    }
    log::fatalf("unexpected action %q", p.action)
    return start
}

// printDecoderPass prints the decoding table program for p,
// assuming that we are emitting code at the given program counter.
// It returns the new current program counter, that is, the program
// counter after the printed instructions.
// If printing==false, printDecoderPass does not print the actual
// code words but still does the PC computation.
function print_decoder_pass(mutable p: &Prog, mutable pc: integer, printing: boolean, mutable ops: {string: boolean}) -> integer {
    if p.pc == 0 {
        p.pc = pc
    }
    if p.pc != pc {
        if printing {
            fmt::printf("/*%d*/\tuint16(xJump), %d,\n", pc, p.pc)
        }
        return pc + 2
    }
    let keys = p.keys()
    let mutable next: &Prog = nil
    when p.action is {
        _ => {
            log::printf("printDecoderPass: unknown action %q: %s", p.action, p.path)
        }
        "decode" => {
            let mutable hex = 0
            let mutable slash = 0
            for key in keys {
                if is_hex(key) {
                    if strings::contains(key, "+") {
                        hex += 8
                    } else {
                        hex += 1
                    }
                }
                if is_slash_num(key) {
                    slash += 1
                }
            }
            if hex > 0 {
                if printing {
                    fmt::printf("/*%d*/\tuint16(xCondByte), %d,\n", pc, hex)
                    for key_1 in keys {
                        if not is_hex(key_1) {
                            continue
                        }
                        {
                            let mutable i = strings::index(key_1, "+")
                            if i >= 0 {
                                let next_pc = p.child[key_1].pc
                                let (n, _) = strconv::parse_uint(key_1[..<i], 16, 0)
                                {
                                    let mutable j = 0
                                    while j < 8 {
                                        fmt::printf("\t%#02x, %d,\n", (n as integer) + j, next_pc)
                                        j += 1
                                    }
                                }
                                continue
                            }
                        }
                        fmt::printf("\t0x%s, %d,\n", key_1, p.child[key_1].pc)
                    }
                }
                pc += 2 + (2 * hex)
                if slash == 0 {
                    if printing {
                        fmt::printf("\tuint16(xFail),\n")
                    }
                    pc += 1
                }
            }
            if slash > 0 {
                if printing {
                    fmt::printf("/*%d*/\tuint16(xCondSlashR),\n", pc)
                    {
                        let mutable i_1 = 0
                        while i_1 < 8 {
                            fmt::printf("\t%d, // %d\n", p.child_pc(fmt::sprintf("/%d", i_1)), i_1)
                            i_1 += 1
                        }
                    }
                }
                pc += 1 + 8
            }
        }
        "is64" => {
            if (keys.length() == 1) and (keys[0] == "any") {
                next = p.child["any"]
                break
            }
            if p.child["any"] != nil {
                log::printf("%s: mixed is64 keys: %v", p.path, keys)
            }
            if printing {
                fmt::printf("/*%d*/\tuint16(xCondIs64), %d, %d,\n", pc, p.child_pc("0"), p.child_pc("1"))
            }
            pc += 3
        }
        "prefix" => {
            if (keys.length() == 1) and ((keys[0] == "any") or (keys[0] == "0")) {
                next = p.child["any"]
                break
            }
            if p.child["any"] != nil {
                log::printf("%s: mixed prefix keys: %v", p.path, keys)
            }
            if printing {
                fmt::printf("/*%d*/\tuint16(xCondPrefix), %d,\n", pc, keys.length())
                {
                    let mutable i_2 = keys.length() - 1
                    while i_2 >= 0 {
                        let key_2 = keys[i_2]
                        let next_pc_1 = p.child[key_2].pc
                        fmt::printf("\t0x%s, %d,\n", key_2, next_pc_1)
                        i_2 -= 1
                    }
                }
            }
            pc += 2 + (2 * keys.length())
        }
        "addrsize" => {
            if (keys.length() == 1) and (keys[0] == "any") {
                next = p.child["any"]
                break
            }
            if p.child["any"] != nil {
                log::printf("%s: mixed addrsize keys: %v", p.path, keys)
            }
            if printing {
                fmt::printf("/*%d*/\tuint16(xCondAddrSize), %d, %d, %d,\n", pc, p.child_pc("16"), p.child_pc("32"), p.child_pc("64"))
            }
            pc += 4
        }
        "datasize" => {
            if (keys.length() == 1) and (keys[0] == "any") {
                next = p.child["any"]
                break
            }
            if p.child["any"] != nil {
                log::printf("%s: mixed datasize keys: %v", p.path, keys)
            }
            if printing {
                fmt::printf("/*%d*/\tuint16(xCondDataSize), %d, %d, %d,\n", pc, p.child_pc("16"), p.child_pc("32"), p.child_pc("64"))
            }
            pc += 4
        }
        "ismem" => {
            if (keys.length() == 1) and (keys[0] == "any") {
                next = p.child["any"]
                break
            }
            if p.child["any"] != nil {
                log::printf("%s: mixed ismem keys: %v", p.path, keys)
            }
            if printing {
                fmt::printf("/*%d*/\tuint16(xCondIsMem), %d, %d,\n", pc, p.child_pc("0"), p.child_pc("1"))
            }
            pc += 3
        }
        "op" => {
            ops[keys[0]] = true
            if printing {
                fmt::printf("/*%d*/\tuint16(xSetOp), uint16(%s),\n", pc, keys[0])
            }
            next = p.child[keys[0]]
            pc += 2
        }
        "read" => {
            if printing {
                fmt::printf("/*%d*/\tuint16(xRead%s),\n", pc, x_op(keys[0]))
            }
            next = p.child[keys[0]]
            pc += 1
        }
        "arg" => {
            if printing {
                fmt::printf("/*%d*/\tuint16(xArg%s),\n", pc, x_op(keys[0]))
            }
            next = p.child[keys[0]]
            pc += 1
        }
        "match" => {
            if printing {
                fmt::printf("/*%d*/\tuint16(xMatch),\n", pc)
            }
            pc += 1
            return pc
        }
    }
    if next != nil {
        pc = print_decoder_pass(next, pc, printing, ops)
    }
    for key_3 in keys {
        let q = p.child[key_3]
        if (q.pc == 0) or (q.pc == pc) {
            pc = print_decoder_pass(q, pc, printing, ops)
        }
    }
    return pc
}

// childPC returns the PC for the given child key.
// If the key is not present, it returns PC 0,
// which is known to be an xFail instruction.
function (p: &Prog).child_pc(key: string) -> integer {
    let q = p.child[key]
    if q == nil {
        return 0
    }
    return q.pc
}

// isLower reports whether c is an ASCII lower case letter.
function is_lower(c: byte) -> boolean {
    return ('a' <= c) and (c <= 'z')
}

// isLetterDigit reports whether c is an ASCII letter or digit.
function is_letter_digit(c: byte) -> boolean {
    return (('a' <= c) and (c <= 'z')) or (('A' <= c) and (c <= 'Z')) or (('0' <= c) and (c <= '9'))
}

// xOp converts arg, an Intel manual shorthand, into a decoder opcode suffix.
// The standard form is LeadingUpperLetter with a few punctuation symbols
// turned into purely lower case words: M16and32, M16colon32, CR0dashCR7.
function x_op(arg: string) -> string {
    let mutable buf: [byte] = nil
    {
        let mutable i = 0
        while i < arg.length() {
            let mutable c = arg[i]
            if is_lower(c) and ((i == 0) or not is_letter_digit(arg[i - 1])) {
                c -= 'a' - 'A'
            }
            buf = buf.appending(c)
            i += 1
        }
    }
    return arg_fix.replace((buf as string))
}

let arg_fix = strings::new_replacer("/R", "SlashR", "/", "", "<", "", ">", "", "+", "plus", "-", "dash", ":", "colon", "&", "and", "ST(0)", "ST", "ST(I)", "STi", "ST(I)+Op", "STi")
