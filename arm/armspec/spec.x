// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Armspec reads the “ARM Architecture Reference Manual”
// to collect instruction encoding details and writes those details to standard output
// in JSON format.
//
// # Warning Warning Warning
//
// This program is unfinished. It is being published in this incomplete form
// for interested readers, but do not expect it to be runnable or useful.

module main

import bufio
import bytes
import encoding.json
import fmt
import log
import math
import os
import regexp
import sort
import strconv
import strings
import "rsc.io/pdf"

export struct Inst {
    export name: string `json:"Name"`,
    export id: string `json:"ID"`,
    export bits: string `json:"Bits"`,
    export arch: string `json:"Arch"`,
    export syntax: [string] `json:"Syntax"`,
    export code: string `json:"Code"`,
}

const DEBUG_PAGE = 0

let mutable stdout: &bufio::Writer

function main() {
    log::set_flags(0)
    log::set_prefix("armspec: ")
    if os::args.length() != 2 {
        fmt::fprintf(os::stderr, "usage: armspec file.pdf\n")
        os::exit(2)
    }
    let (f, err) = pdf::open(os::args[1])
    if err != nil {
        log::fatal(err)
    }
    let mutable inst_list = inst_headings(f.outline())
    if inst_list.length() < 200 {
        log::fatalf("only found %d instructions in table of contents", inst_list.length())
    }
    stdout = bufio::new_writer(os::stdout)
    fmt::fprintf(stdout, "[")
    let mutable num_table = 0
    defer stdout.flush()
    let n = f.num_page()
    {
        let mutable page_num = 1
        label 'page_loop:
        while page_num <= n {
            if (DEBUG_PAGE > 0) and (page_num != DEBUG_PAGE) {
                page_num += 1
                continue
            }
            if page_num > 1127 {
                break
            }
            let p = f.page(page_num)
            let (name, table) = parse_page(page_num, p)
            if name == "" {
                page_num += 1
                continue
            }
            if table.length() < 1 {
                if false {
                    fmt::fprintf(os::stderr, "no encodings for instruction %q (page %d)\n", name, page_num)
                }
                page_num += 1
                continue
            }
            for inst in table {
                if num_table > 0 {
                    fmt::fprintf(stdout, ",")
                }
                num_table += 1
                let (js, _) = json::marshal(inst)
                fmt::fprintf(stdout, "\n%s", js_fix.replace((js as string)))
            }
            for (j, headline) in inst_list {
                if name == headline {
                    inst_list[j] = ""
                    page_num += 1
                    continue 'page_loop
                }
            }
            fmt::fprintf(os::stderr, "unexpected instruction %q (page %d)\n", name, page_num)
            page_num += 1
        }
    }
    fmt::fprintf(stdout, "\n]\n")
    stdout.flush()
    if DEBUG_PAGE == 0 {
        for headline_1 in inst_list {
            if headline_1 != "" {
                when headline_1 is {
                    _ => {
                        fmt::fprintf(os::stderr, "missing instruction %q\n", headline_1)
                    }
                    "CHKA" => {
                    }
                    "CPS" => {
                    }
                    "CPY" => {
                    }
                    "ENTERX" => {
                    }
                    "F* (former VFP instruction mnemonics)" => {
                    }
                    "HB, HBL, HBLP, HBP" => {
                    }
                    "LEAVEX" => {
                    }
                    "MOV (shifted register)" => {
                    }
                    "NEG" => {
                    }
                    "RFE" => {
                    }
                    "SMC (previously SMI)" => {
                    }
                    "SRS" => {
                    }
                    "SUBS PC, LR and related instructions" => {
                    }
                    "VAND (immediate)" => {
                    }
                    "VCLE (register)" => {
                    }
                    "VCLT (register)" => {
                    }
                    "VORN (immediate)" => {
                    }
                }
            }
        }
    }
}

function inst_headings(outline: pdf::Outline) -> [string] {
    return append_inst_headings(outline, nil)
}

let inst_re = regexp::must_compile("A[\\d.]+ Alphabetical list of instructions")

let child_re = regexp::must_compile("A[\\d.]+ (.+)")

let section_re = regexp::must_compile("^A[\\d.]+$")

let bit_re = regexp::must_compile("^( |[01]|\\([01]\\))*$")

function append_inst_headings(outline: pdf::Outline, mutable list: [string]) -> [string] {
    if inst_re.match_string(outline.title) {
        for child in outline.child {
            let m = child_re.find_string_submatch(child.title)
            if m == nil {
                fmt::fprintf(os::stderr, "cannot parse section title: %s\n", child.title)
                continue
            }
            list = list.appending(m[1])
        }
    }
    for child_1 in outline.child {
        list = append_inst_headings(child_1, list)
    }
    return list
}

const INCH = 72.0

function parse_page(num: integer, p: pdf::Page) -> (string, [Inst]) {
    let mutable name: string = ""
    _ = name
    let mutable table: [Inst] = nil
    _ = table
    let content = p.content()
    let mutable text: [pdf::Text] = nil
    for t in content.text {
        if match(t, "Times-Roman", 7.2, "") {
            t.font_size = 9
        }
        if match(t, "Times-Roman", 6.72, "") and ('0' <= t.s[0]) and (t.s[0] <= '9') {
            t.s = (("⁰¹²³⁴⁵⁶⁷⁸⁹" as [character])[t.s[0] - '0'] as string)
            t.font_size = 9
            t.y -= 2.28
        }
        if t.font == "Gen_Arial" {
            continue
        }
        text = text.appending(t)
    }
    text = find_words(text)
    for (i, t_1) in text {
        if t_1.font == "Times" {
            t_1.font = "Times-Roman"
            text[i] = t_1
        }
    }
    if DEBUG_PAGE > 0 {
        for t_2 in text {
            fmt::println(t_2)
        }
        for r in content.rect {
            fmt::println(r)
        }
    }
    let mutable out = text[..<0]
    let mutable skip = false
    for t_3 in text {
        if match(t_3, "Helvetica", 8, "A") or match(t_3, "Helvetica", 8, "ARM DDI") or match(t_3, "Helvetica-Oblique", 8, "Copyright") {
            continue
        }
        if match(t_3, "Helvetica-Bold", 12, "") and (section_re.match_string(t_3.s) or (t_3.s == "Alphabetical list of instructions")) {
            skip = true
            continue
        }
        if skip and match(t_3, "Times-Roman", 9, "") {
            continue
        }
        skip = false
        out = out.appending(t_3)
    }
    text = out
    if (text.length() == 0) or (not match(text[0], "Helvetica-Oblique", 8, "Instruction Details") and not match(text[0], "Times-Roman", 9, "Instruction Details")) {
        return ("", nil)
    }
    text = text[1..]
    let is_section = function(text_1: [pdf::Text], i_1: integer) -> integer {
        if ((i_1 + 2) <= text_1.length()) and match(text_1[i_1], "Helvetica-Bold", 10, "") and section_re.match_string(text_1[i_1].s) and match(text_1[i_1 + 1], "Helvetica-Bold", 10, "") {
            return 2
        }
        if ((i_1 + 1) <= text_1.length()) and match(text_1[i_1], "Helvetica-Bold", 10, "") and child_re.match_string(text_1[i_1].s) {
            return 1
        }
        return 0
    }
    {
        let mutable d = is_section(text, 0)
        while d != 0 {
            let mutable i_2 = d
            while (i_2 < text.length()) and not match(text[i_2], "Helvetica-Bold", 9, "Encoding") and not match(text[i_2], "Helvetica-Bold", 10, "") {
                i_2 += 1
            }
            if is_section(text, i_2) == 0 {
                break
            }
            text = text[i_2..]
            d = is_section(text, 0)
        }
    }
    let mutable d_1 = is_section(text, 0)
    if d_1 == 0 {
        if DEBUG_PAGE > 0 {
            fmt::printf("non-inst-headline: %v\n", text[0])
        }
        check_no_encodings(num, text)
        return ("", nil)
    }
    if d_1 == 2 {
        name = text[1].s
        text = text[2..]
    } else if d_1 == 1 {
        let m = child_re.find_string_submatch(text[0].s)
        name = m[1]
        text = text[1..]
    }
    while (text.length() > 0) and match(text[0], "Helvetica-Bold", 10, "") {
        name += " " + text[0].s
        text = text[1..]
    }
    while (text.length() > 0) and (match(text[0], "Times-Roman", 9, "") or match(text[0], "LucidaSansTypewriteX", 6.48, "") or match(text[0], "Times-Bold", 10, "Note")) {
        text = text[1..]
    }
    let mutable warned = false
    {
        let mutable i_3 = 0
        while i_3 < text.length() {
            if match(text[i_3], "Helvetica-Bold", 10, "Assembler syntax") or match(text[i_3], "Helvetica-Bold", 9, "Modified operation in ThumbEE") or match(text[i_3], "Helvetica-Bold", 9, "Unallocated memory hints") or match(text[i_3], "Helvetica-Bold", 9, "Related encodings") or match(text[i_3], "Times-Roman", 9, "Figure A") or match(text[i_3], "Helvetica-Bold", 9, "Table A") or match(text[i_3], "Helvetica-Bold", 9, "VFP Instructions") or match(text[i_3], "Helvetica-Bold", 9, "VFP instructions") or match(text[i_3], "Helvetica-Bold", 9, "VFP vectors") or match(text[i_3], "Helvetica-Bold", 9, "FLDMX") or match(text[i_3], "Helvetica-Bold", 9, "FSTMX") or match(text[i_3], "Helvetica-Bold", 9, "Advanced SIMD and VFP") {
                check_no_encodings(num, text[i_3..])
                break
            }
            if match(text[i_3], "Helvetica-Bold", 9, "Figure A") {
                let y = text[i_3].y
                i_3 += 1
                while (i_3 < text.length()) and (math::abs(text[i_3].y - y) < 2) {
                    i_3 += 1
                }
                continue
            }
            if not match(text[i_3], "Helvetica-Bold", 9, "Encoding") {
                if not warned {
                    warned = true
                    fmt::fprintln(os::stderr, "page", num, ": unexpected:", text[i_3])
                }
                i_3 += 1
                continue
            }
            let mutable inst = Inst { name: name }
            let mutable enc = text[i_3].s
            let x = text[i_3].x
            i_3 += 1
            while (i_3 < text.length()) and (text[i_3].x > (x + 36)) {
                if inst.arch != "" {
                    inst.arch += " "
                }
                inst.arch += text[i_3].s
                i_3 += 1
            }
            while (i_3 < text.length()) and (match(text[i_3], "LucidaSansTypewriteX", 6.48, "") or (text[i_3].x > (x + 36))) {
                if text[i_3].x < (x + (0.25 * INCH)) {
                    inst.syntax = inst.syntax.appending(text[i_3].s)
                } else {
                    let mutable s = inst.syntax[inst.syntax.length() - 1]
                    if not strings::contains(s, "\t") {
                        s += "\t"
                    } else {
                        s += " "
                    }
                    s += text[i_3].s
                    inst.syntax[inst.syntax.length() - 1] = s
                }
                i_3 += 1
            }
            let mutable bits: string = ""
            let mutable abits: string = ""
            let mutable aenc: string = ""
            (bits, i_3) = read_bit_box(inst.name, inst.syntax, content, text, i_3)
            if strings::contains(enc, " / ") {
                if (i_3 < text.length()) and match(text[i_3], "Times-Roman", 8, "") {
                    (abits, i_3) = read_bit_box(inst.name, inst.syntax, content, text, i_3)
                } else {
                    abits = bits
                }
                let slash = strings::index(enc, " / ")
                aenc = "Encoding " + enc[slash + " / ".length()..]
                enc = enc[..<slash]
            }
            let mutable y0 = -1 * INCH
            let mutable tab = 0.0
            while (i_3 < text.length()) and match(text[i_3], "LucidaSansTypewriteX", 6.48, "") {
                let mutable t_4 = text[i_3]
                i_3 += 1
                if math::abs(t_4.y - y0) < 3 {
                    inst.code += " " + t_4.s
                    continue
                }
                if inst.code != "" {
                    inst.code += "\n"
                }
                if t_4.x > (x + (0.1 * INCH)) {
                    if tab == 0 {
                        tab = t_4.x - x
                    }
                    inst.code += strings::repeat("\t", ((((t_4.x - x) / tab) + 0.5) as integer))
                } else {
                    tab = 0
                }
                inst.code += t_4.s
                y0 = t_4.y
            }
            inst.id = strings::trim_prefix(enc, "Encoding ")
            inst.bits = bits
            table = table.appending(inst)
            if abits != "" {
                inst.id = strings::trim_prefix(aenc, "Encoding ")
                inst.bits = abits
                table = table.appending(inst)
            }
        }
    }
    return (name, table)
}

function read_bit_box(name: string, syntax: [string], content: pdf::Content, text: [pdf::Text], mutable i: integer) -> (string, integer) {
    let mutable y2 = 0.0
    let mutable x1 = 0.0
    let mutable x2 = 0.0
    while (i < text.length()) and match(text[i], "Times-Roman", 8, "") {
        if y2 == 0 {
            y2 = text[i].y
        }
        if x1 == 0 {
            x1 = text[i].x
        }
        i += 1
    }
    let mutable y1 = 0.0
    let mutable dy1 = 0.0
    while (i < text.length()) and match(text[i], "Times-Roman", 9, "") {
        if x2 < (text[i].x + text[i].w) {
            x2 = text[i].x + text[i].w
        }
        y1 = text[i].y
        dy1 = text[i].font_size
        i += 1
    }
    if DEBUG_PAGE > 0 {
        fmt::println("encoding box", x1, y1, x2, y2)
    }
    let mutable bottom: pdf::Rect = pdf::Rect {}
    let mutable top: pdf::Rect = pdf::Rect {}
    const Y_MARGIN = 0.25 * 72
    const X_MARGIN = 2 * 72
    for r in content.rect {
        if ((r.max.y - r.min.y) < 2) and ((x1 - X_MARGIN) < r.min.x) and (r.min.x < x1) and (x2 < r.max.x) and (r.max.x < (x2 + X_MARGIN)) {
            if ((y1 - Y_MARGIN) < r.min.y) and (r.min.y < y1) {
                bottom = r
            }
            if ((y1 + dy1) < r.min.y) and (r.min.y < y2) {
                top = r
            }
        }
    }
    if DEBUG_PAGE > 0 {
        fmt::println("top", top, "bottom", bottom)
    }
    const Ε = 0.1 * 72
    let mutable bars: [pdf::Rect] = nil
    for r_1 in content.rect {
        if ((r_1.max.x - r_1.min.x) < 2) and (math::abs(r_1.min.y - bottom.min.y) < Ε) and (math::abs(r_1.max.y - top.min.y) < Ε) {
            bars = bars.appending(r_1)
        }
    }
    sort::sort((bars as RectHorizontal))
    let mutable nbit = 32
    let dx = top.max.x - top.min.x
    if (top.max.x - top.min.x) < (4 * 72) {
        nbit = 16
    }
    let mutable total = 0
    let buf: bytes::Buffer = bytes::Buffer {}
    {
        let mutable i_1 = 0
        while i_1 < (bars.length() - 1) {
            if i_1 > 0 {
                fmt::fprintf(&buf, "|")
            }
            let mutable sub: [pdf::Text] = nil
            let (mutable x1_1, mutable x2_1) = (bars[i_1].min.x, bars[i_1 + 1].min.x)
            for t in content.text {
                let tx = t.x + (t.w / 2)
                let ty = t.y + (t.font_size / 2)
                if (x1_1 < tx) and (tx < x2_1) and (y1 < ty) and (ty < y2) {
                    sub = sub.appending(t)
                }
            }
            let mutable str: [string] = nil
            for t_1 in find_words(sub) {
                str = str.appending(t_1.s)
            }
            let mutable s = strings::join(str, " ")
            s = strings::replace(s, ")(", ") (", -1)
            let n = strings::fields(s).length()
            let b = (((((nbit as float) * (x2_1 - x1_1)) / dx) + 0.5) as integer)
            if n == b {
                for (j, f) in strings::fields(s) {
                    if j > 0 {
                        fmt::fprintf(&buf, "|")
                    }
                    fmt::fprintf(&buf, "%s", f)
                }
            } else {
                if n != 1 {
                    fmt::fprintf(os::stderr, "%s - %s - multi-field %d-bit encoding: %s\n", name, syntax, n, s)
                }
                fmt::fprintf(&buf, "%s:%d", s, b)
            }
            total += b
            i_1 += 1
        }
    }
    if (total != nbit) or (total == 0) {
        fmt::fprintf(os::stderr, "%s - %s - %d-bit encoding\n", name, syntax, total)
    }
    return (buf.string(), i)
}

export type RectHorizontal = [pdf::Rect]

export function (mutable x: RectHorizontal).swap(i: integer, j: integer) {
    (x[i], x[j]) = (x[j], x[i])
}

export function (x: RectHorizontal).less(i: integer, j: integer) -> boolean {
    return x[i].min.x < x[j].min.x
}

export function (x: RectHorizontal).len() -> integer {
    return x.length()
}

function check_no_encodings(num: integer, text: [pdf::Text]) {
    for t in text {
        if match(t, "Helvetica-Bold", 9, "Encoding") {
            fmt::fprintf(os::stderr, "page %d: unexpected encoding: %s\n", num, t.s)
        }
    }
}

function match(t: pdf::Text, font: string, size: float, substr: string) -> boolean {
    return (t.font == font) and (math::abs(t.font_size - size) < 0.1) and strings::contains(t.s, substr)
}

function find_words(mutable chars: [pdf::Text]) -> [pdf::Text] {
    let mutable words: [pdf::Text] = nil
    _ = words
    const NUDGE = 1
    sort::sort((chars as pdf::TextVertical))
    let mutable old = -100000.0
    for (i, c) in chars {
        if (c.y != old) and (math::abs(old - c.y) < NUDGE) {
            chars[i].y = old
        } else {
            old = c.y
        }
    }
    sort::sort((chars as pdf::TextVertical))
    {
        let mutable i_1 = 0
        while i_1 < chars.length() {
            let mutable j = i_1 + 1
            while (j < chars.length()) and (chars[j].y == chars[i_1].y) {
                j += 1
            }
            let mutable end: float = 0.0
            {
                let mutable k = i_1
                while k < j {
                    let ck = &chars[k]
                    let mutable s = ck.s
                    end = ck.x + ck.w
                    let char_space = ck.font_size / 6
                    let word_space = (ck.font_size * 2) / 3
                    let mutable l = k + 1
                    while l < j {
                        let cl = &chars[l]
                        if same_font(cl.font, ck.font) and (math::abs(cl.font_size - ck.font_size) < 0.1) and (cl.x <= (end + char_space)) {
                            s += cl.s
                            end = cl.x + cl.w
                            l += 1
                            continue
                        }
                        if same_font(cl.font, ck.font) and (math::abs(cl.font_size - ck.font_size) < 0.1) and (cl.x <= (end + word_space)) {
                            s += " " + cl.s
                            end = cl.x + cl.w
                            l += 1
                            continue
                        }
                        break
                    }
                    let mutable f = ck.font
                    f = strings::trim_suffix(f, ",Italic")
                    f = strings::trim_suffix(f, "-Italic")
                    words = words.appending(pdf::Text { font: f, font_size: ck.font_size, x: ck.x, y: ck.y, w: end - ck.x, s: s })
                    k = l
                }
            }
            i_1 = j
        }
    }
    return words
}

function same_font(mutable f1: string, mutable f2: string) -> boolean {
    f1 = strings::trim_suffix(f1, ",Italic")
    f1 = strings::trim_suffix(f1, "-Italic")
    f2 = strings::trim_suffix(f1, ",Italic")
    f2 = strings::trim_suffix(f1, "-Italic")
    return (strings::trim_suffix(f1, ",Italic") == strings::trim_suffix(f2, ",Italic")) or (f1 == "Symbol") or (f2 == "Symbol") or (f1 == "TimesNewRoman") or (f2 == "TimesNewRoman")
}

let js_fix = strings::new_replacer()

function print_table(name: string, table: [Inst]) {
    _ = strconv::atoi
}
