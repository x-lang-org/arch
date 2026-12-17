// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Power64spec reads the “Power ISA V2.07” Manual
// to collect instruction encoding details and writes those details to standard output
// in CSV format.
//
// Usage:
//
//	ppc64spec PowerISA_V2.07_PUBLIC.pdf >ppc64.csv
//
// Each CSV line contains four fields:
//
//	instruction
//		The instruction heading, such as "AAD imm8".
//	mnemonic
//		The instruction mnemonics, separated by | symbols.
//	encoding
//		The instruction encoding, a sequence of name@startbit| describing each bit field in turn.
//	tags
//		For now, empty.
//
// For more on the exact meaning of these fields, see the Power manual.

module main

import bufio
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
    export text: string `json:"Text"`,
    export enc: string `json:"Enc"`,
}

const DEBUG_PAGE = 0

let mutable stdout: &bufio::Writer

function main() {
    log::set_flags(0)
    log::set_prefix("ppc64spec: ")
    if os::args.length() != 2 {
        fmt::fprintf(os::stderr, "usage: ppc64spec file.pdf\n")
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
    let mutable all = ([Inst]) { Inst { name: "Count Leading Zeros Word X-form", text: "cntlzw RA, RS (Rc=0)\ncntlzw. RA, RS (Rc=1)", enc: "31@0|RS@6|RA@11|///@16|26@21|Rc@31|" } }
    for (j, headline) in inst_list {
        for inst in all {
            if headline == inst.name {
                inst_list[j] = ""
                break
            }
        }
    }
    let n = f.num_page()
    {
        let mutable page_num = 1
        while page_num <= n {
            if (DEBUG_PAGE > 0) and (page_num != DEBUG_PAGE) {
                page_num += 1
                continue
            }
            let p = f.page(page_num)
            let table = parse_page(page_num, p)
            if table.length() == 0 {
                page_num += 1
                continue
            }
            label 'inst_loop:
            for inst_1 in table {
                for (j_1, headline_1) in inst_list {
                    if inst_1.name == headline_1 {
                        inst_list[j_1] = ""
                        continue 'inst_loop
                    }
                }
                fmt::fprintf(os::stderr, "page %d: unexpected instruction %q\n", page_num, inst_1.name)
            }
            all = all.extend(table)
            page_num += 1
        }
    }
    if DEBUG_PAGE == 0 {
        for headline_2 in inst_list {
            if headline_2 != "" {
                when headline_2 is {
                    _ => {
                        fmt::fprintf(os::stderr, "missing instruction %q\n", headline_2)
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
    stdout = bufio::new_writer(os::stdout)
    for inst_2 in all {
        fmt::fprintf(stdout, "%q,%q,%q,%q\n", inst_2.name, strings::replace(inst_2.text, "\n", "|", -1), inst_2.enc, "")
    }
    stdout.flush()
}

function inst_headings(outline: pdf::Outline) -> [string] {
    return append_inst_headings(outline, nil)
}

let inst_re = regexp::must_compile(" ([A-Z0-9]+-form|Byte|Word|Doubleword|Halfword)($| \\[)")

let section_re = regexp::must_compile("^[0-9A-Z]+\\.[0-9]")

function append_inst_headings(outline: pdf::Outline, mutable list: [string]) -> [string] {
    if strings::contains(outline.title, "Variable Length Encoding (VLE) Encoding") {
        for child in outline.child {
            vle = append_inst_headings(child, vle)
        }
        return list
    }
    if inst_re.match_string(outline.title) and not section_re.match_string(outline.title) {
        list = list.appending(outline.title)
    }
    if outline.title == "Transaction Abort Word Conditional" {
        list = list.appending(outline.title + " X-form")
    }
    for child_1 in outline.child {
        list = append_inst_headings(child_1, list)
    }
    return list
}

const INCH = 72.0

function parse_page(num: integer, p: pdf::Page) -> [Inst] {
    let content = p.content()
    let mutable text: [pdf::Text] = nil
    for t in content.text {
        text = text.appending(t)
    }
    text = find_words(text)
    if DEBUG_PAGE > 0 {
        for t_1 in text {
            fmt::println(t_1)
        }
        for r in content.rect {
            fmt::println(r)
        }
    }
    let mutable insts: [Inst] = nil
    loop {
        while (text.length() > 0) and not match(text[0], "Helvetica-BoldOblique", 11, "") and not match(text[0], "Arial,BoldItalic", 11, "") and not match(text[0], "Arial,BoldItalic", 10, "") {
            text = text[1..]
        }
        if text.length() == 0 {
            break
        }
        let mutable heading = text[0].s
        text = text[1..]
        while (text.length() > 0) and (match(text[0], "Helvetica-BoldOblique", 11, "") or match(text[0], "Arial,BoldItalic", 11, "") or match(text[0], "Arial,BoldItalic", 10, "")) {
            heading += " " + text[0].s
            text = text[1..]
        }
        heading = strings::replace(heading, "]", "] ", -1)
        heading = strings::replace(heading, "  ", " ", -1)
        heading = strings::replace(heading, "rEVX-form", "r EVX-form", -1)
        heading = strings::replace(heading, "eX-form", "e X-form", -1)
        heading = strings::replace(heading, "mSD4-form", "m SD4-form", -1)
        heading = strings::replace(heading, "eSCI8-form", "e SCI8-form", -1)
        heading = strings::trim_space(heading)
        if is_vle(heading) {
            continue
        }
        if (text.length() == 0) or (not match(text[0], "Helvetica", 9, "") and not match(text[0], "Helvetica-BoldOblique", 9, "") and not match(text[0], "Arial", 9, "") and not match(text[0], "Arial", 10, "")) {
            continue
        }
        let mutable mnemonic = ""
        let mutable y = text[0].y
        let x0 = text[0].x
        while (text.length() > 0) and (match(text[0], "Helvetica", 9, "") or match(text[0], "Helvetica-BoldOblique", 9, "") or match(text[0], "Arial", 9, "") or match(text[0], "Courier", 8, "") or match(text[0], "LucidaConsole", 7.17, "") or (text[0].y == y)) {
            if text[0].y != y {
                if math::abs(text[0].x - x0) > 4 {
                    break
                }
                mnemonic += "\n"
                y = text[0].y
            } else if mnemonic != "" {
                mnemonic += " "
            }
            mnemonic += text[0].s
            text = text[1..]
        }
        let (bits, i) = read_bit_box(heading, content, text, num)
        if i == 0 {
            continue
        }
        insts = insts.appending(Inst { name: heading, text: mnemonic, enc: bits })
    }
    return insts
}

let mutable vle = ([string]) { "System Call C-form,ESC-form" }

function is_vle(s: string) -> boolean {
    for v in vle {
        if s == v {
            return true
        }
    }
    return false
}

function read_bit_box(headline: string, content: pdf::Content, text: [pdf::Text], page_num: integer) -> (string, integer) {
    let mutable i = 0
    if (text.length() == 0) or (not match(text[i], "Helvetica", 9, "") and not match(text[i], "Helvetica", 7.26, "") and not match(text[i], "Arial", 9, "") and not match(text[i], "Arial", 7.98, "") and not match(text[i], "Arial", 7.2, "")) {
        fmt::fprintf(os::stderr, "page %d: no bit fields for %q\n", page_num, headline)
        if text.length() > 0 {
            fmt::fprintf(os::stderr, "\tlast text: %v\n", text[0])
        }
        return ("", 0)
    }
    let mutable sz = text[i].font_size
    let mutable y2 = text[i].y
    let mutable x2 = 0.0
    while (i < text.length()) and (text[i].y == y2) {
        if x2 < (text[i].x + text[i].w) {
            x2 = text[i].x + text[i].w
        }
        i += 1
    }
    y2 += sz / 2
    if (i >= text.length()) or (text[i].s != "0") {
        if headline == "Transaction Abort Doubleword Conditional X-form" {
            return ("31@0|TO@6|RA@11|RB@16|814@21|1@31|", i)
        }
        if headline == "Add Scaled Immediate SCI8-form" {
            return ("06@0|RT@6|RA@11|8@16|Rc@20|F@21|SCL@22|UI8@24|", i)
        }
        fmt::fprintf(os::stderr, "page %d: no bit numbers for %s\n", page_num, headline)
        if i < text.length() {
            fmt::fprintf(os::stderr, "\tlast text: %v\n", text[i])
        }
        return ("", 0)
    }
    sz = text[i].font_size
    let y1 = text[i].y
    let x1 = text[i].x
    while (i < text.length()) and (text[i].y == y1) {
        if x2 < (text[i].x + text[i].w) {
            x2 = text[i].x + text[i].w
        }
        i += 1
    }
    if DEBUG_PAGE > 0 {
        fmt::println("encoding box", x1, y1, x2, y2, i, text[0], text[i])
    }
    let mutable bottom: pdf::Rect = pdf::Rect {}
    let mutable top: pdf::Rect = pdf::Rect {}
    const Y_MARGIN = 0.25 * 72
    const X_MARGIN = 1 * 72
    for r in content.rect {
        if (x1 < 306) != (r.max.x < 306) {
            continue
        }
        if ((r.max.y - r.min.y) < 2) and ((x1 - X_MARGIN) < r.min.x) and (r.min.x < x1) and (x2 < r.max.x) and (r.max.x < (x2 + X_MARGIN)) {
            if ((y1 - Y_MARGIN) < r.min.y) and (r.min.y < y1) {
                bottom = r
            }
            if (y2 < r.min.y) and (r.min.y < (y2 + 8)) {
                top = r
            }
        }
    }
    if bottom.min.x == 0 {
        for r_1 in content.rect {
            if (x1 < 306) != (r_1.max.x < 306) {
                continue
            }
            if ((r_1.max.y - r_1.min.y) < 2) and ((x1 - X_MARGIN) < r_1.min.x) and (r_1.min.x < x1) and (x2 < r_1.max.x) and (r_1.max.x < (x2 + X_MARGIN)) {
                if ((y1 + (sz / 2)) < r_1.min.y) and (r_1.min.y < y2) {
                    bottom = r_1
                }
            }
        }
    }
    if DEBUG_PAGE > 0 {
        fmt::println("top", top, "bottom", bottom)
    }
    const Ε = 0.1 * 72
    let mutable bars: [pdf::Rect] = nil
    for r_2 in content.rect {
        if ((r_2.max.x - r_2.min.x) < 2) and (math::abs(r_2.min.y - bottom.min.y) < Ε) and (math::abs(r_2.max.y - top.min.y) < Ε) and ((bottom.min.x < 306) == (r_2.max.x < 306)) {
            bars = bars.appending(r_2)
        }
    }
    sort::sort((bars as RectHorizontal))
    let mutable out = ""
    {
        let mutable i_1 = 0
        while i_1 < (bars.length() - 1) {
            let mutable sub: [pdf::Text] = nil
            let (x1_1, mutable x2_1) = (bars[i_1].min.x, bars[i_1 + 1].min.x)
            for t in content.text {
                let tx = t.x + (t.w / 2)
                let ty = t.y + (t.font_size / 4)
                if (x1_1 < tx) and (tx < x2_1) and (y1 < ty) and (ty < y2) {
                    sub = sub.appending(t)
                }
            }
            let mutable str: [string] = nil
            for t_1 in find_words(sub) {
                str = str.appending(t_1.s)
            }
            let s = strings::join(str, "@")
            out += s + "|"
            i_1 += 1
        }
    }
    if out == "" {
        fmt::fprintf(os::stderr, "page %d: no bit encodings for %s\n", page_num, headline)
    }
    return (out, i)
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
    return (t.font == font) and ((size == 0) or (math::abs(t.font_size - size) < 0.1)) and strings::contains(t.s, substr)
}

function find_words(mutable chars: [pdf::Text]) -> [pdf::Text] {
    let mutable words: [pdf::Text] = nil
    _ = words
    const NUDGE = 1.5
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
    let mutable col1: [pdf::Text] = nil
    let mutable col2: [pdf::Text] = nil
    for w in words {
        if w.x > 306 {
            col2 = col2.appending(w)
        } else {
            col1 = col1.appending(w)
        }
    }
    return col1.extend(col2)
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
