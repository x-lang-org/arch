// Copyright 2016 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import bytes
import errors
import fmt
import io
import log
import math
import os
import reflect
import regexp
import sort
import strconv
import strings
import time
import "rsc.io/pdf"

// listing holds information about one or more parsed manual pages
// concerning a single instruction listing.
struct Listing {
    page_num: integer,
    name: string,
    mtables: [[[string]]],
    enctables: [[[string]]],
    compat: string,
}

struct LogReaderAt {
    f: io::ReaderAt,
}

export function (l: &LogReaderAt).read_at(x: [byte], off: int64) -> (integer, Error) {
    log::printf("read %d @ %d", x.length(), off)
    return l.f.read_at(x, off)
}

const CACHE_BLOCK_SIZE = 64 * 1024
const NUM_CACHE_BLOCK = 16

struct CachedReaderAt {
    r: io::ReaderAt,
    cache: &CacheBlock,
}

struct CacheBlock {
    next: &CacheBlock,
    buf: [byte],
    offset: int64,
    err: Error,
}

function new_cached_reader_at(r: io::ReaderAt) -> &CachedReaderAt {
    let mutable c = &CachedReaderAt { r: r }
    {
        let mutable i = 0
        while i < NUM_CACHE_BLOCK {
            c.cache = &CacheBlock { next: c.cache }
            i += 1
        }
    }
    return c
}

export function (c: &CachedReaderAt).read_at(p: [byte], offset: int64) -> (integer, Error) {
    let mutable n: integer = 0
    _ = n
    if p.length() >= CACHE_BLOCK_SIZE {
        return c.r.read_at(p, offset)
    }
    while n < p.length() {
        let o = offset + (n as int64)
        let f = o & (CACHE_BLOCK_SIZE - 1)
        let b = c.read_block(o - f)
        n += p[n..].copy_from(b.buf[f..])
        if (n < p.length()) and (b.err != nil) {
            return (n, b.err)
        }
    }
    return (n, nil)
}

let err_short_read = errors::new("short read")

function (mutable c: &CachedReaderAt).read_block(offset: int64) -> &CacheBlock {
    if (offset & (CACHE_BLOCK_SIZE - 1)) != 0 {
        panic("misuse of cachedReaderAt.readBlock")
    }
    let mutable b: &CacheBlock = nil
    let mutable prev: &CacheBlock = nil
    {
        b = c.cache
        loop {
            if (b.buf != nil) and (b.offset == offset) {
                if prev != nil {
                    prev.next = b.next
                    b.next = c.cache
                    c.cache = b
                }
                return b
            }
            if b.next == nil {
                break
            }
            (prev, b) = (b, b.next)
        }
    }
    if b.buf == nil {
        b.buf = ([byte])::with_length(CACHE_BLOCK_SIZE)
    }
    b.offset = offset
    let (n, err) = c.r.read_at(b.buf[..<CACHE_BLOCK_SIZE], offset)
    b.buf = b.buf[..<n]
    b.err = err
    if n > 0 {
        prev.next = nil
        b.next = c.cache
        c.cache = b
    }
    return b
}

function pdf_open(name: string) -> (&pdf::Reader, Error) {
    let (f, mutable err) = os::open(name)
    if err != nil {
        return (nil, err)
    }
    let (fi, _tmp) = f.stat()
    err = _tmp
    if err != nil {
        f.close()
        return (nil, err)
    }
    return pdf::new_reader(new_cached_reader_at(f), fi.size())
}

function parse() -> [&Instruction] {
    let insts: [&Instruction] = nil
    let (f, err) = pdf_open(*flag_file)
    if err != nil {
        log::fatal(err)
    }
    let mutable inst_list = inst_headings(f.outline())
    if inst_list.length() < 200 {
        log::fatalf("only found %d instructions in table of contents", inst_list.length())
    }
    let n = f.num_page()
    let mutable current: &Listing = nil
    let finish_instruction = function() {
        if current == nil {
            return
        }
        if (current.mtables.length() == 0) or (current.mtables[0].length() <= 1) {
            fmt::fprintf(os::stderr, "p.%d: no mnemonics for instruction %q\n", current.page_num, current.name)
        }
        process_listing(current, &insts)
        current = nil
    }
    {
        let mutable page_num = 1
        while page_num <= n {
            if only_some_pages and not is_debug_page(page_num) {
                page_num += 1
                continue
            }
            let p = f.page(page_num)
            let parsed = parse_page(p, page_num)
            if parsed.name != "" {
                finish_instruction()
                for (j, headline) in inst_list {
                    if parsed.name == headline {
                        inst_list[j] = ""
                        current = parsed
                        break
                    }
                }
                if current == nil {
                    fmt::fprintf(os::stderr, "p.%d: unexpected instruction %q\n", page_num, parsed.name)
                }
                page_num += 1
                continue
            }
            if current != nil {
                merge(current, parsed)
                page_num += 1
                continue
            }
            if parsed.mtables != nil {
                fmt::fprintf(os::stderr, "p.%d: unexpected mnemonic table\n", page_num)
            }
            if parsed.enctables != nil {
                fmt::fprintf(os::stderr, "p.%d: unexpected encoding table\n", page_num)
            }
            if parsed.compat != "" {
                fmt::fprintf(os::stderr, "p.%d: unexpected compatibility statement\n", page_num)
            }
            page_num += 1
        }
    }
    finish_instruction()
    if not only_some_pages {
        for headline_1 in inst_list {
            if headline_1 != "" {
                fmt::fprintf(os::stderr, "missing instruction %q\n", headline_1)
            }
        }
    }
    return insts
}

// isDebugPage reports whether the -debugpage flag mentions page n.
// The argument is a comma-separated list of pages.
// Maybe some day it will support ranges.
function is_debug_page(n: integer) -> boolean {
    let s = *flag_debug_page
    let mutable k: integer = 0
    {
        let mutable i = 0
        loop {
            if (i == s.length()) or (s[i] == ',') {
                if n == k {
                    return true
                }
                k = 0
            }
            if i == s.length() {
                break
            }
            if ('0' <= s[i]) and (s[i] <= '9') {
                k = ((k * 10) + (s[i] as integer)) - '0'
            }
            i += 1
        }
    }
    return false
}

// merge merges the content of y into the running collection in x.
function merge(mutable x: &Listing, y: &Listing) {
    if y.name != "" {
        fmt::fprintf(os::stderr, "p.%d: merging page incorrectly\n", y.page_num)
        return
    }
    x.mtables = x.mtables.extend(y.mtables)
    x.enctables = x.enctables.extend(y.enctables)
    x.compat += y.compat
}

// instHeadings returns the list of instruction headings from the table of contents.
// When we parse the pages we expect to find every one of these.
function inst_headings(outline: pdf::Outline) -> [string] {
    return append_inst_headings(outline, nil)
}

let inst_re = regexp::must_compile("\\d Instructions \\([A-Z]-[A-Z]\\)|VMX Instructions|Instruction SET Reference|SHA Extensions Reference")

// The headings are inconsistent about dash and superscript usage. Normalize.
let fix_dash = strings::new_replacer("Compute 2 –1", "Compute 2^x-1", "Compute 2x-1", "Compute 2^x-1", "Compute 2x–1", "Compute 2^x-1", "/ FUCOMI", "/FUCOMI", "Compute y ∗ log x", "Compute y * log₂x", "Compute y * log2x", "Compute y * log₂x", "Compute y * log2(x +1)", "Compute y * log₂(x+1)", "Compute y ∗ log (x +1)", "Compute y * log₂(x+1)", " — ", "-", "— ", "-", " —", "-", "—", "-", " – ", "-", " –", "-", "– ", "-", "–", "-", " - ", "-", "- ", "-", " -", "-")

function append_inst_headings(outline: pdf::Outline, mutable list: [string]) -> [string] {
    if inst_re.match_string(outline.title) {
        for child in outline.child {
            list = list.appending(fix_dash.replace(child.title))
        }
    }
    for child_1 in outline.child {
        list = append_inst_headings(child_1, list)
    }
    return list
}

let date_re = regexp::must_compile("\\b(January|February|March|April|May|June|July|August|September|October|November|December) ((19|20)[0-9][0-9])\\b")

// parsePage parses a single PDF page and returns the content it found.
function parse_page(p: pdf::Page, page_num: integer) -> &Listing {
    if debugging {
        fmt::fprintf(os::stderr, "DEBUG: parsing page %d\n", page_num)
    }
    let mutable parsed = &Listing {}
    parsed.page_num = page_num
    let mutable content = p.content()
    for (i, t) in content.text {
        if match(t, "Symbol", 11, "≠") {
            t.font = "NeoSansIntel"
            t.font_size = 9
            content.text[i] = t
        }
        if (t.s == "*") or (t.s == "**") or (t.s == "***") or ((t.s == ",") and (t.font == "Arial") and (t.font_size < 9)) or ((t.s == "1") and (t.font == "Arial")) {
            t.font = "NeoSansIntel"
            t.font_size = 9
            if (i + 1) < content.text.length() {
                t.y = content.text[i + 1].y
            }
            content.text[i] = t
        }
    }
    let mutable text = find_words(content.text)
    for (i_1, t_1) in text {
        if match(t_1, "NeoSansIntel", 8, ".WIG") or match(t_1, "NeoSansIntel", 8, "AVX2") {
            t_1.font_size = 9
            text[i_1] = t_1
        }
        if t_1.font == "NeoSansIntel-Medium" {
            t_1.font = "NeoSansIntelMedium"
            text[i_1] = t_1
        }
        if t_1.font == "NeoSansIntel-Italic" {
            t_1.font = "NeoSansIntel,Italic"
            text[i_1] = t_1
        }
    }
    if debugging {
        for t_2 in text {
            fmt::println(t_2)
        }
    }
    if page_num == 1 {
        let buf: bytes::Buffer = bytes::Buffer {}
        for t_3 in text {
            buf.write_string(t_3.s + "\n")
        }
        let all = buf.string()
        let m = regexp::must_compile("Order Number: ([\\w-\\-]+)").find_string_submatch(all)
        let mutable num = "???"
        if m != nil {
            num = m[1]
        }
        let mutable date = date_re.find_string(all)
        if date == "" {
            date = "???"
        }
        fmt::printf("# x86 instruction set description version %s, %s\n", SPEC_FORMAT_VERSION, time::now().format("2006-01-02"))
        fmt::printf("# Based on Intel Instruction Set Reference #%s, %s.\n", num, date)
        fmt::printf("# https://golang.org/x/arch/x86/x86spec\n")
    }
    let mutable out = text[..<0]
    for t_4 in text {
        if should_ignore(t_4) {
            continue
        }
        out = out.appending(t_4)
    }
    text = out
    if text.length() == 0 {
        return parsed
    }
    if (not match(text[0], "NeoSansIntel", 9, "INSTRUCTION") or not match(text[0], "NeoSansIntel", 9, "REFERENCE")) and not match(text[0], "NeoSansIntel", 9, "EXTENSIONS") {
        return parsed
    }
    text = text[1..]
    let enctable = find_encoding_table(text)
    if enctable != nil {
        parsed.enctables = parsed.enctables.appending(enctable)
    }
    parsed.compat = find_compat(text)
    if (text.length() == 0) or not match(text[0], "NeoSansIntelMedium", 12, "") or not is_inst_headline(text[0].s) {
        if debugging {
            fmt::fprintf(os::stderr, "non-inst-headline: %v\n", text[0])
        }
    } else {
        parsed.name = text[0].s
        text = text[1..]
        while (text.length() > 0) and match(text[0], "NeoSansIntelMedium", 12, "") {
            parsed.name += " " + text[0].s
            text = text[1..]
        }
        parsed.name = fix_dash.replace(parsed.name)
    }
    let mutable i_2 = 0
    while (i_2 < text.length()) and match(text[i_2], "NeoSansIntelMedium", 9, "") {
        i_2 += 1
    }
    while (i_2 < text.length()) and match(text[i_2], "NeoSansIntel", 9, "") and (text[i_2].s != "NOTES:") {
        i_2 += 1
    }
    let mtable = find_mnemonic_table(text[..<i_2])
    if mtable != nil {
        parsed.mtables = parsed.mtables.appending(mtable)
    }
    return parsed
}

function match(t: pdf::Text, font: string, size: float, substr: string) -> boolean {
    return (t.font == font) and (math::abs(t.font_size - size) < 0.1) and strings::contains(t.s, substr)
}

function should_ignore(t: pdf::Text) -> boolean {
    if ((t.s == "*") or (t.s == "\\")) and strings::has_prefix(t.font, "Arial") {
        return true
    }
    if ((t.s.length() == 1) and ('1' <= t.s[0]) and (t.s[0] <= '9')) or (t.s == "ST(0)") or (t.s == "x") {
        if match(t, "NeoSansIntel", 7.2, "") or match(t, "NeoSansIntel", 5.6, "") or match(t, "NeoSansIntelMedium", 8, "") or match(t, "NeoSansIntelMedium", 9.6, "") {
            return true
        }
    }
    return false
}

function is_inst_headline(s: string) -> boolean {
    return strings::contains(s, "—") or strings::contains(s, " - ") or strings::contains(s, "PTEST- Logical Compare")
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
                        if same_font(cl.font, ck.font) and (cl.font_size == ck.font_size) and (cl.x <= (end + char_space)) {
                            s += cl.s
                            end = cl.x + cl.w
                            l += 1
                            continue
                        }
                        if same_font(cl.font, ck.font) and (cl.font_size == ck.font_size) and (cl.x <= (end + word_space)) {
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
                    words = words.appending(pdf::Text { font: f, font_size: ck.font_size, x: ck.x, y: ck.y, w: end, s: s })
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

function find_mnemonic_table(mutable text: [pdf::Text]) -> [[string]] {
    sort::sort((text as pdf::TextHorizontal))
    const NUDGE = 1
    let mutable old = -100000.0
    let mutable col: [float] = nil
    for (i, t) in text {
        if t.font != "NeoSansIntelMedium" {
            continue
        }
        if (t.x != old) and (math::abs(old - t.x) < NUDGE) {
            text[i].x = old
        } else if t.x != old {
            old = t.x
            col = col.appending(old)
        }
    }
    sort::sort((text as pdf::TextVertical))
    if col.length() == 0 {
        return nil
    }
    let mutable y = -100000.0
    let mutable table: [[string]] = nil
    let mutable line: [string] = nil
    let mutable bold = -1
    for t_1 in text {
        if t_1.y != y {
            table = table.appending(([string])::with_length(col.length()))
            line = table[table.length() - 1]
            y = t_1.y
            if t_1.font == "NeoSansIntelMedium" {
                bold = table.length() - 1
            }
        }
        let mutable i_1 = 0
        while ((i_1 + 1) < col.length()) and (col[i_1 + 1] <= (t_1.x + NUDGE)) {
            i_1 += 1
        }
        if line[i_1] != "" {
            line[i_1] += " "
        }
        line[i_1] += t_1.s
    }
    let mutable mtable: [[string]] = nil
    for (i_2, t_2) in table {
        if ((0 < i_2) and (i_2 <= bold)) or ((bold < i_2) and half_missing(t_2)) {
            let mutable last = mtable[mtable.length() - 1]
            for (j, s) in t_2 {
                if s != "" {
                    last[j] += "\n" + s
                }
            }
        } else {
            mtable = mtable.appending(t_2)
        }
    }
    if bold >= 0 {
        let mutable heading = mtable[0]
        for (i_3, x) in heading {
            heading[i_3] = fix_heading.replace(x)
        }
    }
    return mtable
}

let fix_heading = strings::new_replacer("64/32-\nbit\nMode", "64/32-Bit Mode", "64/32-\nbit Mode", "64/32-Bit Mode", "64/32-bit\nMode", "64/32-Bit Mode", "64/3\n2-bit\nMode", "64/32-Bit Mode", "64/32 bit\nMode\nSupport", "64/32-Bit Mode", "64/32bit\nMode\nSupport", "64/32-Bit Mode", "64/32\n-bit\nMode", "64/32-Bit Mode", "64/32\nbit Mode\nSupport", "64/32-Bit Mode", "64-Bit\nMode", "64-Bit Mode", "64-bit\nMode", "64-Bit Mode", "Op/ En", "Op/En", "Op/\nEn", "Op/En", "Op/\nEN", "Op/En", "Op /\nEn", "Op/En", "Opcode***", "Opcode", "Opcode**", "Opcode", "Opcode*", "Opcode", "/\nInstruction", "/Instruction", "CPUID Fea-\nture Flag", "CPUID Feature Flag", "CPUID\nFeature\nFlag", "CPUID Feature Flag", "CPUID\nFeature Flag", "CPUID Feature Flag", "CPUIDFeature\nFlag", "CPUID Feature Flag", "Compat/\nLeg Mode*", "Compat/Leg Mode", "Compat/\nLeg Mode", "Compat/Leg Mode", "Compat/ *\nLeg Mode", "Compat/Leg Mode")

function half_missing(x: [string]) -> boolean {
    let mutable n = 0
    for s in x {
        if s == "" {
            n += 1
        }
    }
    return n >= (x.length() / 2)
}

function find_encoding_table(mutable text: [pdf::Text]) -> [[string]] {
    sort::sort((text as pdf::TextVertical))
    let mutable col: [float] = nil
    let mutable saw_title = false
    let center = function(t: pdf::Text) -> float {
        return t.x + (t.w / 2)
    }
    let mutable start = 0
    let mutable end = text.length()
    for (i, t_1) in text {
        if match(t_1, "NeoSansIntelMedium", 10, "Instruction Operand Encoding") {
            saw_title = true
            start = i + 1
            continue
        }
        if not saw_title {
            continue
        }
        if match(t_1, "NeoSansIntel", 9, "Op/En") or match(t_1, "NeoSansIntel", 9, "Operand") {
            if debugging {
                fmt::printf("column %d at %.2f: %v\n", col.length(), center(t_1), t_1)
            }
            col = col.appending(center(t_1))
        }
        if match(t_1, "NeoSansIntelMedium", 10, "Description") {
            end = i
            break
        }
    }
    text = text[start..<end]
    if col.length() == 0 {
        return nil
    }
    const NUDGE = 20
    let mutable y = -100000.0
    let mutable table: [[string]] = nil
    let mutable line: [string] = nil
    for t_2 in text {
        if t_2.y != y {
            table = table.appending(([string])::with_length(col.length()))
            line = table[table.length() - 1]
            y = t_2.y
        }
        let mutable i_1 = 0
        let x = center(t_2)
        while ((i_1 + 1) < col.length()) and (col[i_1 + 1] <= (x + NUDGE)) {
            i_1 += 1
        }
        if debugging {
            fmt::printf("text at %.2f: %v => %d\n", x, t_2, i_1)
        }
        if line[i_1] != "" {
            line[i_1] += " "
        }
        line[i_1] += t_2.s
    }
    let mutable out = table[..<0]
    for line_1 in table {
        if strings::has_prefix(line_1[line_1.length() - 1], "Vol. 2") {
            continue
        }
        if (line_1[0] == "") and (out.length() > 0) {
            let mutable last = out[out.length() - 1]
            for (i_2, col_1) in line_1 {
                if col_1 != "" {
                    last[i_2] += " " + col_1
                }
            }
            continue
        }
        out = out.appending(line_1)
    }
    table = out
    return table
}

function find_compat(text: [pdf::Text]) -> string {
    sort::sort((text as pdf::TextVertical))
    let mutable in_compat = false
    let mutable out = ""
    for t in text {
        if match(t, "NeoSansIntelMedium", 10, "") {
            in_compat = strings::contains(t.s, "Architecture Compatibility")
            if in_compat {
                out += t.s + "\n"
            }
        }
        if (in_compat and match(t, "Verdana", 9, "")) or strings::contains(t.s, "were introduced") {
            out += t.s + "\n"
        }
    }
    return out
}

function process_listing(p: &Listing, insts: &[&Instruction]) {
    if debugging {
        for table in p.mtables {
            fmt::printf("table:\n")
            for row in table {
                fmt::printf("%q\n", row)
            }
        }
        fmt::printf("enctable:\n")
        for table_1 in p.enctables {
            for row_1 in table_1 {
                fmt::printf("%q\n", row_1)
            }
        }
        fmt::printf("compat:\n%s", p.compat)
    }
    if *flag_compat and (p.compat != "") {
        fmt::printf("# p.%d: %s\n#\t%s\n", p.page_num, p.name, strings::replace(p.compat, "\n", "\n#\t", -1))
    }
    let mutable encs = ({string: [string]})::new()
    for table_2 in p.enctables {
        for row_2 in table_2[1..] {
            while (row_2.length() > 1) and ((row_2[row_2.length() - 1] == "NA") or (row_2[row_2.length() - 1] == "") or (row_2[row_2.length() - 1] == " source")) {
                row_2 = row_2[..<row_2.length() - 1]
            }
            encs[row_2[0]] = row_2[1..]
        }
    }
    let mutable wrong: string = ""
    for table_3 in p.mtables {
        let heading = table_3[0]
        for row_3 in table_3[1..] {
            if (row_3[0] == heading[0]) and reflect::deep_equal(row_3, heading) {
                continue
            }
            if (row_3.length() >= 5) and (row_3[1] == "CMOVG r64, r/m64") and (row_3[3] == "V/N.E.") and (row_3[4] == "NA") {
                row_3[3] = "V"
                row_3[4] = "N.E."
            }
            let mutable inst = &Instruction {}
            inst.page = p.page_num
            inst.compat = strings::join(strings::fields(p.compat), " ")
            for (i, hdr) in heading {
                let mutable x = row_3[i]
                x = strings::replace(x, "\n", " ", -1)
                when strings::trim_space(hdr) is {
                    _ => {
                        wrong = "unexpected header: " + strconv::quote(hdr)
                        jump 'bad_table
                    }
                    "Opcode/Instruction" => {
                        x = row_3[i]
                        if strings::has_prefix(x, "\nVEX") {
                            x = x[1..]
                            row_3[i] = x
                        }
                        if strings::contains(x, "\n/r ") {
                            x = strings::replace(x, "\n/r ", " /r ", -1)
                            row_3[i] = x
                        }
                        if strings::contains(x, ",\nimm") {
                            x = strings::replace(x, ",\nimm", ", imm", -1)
                            row_3[i] = x
                        }
                        if strings::count(x, "\n") < 1 {
                            wrong = "bad Opcode/Instruction pairing: " + strconv::quote(x)
                            jump 'bad_table
                        }
                        let i_1 = strings::index(x, "\n")
                        inst.opcode = x[..<i_1]
                        inst.syntax = strings::replace(x[i_1 + 1..], "\n", " ", -1)
                    }
                    "Opcode" => {
                        inst.opcode = x
                    }
                    "Instruction" => {
                        inst.syntax = x
                    }
                    "Op/En" => {
                        inst.args = encs[x]
                        if (inst.args == nil) and (encs.length() == 1) and (encs["A"] != nil) {
                            inst.args = encs["A"]
                        }
                        if (inst.args == nil) and (inst.syntax == "PREFETCHW m8") and (x == "A") and (encs.length() == 1) and (encs["M"] != nil) {
                            inst.args = encs["M"]
                        }
                    }
                    "64-Bit Mode" => {
                        let (mutable x_1, ok) = parse_mode(x)
                        if not ok {
                            wrong = "unexpected value for 64-Bit Mode column: " + x_1
                            jump 'bad_table
                        }
                        inst.valid64 = x_1
                    }
                    "Compat/Leg Mode" => {
                        let (mutable x_2, ok_1) = parse_mode(x)
                        if not ok_1 {
                            wrong = "unexpected value for Compat/Leg Mode column: " + x_2
                            jump 'bad_table
                        }
                        inst.valid32 = x_2
                    }
                    "64/32-Bit Mode" => {
                        let i_2 = strings::index(x, "/")
                        if i_2 < 0 {
                            wrong = "unexpected value for 64/32-Bit Mode column: " + x
                            jump 'bad_table
                        }
                        let (x1, ok1) = parse_mode(x[..<i_2])
                        let (x2, ok2) = parse_mode(x[i_2 + 1..])
                        if not ok1 or not ok2 {
                            wrong = "unexpected value for 64/32-Bit Mode column: " + x
                            jump 'bad_table
                        }
                        inst.valid64 = x1
                        inst.valid32 = x2
                    }
                    "CPUID Feature Flag" => {
                        inst.cpuid = x
                    }
                    "Description" => {
                        if inst.desc != "" {
                            inst.desc += " "
                        }
                        inst.desc += x
                    }
                }
            }
            if inst.opcode == "VEX.128.66.0F.W0 6E /" {
                inst.opcode += "r"
            }
            let mutable fix = function(old: string, new_1: string) {
                inst.opcode = strings::replace(inst.opcode, old, new_1, -1)
            }
            fix(" imm8", " ib")
            fix("REX.w", "REX.W")
            fix("REX.W+", "REX.W +")
            fix(" 0f ", " 0F ")
            fix(". 0F38", ".0F38")
            fix("0F .WIG", "0F.WIG")
            fix("0F38 .WIG", "0F38.WIG")
            fix("NDS .LZ", "NDS.LZ")
            fix("58+ r", "58+r")
            fix("B0+ ", "B0+")
            fix("B8+ ", "B8+")
            fix("40+ ", "40+")
            fix("*", "")
            fix(",", " ")
            fix("/", " /")
            fix("REX.W +", "REX.W")
            fix("REX +", "REX")
            fix("REX 0F BE", "REX.W 0F BE")
            fix("REX 0F B2", "REX.W 0F B2")
            fix("REX 0F B4", "REX.W 0F B4")
            fix("REX 0F B5", "REX.W 0F B5")
            fix("0F38.0", "0F38.W0")
            fix(".660F.", ".66.0F.")
            fix("VEX128", "VEX.128")
            fix("0F3A.W0.1D", "0F3A.W0 1D")
            inst.opcode = strings::join(strings::fields(inst.opcode), " ")
            fix = function(old_1: string, new_2: string) {
                inst.syntax = strings::replace(inst.syntax, old_1, new_2, -1)
            }
            fix("xmm1 xmm2", "xmm1, xmm2")
            fix("r16/m16", "r/m16")
            fix("r32/m161", "r32/m16")
            fix("r32/m32", "r/m32")
            fix("r64/m64", "r/m64")
            fix("\u2013", "-")
            fix("mm3 /m", "mm3/m")
            fix("mm3/.m", "mm3/m")
            inst.syntax = join_syntax(split_syntax(inst.syntax))
            fix = function(old_2: string, new_3: string) {
                inst.cpuid = strings::replace(inst.cpuid, old_2, new_3, -1)
            }
            fix("PCLMUL- QDQ", "PCLMULQDQ")
            fix("PCL- MULQDQ", "PCLMULQDQ")
            fix("Both PCLMULQDQ and AVX flags", "PCLMULQDQ+AVX")
            if not inst_blacklist[inst.syntax] {
                *insts = (*insts).appending(inst)
            }
        }
    }
    return
    label 'bad_table:
    fmt::fprintf(os::stderr, "p.%d: reading %v: %v\n", p.page_num, p.name, wrong)
    for table_4 in p.mtables {
        for t in table_4 {
            fmt::fprintf(os::stderr, "\t%q\n", t)
        }
    }
    fmt::fprintf(os::stderr, "\n")
}

function parse_mode(s: string) -> (string, boolean) {
    when strings::trim_space(s) is {
        "Invalid" | "Invalid*" | "Inv." | "I" | "i" => {
            return ("I", true)
        }
        "Valid" | "Valid*" | "V" => {
            return ("V", true)
        }
        "N.E." | "NE" | "N. E." => {
            return ("N.E.", true)
        }
        "N.P." | "N. P." => {
            return ("N.P.", true)
        }
        "N.S." | "N. S." => {
            return ("N.S.", true)
        }
        "N.I." | "N. I." => {
            return ("N.I.", true)
        }
    }
    return (s, false)
}

function split_syntax(mutable syntax: string) -> (string, [string]) {
    let mutable op: string = ""
    _ = op
    let mutable args: [string] = nil
    _ = args
    let i = strings::index(syntax, " ")
    if i < 0 {
        return (syntax, nil)
    }
    (op, syntax) = (syntax[..<i], syntax[i + 1..])
    args = strings::split(syntax, ",")
    for (i_1, arg) in args {
        arg = strings::trim_space(arg)
        arg = strings::trim_right(arg, "*")
        args[i_1] = arg
    }
    return (op, args)
}

function join_syntax(op: string, args: [string]) -> string {
    if args.length() == 0 {
        return op
    }
    return op + " " + strings::join(args, ", ")
}
