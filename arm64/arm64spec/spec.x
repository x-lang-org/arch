// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// arm64spec reads the ``ARMv8-A Reference Manual''
// to collect instruction encoding details and writes those
// details to standard output in JSON format.
// usage: arm64spec file.pdf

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
    export bits: string `json:"Bits"`,
    export arch: string `json:"Arch"`,
    export syntax: string `json:"Syntax"`,
    export code: string `json:"Code"`,
    export alias: string `json:"Alias"`,
}

const DEBUG_PAGE = 0

let mutable stdout: &bufio::Writer

function check(e: Error) {
    if e != nil {
        panic(e)
    }
}

function main() {
    log::set_flags(0)
    log::set_prefix("arm64spec: ")
    if os::args.length() != 2 {
        fmt::fprintf(os::stderr, "usage: arm64spec file.pdf\n")
        os::exit(2)
    }
    let (f, mutable err) = pdf::open(os::args[1])
    if err != nil {
        log::fatal(err)
    }
    let mutable inst_list = inst_headings(f.outline())
    if DEBUG_PAGE == 0 {
        fmt::println("the number of instructions:", inst_list.length())
    }
    if inst_list.length() < 200 {
        log::fatalf("only found %d instructions in table of contents", inst_list.length())
    }
    let (file, _tmp) = os::create("inst.json")
    err = _tmp
    check(err)
    let w = bufio::new_writer(file)
    (_, err) = w.write_string("[")
    check(err)
    let mutable num_table = 0
    defer w.flush()
    defer file.close()
    let n = f.num_page()
    {
        let mutable page_num = 435
        label 'page_loop:
        while page_num <= n {
            if (DEBUG_PAGE > 0) and (page_num != DEBUG_PAGE) {
                page_num += 1
                continue
            }
            if page_num == 770 {
                page_num += 1
                continue
            }
            if page_num > 1495 {
                break
            }
            let p = f.page(page_num)
            let (name, table) = parse_page(page_num, p, f)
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
                    (_, err) = w.write_string(js_fix.replace(","))
                    check(err)
                    (_, err) = w.write_string("\n")
                    check(err)
                }
                num_table += 1
                let (js, _) = json::marshal(inst)
                (_, err) = w.write_string(js_fix.replace((js as string)))
                check(err)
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
    (_, err) = w.write_string("\n]\n")
    check(err)
    w.flush()
    if DEBUG_PAGE == 0 {
        for headline_1 in inst_list {
            if headline_1 != "" {
                fmt::fprintf(os::stderr, "missing instruction %q\n", headline_1)
            }
        }
    }
}

function inst_headings(outline: pdf::Outline) -> [string] {
    return append_inst_headings(outline, nil)
}

let inst_re = regexp::must_compile("C[\\d.]+ Alphabetical list of A64 base instructions")

let inst_re_a = regexp::must_compile("C[\\d.]+ Alphabetical list of A64 floating-point and Advanced SIMD instructions")

let child_re = regexp::must_compile("C[\\d.]+ (.+)")

let section_re = regexp::must_compile("^C[\\d.]+$")

let bit_re = regexp::must_compile("^( |[01]|\\([01]\\))*$")

export let immre = regexp::must_compile("^imm[\\d]+$")

function append_inst_headings(outline: pdf::Outline, mutable list: [string]) -> [string] {
    if inst_re.match_string(outline.title) or inst_re_a.match_string(outline.title) {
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

function parse_page(num: integer, p: pdf::Page, f: &pdf::Reader) -> (string, [Inst]) {
    let mutable name: string = ""
    _ = name
    let mutable table: [Inst] = nil
    _ = table
    let content = p.content()
    let mutable text: [pdf::Text] = nil
    let mutable cross_two_page = true
    for t in content.text {
        text = text.appending(t)
    }
    text = find_words(text)
    if not (inst_re.match_string(text[1].s) or inst_re_a.match_string(text[1].s)) or (text.length() == 0) or not section_re.match_string(text[2].s) {
        return ("", nil)
    }
    for t_1 in text {
        if match(t_1, "Arial,Bold", 10, "Assembler symbols") {
            cross_two_page = false
            break
        }
    }
    let mutable ncontent: pdf::Content = pdf::Content {}
    let mutable npagebox = false
    let mutable cross_three_page = false
    let mutable noffset = ""
    if cross_two_page == true {
        let np = f.page(num + 1)
        ncontent = np.content()
        let mutable ntext: [pdf::Text] = nil
        for t_2 in ncontent.text {
            ntext = ntext.appending(t_2)
        }
        ntext = find_words(ntext)
        if (ntext.length() == 0) or section_re.match_string(ntext[2].s) {
            ntext = text[..<0]
        } else {
            for t_3 in ntext {
                if match(t_3, "Arial,Bold", 10, "offset") {
                    noffset = t_3.s
                    npagebox = true
                }
                if match(t_3, "Arial,Bold", 10, "Assembler symbols") {
                    cross_three_page = false
                } else {
                    cross_three_page = true
                }
                text = text.appending(t_3)
            }
        }
    }
    if cross_three_page == true {
        let n_np = f.page(num + 2)
        let n_ncontent = n_np.content()
        let mutable n_ntext: [pdf::Text] = nil
        for t_4 in n_ncontent.text {
            n_ntext = n_ntext.appending(t_4)
        }
        n_ntext = find_words(n_ntext)
        if (n_ntext.length() == 0) or section_re.match_string(n_ntext[2].s) {
            n_ntext = text[..<0]
        } else {
            for t_5 in n_ntext {
                text = text.appending(t_5)
            }
        }
    }
    let mutable out = text[..<0]
    let mutable alias_ = ""
    for t_6 in text {
        if strings::contains(t_6.s, "instruction is used by the alias") or strings::contains(t_6.s, "instruction is an alias of") {
            let alias_t = strings::split_after(t_6.s, ".")
            alias_ = alias_t[0]
        }
        if match(t_6, "Arial-ItalicMT", 8, "") or match(t_6, "ArialMT", 8, "") {
            if DEBUG_PAGE > 0 {
                fmt::println("==the skip page footer is:==", t_6)
            }
            continue
        }
        if match(t_6, "TimesNewRoman", 9, "") or match(t_6, "TimesNewRomanPS-ItalicMT", 9, "") {
            if DEBUG_PAGE > 0 {
                fmt::println("==the skip body text is:==", t_6)
            }
            continue
        }
        out = out.appending(t_6)
    }
    text = out
    if (text.length() == 0) or not section_re.match_string(text[0].s) {
        return ("", nil)
    }
    name = text[1].s
    let mutable inst = Inst { name: name, alias: alias_ }
    text = text[2..]
    let mutable offset_mark = false
    let mutable k = 0
    {
        k = 0
        while k < text.length() {
            if not match(text[k], "Arial", 8, "31") {
                k += 1
            } else {
                break
            }
        }
    }
    if (k > 0) and match(text[k - 1], "Arial,Bold", 10, "") {
        offset_mark = true
        text = text[k - 1..]
    } else {
        text = text[k..]
    }
    let mutable bit_mark = false
    let mutable bits = ""
    {
        let mutable i = 0
        while i < text.length() {
            inst.bits = ""
            let mutable offset = ""
            let mutable abits = ""
            if offset_mark == true {
                while (i < text.length()) and not match(text[i], "Arial", 8, "") {
                    i += 1
                }
                if i < text.length() {
                    offset = text[i - 1].s
                    bit_mark = false
                    bits = ""
                } else {
                    break
                }
            }
            if bit_mark == false {
                if (npagebox == true) and (noffset == offset) {
                    (bits, i) = read_bit_box(name, ncontent, text, i)
                } else {
                    (bits, i) = read_bit_box(name, content, text, i)
                }
                bit_mark = true
                let mutable enc = false
                if i < (text.length() - 1) {
                    let mutable m = i
                    while (m < (text.length() - 1)) and not match(text[m], "Arial-BoldItalicMT", 9, "encoding") {
                        m += 1
                    }
                    if match(text[m], "Arial-BoldItalicMT", 9, "encoding") and (m < text.length()) {
                        enc = true
                        m = m + 1
                    }
                    if enc == true {
                        while (m < text.length()) and not match(text[m], "Arial,Bold", 10, "") and match(text[m], "LucidaSansTypewriteX", 6.48, "") {
                            if strings::contains(text[m].s, "then SEE") {
                                inst.code = text[m].s
                                break
                            } else {
                                m += 1
                            }
                        }
                    }
                }
            }
            label 'arch_loop:
            while i < text.length() {
                if not match(text[i], "Arial-BoldItalicMT", 9, "variant") or match(text[i], "Arial-BoldItalicMT", 9, "encoding") {
                    i += 1
                    continue
                }
                inst.arch = ""
                inst.arch += offset
                inst.arch += " "
                inst.arch += text[i].s
                inst.arch = strings::trim_space(inst.arch)
                i += 1
                let mutable sign = ""
                let mutable syn_mark = false
                while (i < text.length()) and match(text[i], "LucidaSansTypewriteX", 6.48, "") and (syn_mark == false) {
                    if (strings::contains(text[i].s, "==") or strings::contains(text[i].s, "!=")) and (syn_mark == false) {
                        sign = text[i].s
                        i += 1
                        continue
                    }
                    if syn_mark == false {
                        syn_mark = true
                        inst.syntax = ""
                        inst.syntax = text[i].s
                        i += 1
                    }
                }
                abits = bits
                if strings::contains(sign, "&&") {
                    let split = strings::split(sign, "&&")
                    {
                        let mutable k_1 = 0
                        while k_1 < split.length() {
                            if strings::contains(split[k_1], "==") and not strings::contains(split[k_1], "!") {
                                let tmp = strings::split(split[k_1], "==")
                                let prefix = strings::trim_space(tmp[0])
                                let value = strings::trim_space(tmp[1])
                                if strings::contains(bits, prefix) and not strings::contains(value, "x") {
                                    abits = strings::replace(abits, prefix, value, -1)
                                }
                            }
                            k_1 += 1
                        }
                    }
                } else if strings::contains(sign, "==") and not strings::contains(sign, "!") {
                    let split_1 = strings::split(sign, "==")
                    let prefix_1 = strings::trim_space(split_1[0])
                    let value_1 = strings::trim_space(split_1[1])
                    if strings::contains(bits, prefix_1) and not strings::contains(value_1, "x") {
                        abits = strings::replace(abits, prefix_1, value_1, -1)
                    }
                }
                if strings::contains(inst.syntax, "{2}") {
                    if not strings::contains(abits, "Q") {
                        fmt::fprintf(os::stderr, "instruction%s - syntax%s: is wrong!!\n", name, inst.syntax)
                    }
                    let syn = inst.syntax
                    let mutable bits_1 = abits
                    {
                        let mutable i_1 = 0
                        while i_1 < 2 {
                            if i_1 == 0 {
                                inst.bits = strings::replace(bits_1, "Q", "0", -1)
                                inst.syntax = strings::replace(syn, "{2}", "", -1)
                                table = table.appending(inst)
                            }
                            if i_1 == 1 {
                                inst.bits = strings::replace(bits_1, "Q", "1", -1)
                                inst.syntax = strings::replace(syn, "{2}", "2", -1)
                                table = table.appending(inst)
                            }
                            i_1 += 1
                        }
                    }
                } else {
                    inst.bits = abits
                    table = table.appending(inst)
                }
                if (offset_mark == true) and (i < text.length()) and match(text[i], "Arial-BoldItalicMT", 9, "variant") and not match(text[i], "Arial-BoldItalicMT", 9, "encoding") {
                    continue 'arch_loop
                } else {
                    break
                }
            }
        }
    }
    return (name, table)
}

function read_bit_box(name: string, content: pdf::Content, text: [pdf::Text], mutable i: integer) -> (string, integer) {
    let mutable y3 = 0.0
    let mutable x1 = 0.0
    while (i < text.length()) and match(text[i], "Arial", 8, "") {
        if y3 == 0 {
            y3 = text[i].y
        }
        if x1 == 0 {
            x1 = text[i].x
        }
        if text[i].y != y3 {
            break
        }
        i += 1
    }
    let mutable x2 = 0.0
    let mutable y2 = 0.0
    let mutable dy1 = 0.0
    while (i < text.length()) and match(text[i], "Arial", 8, "") {
        if x2 < (text[i].x + text[i].w) {
            x2 = text[i].x + text[i].w
        }
        if y2 == 0 {
            y2 = text[i].y
        }
        if text[i].y != y2 {
            break
        }
        dy1 = text[i].font_size
        i += 1
    }
    let mutable x3 = 0.0
    let mutable y1 = 0.0
    while (i < text.length()) and match(text[i], "Arial", 8, "") {
        if x3 < (text[i].x + text[i].w) {
            x3 = text[i].x + text[i].w
        }
        y1 = text[i].y
        if text[i].y != y1 {
            break
        }
        i += 1
    }
    let mutable below_flag = true
    if y1 == 0.0 {
        below_flag = false
        y1 = y2
    }
    if DEBUG_PAGE > 0 {
        fmt::println("encoding box", x1, y3, x2, y1)
    }
    let mutable bottom: pdf::Rect = pdf::Rect {}
    let mutable top: pdf::Rect = pdf::Rect {}
    const Y_MARGIN = 0.25 * 72
    const X_MARGIN = 2 * 72
    let mutable cont = 0
    if below_flag == true {
        for r in content.rect {
            cont = cont + 1
            if ((x1 - X_MARGIN) < r.min.x) and (r.min.x < x1) and (x2 < r.max.x) and (r.max.x < (x2 + X_MARGIN)) {
                if ((y1 - Y_MARGIN) < r.min.y) and (r.min.y < (y2 - dy1)) {
                    bottom = r
                }
                if ((y2 + dy1) < r.min.y) and (r.min.y < (y3 + Y_MARGIN)) {
                    top = r
                }
            }
        }
    } else {
        for r_1 in content.rect {
            cont = cont + 1
            if ((x1 - X_MARGIN) < r_1.min.x) and (r_1.min.x < x1) and (x2 < r_1.max.x) and (r_1.max.x < (x2 + X_MARGIN)) {
                if ((y1 - Y_MARGIN - dy1) < r_1.min.y) and (r_1.min.y < (y3 - dy1)) {
                    bottom = r_1
                }
                if ((y2 + dy1) < r_1.min.y) and (r_1.min.y < (y3 + Y_MARGIN)) {
                    top = r_1
                }
            }
        }
    }
    if DEBUG_PAGE > 0 {
        fmt::println("top", top, "bottom", bottom, "content.Rect number", cont)
    }
    const Ε = 0.5 * 72
    let mutable cont_1 = 0
    let mutable bars: [pdf::Rect] = nil
    for r_2 in content.rect {
        if (math::abs(r_2.min.x - r_2.max.x) < (bottom.max.x - bottom.min.x - (Ε / 2))) and (math::abs(r_2.min.y - bottom.min.y) < Ε) and (math::abs(r_2.max.y - top.min.y) < Ε) {
            cont_1 = cont_1 + 1
            bars = bars.appending(r_2)
        }
    }
    sort::sort((bars as RectHorizontal))
    if DEBUG_PAGE > 0 {
        fmt::println("==bars number==", cont_1)
    }
    let mutable nbit = 32
    let dx = top.max.x - top.min.x
    if (top.max.x - top.min.x) < (4 * 72) {
        nbit = 16
    }
    let mutable total = 0
    let buf: bytes::Buffer = bytes::Buffer {}
    {
        let mutable i_1 = 0
        while i_1 < bars.length() {
            if i_1 > 0 {
                fmt::fprintf(&buf, "|")
            }
            let mutable sub: [pdf::Text] = nil
            let (mutable x1_1, mutable x2_1) = (bars[i_1].min.x, bars[i_1].max.x)
            for t in content.text {
                let tx = t.x + (t.w / 2)
                let ty = t.y
                if (x1_1 < tx) and (tx < x2_1) and ((y2 - dy1) < ty) and (ty < (y2 + dy1)) {
                    sub = sub.appending(t)
                }
            }
            let mutable str: [string] = nil
            for t_1 in find_words(sub) {
                str = str.appending(t_1.s)
            }
            let mutable s = strings::join(str, " ")
            s = strings::replace(s, ")(", ") (", -1)
            if strings::contains(s, "!") or strings::contains(s, "x") {
                let mutable sub1: [pdf::Text] = nil
                for t_2 in content.text {
                    let tx_1 = t_2.x + (t_2.w / 2)
                    let ty_1 = t_2.y
                    if (x1_1 < tx_1) and (tx_1 < x2_1) and ((y1 - dy1) < ty_1) and (ty_1 < (y1 + dy1)) {
                        sub1 = sub1.appending(t_2)
                    }
                }
                let mutable str1: [string] = nil
                for t_3 in find_words(sub1) {
                    str1 = str1.appending(t_3.s)
                }
                s = strings::join(str1, " ")
                s = strings::replace(s, ")(", ") (", -1)
            }
            let n = strings::fields(s).length()
            let mutable b: integer = 0
            if immre.match_string(s) {
                let bit_num = strings::trim_prefix(s, "imm")
                (b, _) = strconv::atoi(bit_num)
            } else if s == "immhi" {
                b = 19
            } else {
                b = (((((nbit as float) * (x2_1 - x1_1)) / dx) + 0.5) as integer)
            }
            if n == b {
                for (k, f) in strings::fields(s) {
                    if k > 0 {
                        fmt::fprintf(&buf, "|")
                    }
                    fmt::fprintf(&buf, "%s", f)
                }
            } else {
                if n != 1 {
                    fmt::fprintf(os::stderr, "%s - multi-field %d-bit encoding: %s\n", name, n, s)
                }
                fmt::fprintf(&buf, "%s:%d", s, b)
            }
            total += b
            i_1 += 1
        }
    }
    if (total != nbit) or (total == 0) {
        fmt::fprintf(os::stderr, "%s - %d-bit encoding\n", name, total)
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

let js_fix = strings::new_replacer("\\u003c", "<", "\\u003e", ">", "\\u0026", "&", "\\u0009", "\\t")

function print_table(name: string, table: [Inst]) {
    _ = strconv::atoi
}
