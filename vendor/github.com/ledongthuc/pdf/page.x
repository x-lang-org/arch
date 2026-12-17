// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module pdf

import bytes
import errors
import fmt
import io
import sort
import strings

// A Page represent a single page in a PDF file.
// The methods interpret a Page dictionary stored in V.
export struct Page {
    export v: Value `json:"V"`,
}

// Page returns the page for the given page number.
// Page numbers are indexed starting at 1, not 0.
// If the page is not found, Page returns a Page with p.V.IsNull().
export function (r: &Reader).page(mutable num: integer) -> Page {
    num -= 1
    let mutable page = r.trailer().key("Root").key("Pages")
    label 'search:
    while page.key("Type").name() == "Pages" {
        let count = (page.key("Count").int64() as integer)
        if count < num {
            return Page {}
        }
        let kids = page.key("Kids")
        {
            let mutable i = 0
            while i < kids.len() {
                let kid = kids.index(i)
                if kid.key("Type").name() == "Pages" {
                    let c = (kid.key("Count").int64() as integer)
                    if num < c {
                        page = kid
                        continue 'search
                    }
                    num -= c
                    i += 1
                    continue
                }
                if kid.key("Type").name() == "Page" {
                    if num == 0 {
                        return Page { v: kid }
                    }
                    num -= 1
                }
                i += 1
            }
        }
        break
    }
    return Page {}
}

// NumPage returns the number of pages in the PDF file.
export function (r: &Reader).num_page() -> integer {
    return (r.trailer().key("Root").key("Pages").key("Count").int64() as integer)
}

// GetPlainText returns all the text in the PDF file
export function (r: &Reader).get_plain_text() -> (io::Reader, Error) {
    let pages = r.num_page()
    let buf: bytes::Buffer = bytes::Buffer {}
    let mutable fonts = ({string: &Font})::new()
    {
        let mutable i = 1
        while i <= pages {
            let p = r.page(i)
            for name in p.fonts() {
                {
                    let (_, ok) = fonts[name]
                    if not ok {
                        let f = p.font(name)
                        fonts[name] = &f
                    }
                }
            }
            let (text, err_1) = p.get_plain_text(fonts)
            if err_1 != nil {
                return ((function() -> &bytes::Buffer { let mutable v = bytes::Buffer {}; return &v })(), err_1)
            }
            buf.write_string(text)
            i += 1
        }
    }
    return (&buf, nil)
}

// GetStyledTexts returns list all sentences in an array, that are included styles
export function (r: &Reader).get_styled_texts() -> ([Text], Error) {
    let mutable sentences: [Text] = nil
    _ = sentences
    let mutable err: Error = nil
    _ = err
    let total_page = r.num_page()
    {
        let mutable page_index = 1
        while page_index <= total_page {
            let p = r.page(page_index)
            if p.v.is_null() or (p.v.key("Contents").kind() == NULL) {
                page_index += 1
                continue
            }
            let mutable last_text_style: Text = Text {}
            let texts = p.content().text
            for text in texts {
                if last_text_style == (Text {}) {
                    last_text_style = text
                    continue
                }
                if is_same_sentence(last_text_style, text) {
                    last_text_style.s = last_text_style.s + text.s
                } else {
                    sentences = sentences.appending(last_text_style)
                    last_text_style = text
                }
            }
            if last_text_style.s.length() > 0 {
                sentences = sentences.appending(last_text_style)
            }
            page_index += 1
        }
    }
    return (sentences, err)
}

function (p: Page).find_inherited(key: string) -> Value {
    {
        let mutable v = p.v
        while not v.is_null() {
            {
                let r = v.key(key)
                if not r.is_null() {
                    return r
                }
            }
            v = v.key("Parent")
        }
    }
    return Value {}
}

// Resources returns the resources dictionary associated with the page.
export function (p: Page).resources() -> Value {
    return p.find_inherited("Resources")
}

// Fonts returns a list of the fonts associated with the page.
export function (p: Page).fonts() -> [string] {
    return p.resources().key("Font").keys()
}

// Font returns the font with the given name associated with the page.
export function (p: Page).font(name: string) -> Font {
    return Font { v: p.resources().key("Font").key(name), enc: nil }
}

// A Font represent a font in a PDF file.
// The methods interpret a Font dictionary stored in V.
export struct Font {
    export v: Value `json:"V"`,
    enc: TextEncoding,
}

// BaseFont returns the font's name (BaseFont property).
export function (f: Font).base_font() -> string {
    return f.v.key("BaseFont").name()
}

// FirstChar returns the code point of the first character in the font.
export function (f: Font).first_char() -> integer {
    return (f.v.key("FirstChar").int64() as integer)
}

// LastChar returns the code point of the last character in the font.
export function (f: Font).last_char() -> integer {
    return (f.v.key("LastChar").int64() as integer)
}

// Widths returns the widths of the glyphs in the font.
// In a well-formed PDF, len(f.Widths()) == f.LastChar()+1 - f.FirstChar().
export function (f: Font).widths() -> [float] {
    let x = f.v.key("Widths")
    let mutable out: [float] = nil
    {
        let mutable i = 0
        while i < x.len() {
            out = out.appending(x.index(i).float64())
            i += 1
        }
    }
    return out
}

// Width returns the width of the given code point.
export function (f: Font).width(code: integer) -> float {
    let first = f.first_char()
    let last = f.last_char()
    if (code < first) or (last < code) {
        return 0
    }
    return f.v.key("Widths").index(code - first).float64()
}

// Encoder returns the encoding between font code point sequences and UTF-8.
export function (mutable f: Font).encoder() -> TextEncoding {
    if f.enc == nil {
        f.enc = f.get_encoder()
    }
    return f.enc
}

function (f: Font).get_encoder() -> TextEncoding {
    let enc = f.v.key("Encoding")
    when enc.kind() is {
        NAME => {
            when enc.name() is {
                "WinAnsiEncoding" => {
                    return &ByteEncoder { table: &win_ansi_encoding }
                }
                "MacRomanEncoding" => {
                    return &ByteEncoder { table: &mac_roman_encoding }
                }
                "Identity-H" => {
                    return f.charmap_encoding()
                }
                _ => {
                    if debug_on {
                        println("unknown encoding", enc.name())
                    }
                    return &NopEncoder {}
                }
            }
        }
        DICT => {
            return &DictEncoder { v: enc.key("Differences") }
        }
        NULL => {
            return f.charmap_encoding()
        }
        _ => {
            if debug_on {
                println("unexpected encoding", enc.string())
            }
            return &NopEncoder {}
        }
    }
}

function (f: &Font).charmap_encoding() -> TextEncoding {
    let to_unicode = f.v.key("ToUnicode")
    if to_unicode.kind() == STREAM {
        let m = read_cmap(to_unicode)
        if m == nil {
            return &NopEncoder {}
        }
        return m
    }
    return &ByteEncoder { table: &pdf_doc_encoding }
}

struct DictEncoder {
    v: Value,
}

export function (e: &DictEncoder).decode(raw: string) -> string {
    let mutable r = ([character])::with_capacity(raw.length())
    {
        let mutable i = 0
        while i < raw.length() {
            let mutable ch = (raw[i] as character)
            let mutable n = -1
            {
                let mutable j = 0
                while j < e.v.len() {
                    let x = e.v.index(j)
                    if x.kind() == INTEGER {
                        n = (x.int64() as integer)
                        j += 1
                        continue
                    }
                    if x.kind() == NAME {
                        if (raw[i] as integer) == n {
                            let mutable r_1 = name_to_rune[x.name()]
                            if r_1 != 0 {
                                ch = r_1
                                break
                            }
                        }
                        n += 1
                    }
                    j += 1
                }
            }
            r = r.appending(ch)
            i += 1
        }
    }
    return (r as string)
}

// A TextEncoding represents a mapping between
// font code points and UTF-8 text.
export interface TextEncoding {
    function decode(raw: string) -> string
}

struct NopEncoder {
}

export function (e: &NopEncoder).decode(raw: string) -> string {
    return raw
}

struct ByteEncoder {
    table: &[character; 256],
}

export function (e: &ByteEncoder).decode(raw: string) -> string {
    let mutable r = ([character])::with_capacity(raw.length())
    {
        let mutable i = 0
        while i < raw.length() {
            r = r.appending(e.table[raw[i]])
            i += 1
        }
    }
    return (r as string)
}

struct ByteRange {
    low: string,
    high: string,
}

struct Bfchar {
    orig: string,
    repl: string,
}

struct Bfrange {
    lo: string,
    hi: string,
    dst: Value,
}

struct Cmap {
    space: [[ByteRange]; 4],
    bfrange: [Bfrange],
    bfchar: [Bfchar],
}

export function (m: &Cmap).decode(mutable raw: string) -> string {
    let mutable r: [character] = nil
    label 'parse:
    while raw.length() > 0 {
        {
            let mutable n = 1
            while (n <= 4) and (n <= raw.length()) {
                for space in m.space[n - 1] {
                    if (space.low <= raw[..<n]) and (raw[..<n] <= space.high) {
                        let text_1 = raw[..<n]
                        raw = raw[n..]
                        for bfchar in m.bfchar {
                            if (bfchar.orig.length() == n) and (bfchar.orig == text_1) {
                                r = r.extend((utf16_decode(bfchar.repl) as [character]))
                                continue 'parse
                            }
                        }
                        for bfrange in m.bfrange {
                            if (bfrange.lo.length() == n) and (bfrange.lo <= text_1) and (text_1 <= bfrange.hi) {
                                if bfrange.dst.kind() == STRING {
                                    let mutable s = bfrange.dst.raw_string()
                                    if bfrange.lo != text_1 {
                                        let mutable b = (s as [byte])
                                        b[b.length() - 1] += text_1[text_1.length() - 1] - bfrange.lo[bfrange.lo.length() - 1]
                                        s = (b as string)
                                    }
                                    r = r.extend((utf16_decode(s) as [character]))
                                    continue 'parse
                                }
                                if bfrange.dst.kind() == ARRAY {
                                    let mutable n_1 = text_1[text_1.length() - 1] - bfrange.lo[bfrange.lo.length() - 1]
                                    let v = bfrange.dst.index((n_1 as integer))
                                    if v.kind() == STRING {
                                        let mutable s_1 = v.raw_string()
                                        r = r.extend((utf16_decode(s_1) as [character]))
                                        continue 'parse
                                    }
                                    if debug_on {
                                        fmt::printf("array %v\n", bfrange.dst)
                                    }
                                } else {
                                    if debug_on {
                                        fmt::printf("unknown dst %v\n", bfrange.dst)
                                    }
                                }
                                r = r.appending(NO_RUNE)
                                continue 'parse
                            }
                        }
                        r = r.appending(NO_RUNE)
                        continue 'parse
                    }
                }
                n += 1
            }
        }
        if debug_on {
            println("no code space found")
        }
        r = r.appending(NO_RUNE)
        raw = raw[1..]
    }
    return (r as string)
}

function read_cmap(to_unicode: Value) -> &Cmap {
    let mutable n = -1
    let mutable m: Cmap = Cmap {}
    let mutable ok = true
    interpret(to_unicode, function(stk: &Stack, op: string) {
        if not ok {
            return
        }
        when op is {
            "findresource" => {
                stk.pop()
                stk.pop()
                stk.push(new_dict())
            }
            "begincmap" => {
                stk.push(new_dict())
            }
            "endcmap" => {
                stk.pop()
            }
            "begincodespacerange" => {
                n = (stk.pop().int64() as integer)
            }
            "endcodespacerange" => {
                if n < 0 {
                    if debug_on {
                        println("missing begincodespacerange")
                    }
                    ok = false
                    return
                }
                {
                    let mutable i = 0
                    while i < n {
                        let (hi, lo) = (stk.pop().raw_string(), stk.pop().raw_string())
                        if (lo.length() == 0) or (lo.length() != hi.length()) {
                            if debug_on {
                                println("bad codespace range")
                            }
                            ok = false
                            return
                        }
                        m.space[lo.length() - 1] = m.space[lo.length() - 1].appending(ByteRange { low: lo, high: hi })
                        i += 1
                    }
                }
                n = -1
            }
            "beginbfchar" => {
                n = (stk.pop().int64() as integer)
            }
            "endbfchar" => {
                if n < 0 {
                    panic("missing beginbfchar")
                }
                {
                    let mutable i_1 = 0
                    while i_1 < n {
                        let (repl, orig) = (stk.pop().raw_string(), stk.pop().raw_string())
                        m.bfchar = m.bfchar.appending(Bfchar { orig: orig, repl: repl })
                        i_1 += 1
                    }
                }
            }
            "beginbfrange" => {
                n = (stk.pop().int64() as integer)
            }
            "endbfrange" => {
                if n < 0 {
                    panic("missing beginbfrange")
                }
                {
                    let mutable i_2 = 0
                    while i_2 < n {
                        let (dst, src_hi, src_lo) = (stk.pop(), stk.pop().raw_string(), stk.pop().raw_string())
                        m.bfrange = m.bfrange.appending(Bfrange { lo: src_lo, hi: src_hi, dst: dst })
                        i_2 += 1
                    }
                }
            }
            "defineresource" => {
                stk.pop().name()
                let value = stk.pop()
                stk.pop().name()
                stk.push(value)
            }
            _ => {
                if debug_on {
                    println("interp\t", op)
                }
            }
        }
    })
    if not ok {
        return nil
    }
    return &m
}

type Matrix = [[float; 3]; 3]

let ident = Matrix { ([float; 3]) { 1, 0, 0 }, ([float; 3]) { 0, 1, 0 }, ([float; 3]) { 0, 0, 1 } }

function (x: Matrix).mul(y: Matrix) -> Matrix {
    let mutable z: Matrix = ([[float; 3]; 3])::zero()
    {
        let mutable i = 0
        while i < 3 {
            {
                let mutable j = 0
                while j < 3 {
                    {
                        let mutable k = 0
                        while k < 3 {
                            z[i][j] += x[i][k] * y[k][j]
                            k += 1
                        }
                    }
                    j += 1
                }
            }
            i += 1
        }
    }
    return z
}

// A Text represents a single piece of text drawn on a page.
export struct Text {
    export font: string `json:"Font"`,
    export font_size: float `json:"FontSize"`,
    export x: float `json:"X"`,
    export y: float `json:"Y"`,
    export w: float `json:"W"`,
    export s: string `json:"S"`,
}

// A Rect represents a rectangle.
export struct Rect {
    export min: Point `json:"Min"`,
    export max: Point `json:"Max"`,
}

// A Point represents an X, Y pair.
export struct Point {
    export x: float `json:"X"`,
    export y: float `json:"Y"`,
}

// Content describes the basic content on a page: the text and any drawn rectangles.
export struct Content {
    export text: [Text] `json:"Text"`,
    export rect: [Rect] `json:"Rect"`,
}

struct Gstate {
    export tc: float `json:"Tc"`,
    export tw: float `json:"Tw"`,
    export th: float `json:"Th"`,
    export tl: float `json:"Tl"`,
    export tf: Font `json:"Tf"`,
    export tfs: float `json:"Tfs"`,
    export tmode: integer `json:"Tmode"`,
    export trise: float `json:"Trise"`,
    export tm: Matrix `json:"Tm"`,
    export tlm: Matrix `json:"Tlm"`,
    export trm: Matrix `json:"Trm"`,
    export ctm: Matrix `json:"CTM"`,
}

// GetPlainText returns the page's all text without format.
// fonts can be passed in (to improve parsing performance) or left nil
export function (p: Page).get_plain_text(mutable fonts: {string: &Font}) -> (string, Error) {
    let mutable result: string = ""
    let mutable err: Error = nil
    function() {
        defer function() {
            {
                let r = recover()
                if r != nil {
                    result = ""
                    err = errors::new(fmt::sprint(r))
                }
            }
        }()
        if p.v.is_null() or (p.v.key("Contents").kind() == NULL) {
            (result, err) = ("", nil)
            return
        }
        let strm = p.v.key("Contents")
        let mutable enc: TextEncoding = &NopEncoder {}
        if fonts == nil {
            fonts = ({string: &Font})::new()
            for font in p.fonts() {
                let f = p.font(font)
                fonts[font] = &f
            }
        }
        let text_builder: bytes::Buffer = bytes::Buffer {}
        let show_text = function(s: string) {
            text_builder.write_string(s)
        }
        let show_encoded_text = function(s_1: string) {
            for ch in enc.decode(s_1) {
                let (_, err_1) = text_builder.write_rune(ch)
                if err_1 != nil {
                    panic(err_1)
                }
            }
        }
        interpret(strm, function(stk: &Stack, op: string) {
            let n = stk.len()
            let mutable args = ([Value])::with_length(n)
            {
                let mutable i = n - 1
                while i >= 0 {
                    args[i] = stk.pop()
                    i -= 1
                }
            }
            when op is {
                _ => {
                    return
                }
                "BT" => {
                    show_text("\n")
                }
                "T*" => {
                    show_encoded_text("\n")
                }
                "Tf" => {
                    if args.length() != 2 {
                        panic("bad TL")
                    }
                    {
                        let (font_1, ok) = fonts[args[0].name()]
                        if ok {
                            enc = font_1.encoder()
                        } else {
                            enc = &NopEncoder {}
                        }
                    }
                }
                "\"" => {
                    if args.length() != 3 {
                        panic("bad \" operator")
                    }
                    {
                        if args.length() != 1 {
                            panic("bad ' operator")
                        }
                        {
                            if args.length() != 1 {
                                panic("bad Tj operator")
                            }
                            show_encoded_text(args[0].raw_string())
                        }
                    }
                }
                "'" => {
                    if args.length() != 1 {
                        panic("bad ' operator")
                    }
                    {
                        if args.length() != 1 {
                            panic("bad Tj operator")
                        }
                        show_encoded_text(args[0].raw_string())
                    }
                }
                "Tj" => {
                    if args.length() != 1 {
                        panic("bad Tj operator")
                    }
                    show_encoded_text(args[0].raw_string())
                }
                "TJ" => {
                    let v = args[0]
                    {
                        let mutable i_1 = 0
                        while i_1 < v.len() {
                            let x = v.index(i_1)
                            if x.kind() == STRING {
                                show_encoded_text(x.raw_string())
                            }
                            i_1 += 1
                        }
                    }
                }
            }
        })
        (result, err) = (text_builder.string(), nil)
        return
    }()
    return (result, err)
}

// Column represents the contents of a column
export struct Column {
    export position: int64 `json:"Position"`,
    export content: TextVertical `json:"Content"`,
}

// Columns is a list of column
export type Columns = [&Column]

// GetTextByColumn returns the page's all text grouped by column
export function (p: Page).get_text_by_column() -> (Columns, Error) {
    let mutable result = Columns::with_length(0)
    let mutable err: Error = nil
    defer function() {
        {
            let r = recover()
            if r != nil {
                result = Columns::with_length(0)
                err = errors::new(fmt::sprint(r))
            }
        }
    }()
    let show_text = function(enc: TextEncoding, current_x: float, current_y: float, s: string) {
        let text_builder: bytes::Buffer = bytes::Buffer {}
        for ch in enc.decode(s) {
            let (_, err_1) = text_builder.write_rune(ch)
            if err_1 != nil {
                panic(err_1)
            }
        }
        let text = Text { s: text_builder.string(), x: current_x, y: current_y }
        let mutable current_column: &Column = nil
        let mutable column_found = false
        for column in result {
            if (current_x as int64) == column.position {
                current_column = column
                column_found = true
                break
            }
        }
        if not column_found {
            current_column = &Column { position: (current_x as int64), content: TextVertical::with_length(0) }
            result = result.appending(current_column)
        }
        current_column.content = current_column.content.appending(text)
    }
    p.walk_text_blocks(show_text)
    for column_1 in result {
        sort::sort(column_1.content)
    }
    sort::slice(result, function(i: integer, j: integer) -> boolean {
        return result[i].position < result[j].position
    })
    return (result, err)
}

// Row represents the contents of a row
export struct Row {
    export position: int64 `json:"Position"`,
    export content: TextHorizontal `json:"Content"`,
}

// Rows is a list of rows
export type Rows = [&Row]

// GetTextByRow returns the page's all text grouped by rows
export function (p: Page).get_text_by_row() -> (Rows, Error) {
    let mutable result = Rows::with_length(0)
    let mutable err: Error = nil
    defer function() {
        {
            let r = recover()
            if r != nil {
                result = Rows::with_length(0)
                err = errors::new(fmt::sprint(r))
            }
        }
    }()
    let show_text = function(enc: TextEncoding, current_x: float, current_y: float, s: string) {
        let text_builder: bytes::Buffer = bytes::Buffer {}
        for ch in enc.decode(s) {
            let (_, err_1) = text_builder.write_rune(ch)
            if err_1 != nil {
                panic(err_1)
            }
        }
        let text = Text { s: text_builder.string(), x: current_x, y: current_y }
        let mutable current_row: &Row = nil
        let mutable row_found = false
        for row in result {
            if (current_y as int64) == row.position {
                current_row = row
                row_found = true
                break
            }
        }
        if not row_found {
            current_row = &Row { position: (current_y as int64), content: TextHorizontal::with_length(0) }
            result = result.appending(current_row)
        }
        current_row.content = current_row.content.appending(text)
    }
    p.walk_text_blocks(show_text)
    for row_1 in result {
        sort::sort(row_1.content)
    }
    sort::slice(result, function(i: integer, j: integer) -> boolean {
        return result[i].position > result[j].position
    })
    return (result, err)
}

function (p: Page).walk_text_blocks(walker: (enc: TextEncoding, x: float, y: float, s: string) -> unit) {
    if p.v.is_null() or (p.v.key("Contents").kind() == NULL) {
        return
    }
    let strm = p.v.key("Contents")
    let mutable fonts = ({string: &Font})::new()
    for font in p.fonts() {
        let f = p.font(font)
        fonts[font] = &f
    }
    let mutable enc: TextEncoding = &NopEncoder {}
    let mutable current_x: float = 0.0
    let mutable current_y: float = 0.0
    interpret(strm, function(stk: &Stack, op: string) {
        let n = stk.len()
        let mutable args = ([Value])::with_length(n)
        {
            let mutable i = n - 1
            while i >= 0 {
                args[i] = stk.pop()
                i -= 1
            }
        }
        when op is {
            _ => {
                return
            }
            "T*" => {
            }
            "Tf" => {
                if args.length() != 2 {
                    panic("bad TL")
                }
                {
                    let (font_1, ok) = fonts[args[0].name()]
                    if ok {
                        enc = font_1.encoder()
                    } else {
                        enc = &NopEncoder {}
                    }
                }
            }
            "\"" => {
                if args.length() != 3 {
                    panic("bad \" operator")
                }
                {
                    if args.length() != 1 {
                        panic("bad ' operator")
                    }
                    {
                        if args.length() != 1 {
                            panic("bad Tj operator")
                        }
                        walker(enc, current_x, current_y, args[0].raw_string())
                    }
                }
            }
            "'" => {
                if args.length() != 1 {
                    panic("bad ' operator")
                }
                {
                    if args.length() != 1 {
                        panic("bad Tj operator")
                    }
                    walker(enc, current_x, current_y, args[0].raw_string())
                }
            }
            "Tj" => {
                if args.length() != 1 {
                    panic("bad Tj operator")
                }
                walker(enc, current_x, current_y, args[0].raw_string())
            }
            "TJ" => {
                let v = args[0]
                {
                    let mutable i_1 = 0
                    while i_1 < v.len() {
                        let x = v.index(i_1)
                        if x.kind() == STRING {
                            walker(enc, current_x, current_y, x.raw_string())
                        }
                        i_1 += 1
                    }
                }
            }
            "Td" => {
                walker(enc, current_x, current_y, "")
            }
            "Tm" => {
                current_x = args[4].float64()
                current_y = args[5].float64()
            }
        }
    })
}

// Content returns the page's content.
export function (p: Page).content() -> Content {
    if p.v.is_null() or (p.v.key("Contents").kind() == NULL) {
        return Content {}
    }
    let strm = p.v.key("Contents")
    let mutable enc: TextEncoding = &NopEncoder {}
    let mutable g = Gstate { th: 1, ctm: ident }
    let mutable text: [Text] = nil
    let show_text = function(s: string) {
        let mutable n = 0
        let decoded = enc.decode(s)
        for ch in decoded {
            let mutable w0: float = 0.0
            if n < s.length() {
                w0 = g.tf.width((s[n] as integer))
            }
            n += 1
            let mutable f = g.tf.base_font()
            {
                let i = strings::index(f, "+")
                if i >= 0 {
                    f = f[i + 1..]
                }
            }
            let trm = Matrix { ([float; 3]) { g.tfs * g.th, 0, 0 }, ([float; 3]) { 0, g.tfs, 0 }, ([float; 3]) { 0, g.trise, 1 } }.mul(g.tm).mul(g.ctm)
            text = text.appending(Text { font: f, font_size: trm[0][0], x: trm[2][0], y: trm[2][1], w: (w0 / 1000) * trm[0][0], s: (ch as string) })
            let mutable tx = ((w0 / 1000) * g.tfs) + g.tc
            tx *= g.th
            g.tm = Matrix { ([float; 3]) { 1, 0, 0 }, ([float; 3]) { 0, 1, 0 }, ([float; 3]) { tx, 0, 1 } }.mul(g.tm)
        }
    }
    let mutable rect: [Rect] = nil
    let mutable gstack: [Gstate] = nil
    interpret(strm, function(stk: &Stack, op: string) {
        let n_1 = stk.len()
        let mutable args = ([Value])::with_length(n_1)
        {
            let mutable i_1 = n_1 - 1
            while i_1 >= 0 {
                args[i_1] = stk.pop()
                i_1 -= 1
            }
        }
        when op is {
            _ => {
                return
            }
            "cm" => {
                if args.length() != 6 {
                    panic("bad g.Tm")
                }
                let mutable m: Matrix = ([[float; 3]; 3])::zero()
                {
                    let mutable i_2 = 0
                    while i_2 < 6 {
                        m[i_2 / 2][i_2 % 2] = args[i_2].float64()
                        i_2 += 1
                    }
                }
                m[2][2] = 1
                g.ctm = m.mul(g.ctm)
            }
            "gs" => {
            }
            "f" => {
            }
            "g" => {
            }
            "l" => {
            }
            "m" => {
            }
            "cs" => {
            }
            "scn" => {
            }
            "re" => {
                if args.length() != 4 {
                    panic("bad re")
                }
                let (x, y, w, h) = (args[0].float64(), args[1].float64(), args[2].float64(), args[3].float64())
                rect = rect.appending(Rect { min: Point { x: x, y: y }, max: Point { x: x + w, y: y + h } })
            }
            "q" => {
                gstack = gstack.appending(g)
            }
            "Q" => {
                let n_2 = gstack.length() - 1
                g = gstack[n_2]
                gstack = gstack[..<n_2]
            }
            "BT" => {
                g.tm = ident
                g.tlm = g.tm
            }
            "ET" => {
            }
            "T*" => {
                let x_1 = Matrix { ([float; 3]) { 1, 0, 0 }, ([float; 3]) { 0, 1, 0 }, ([float; 3]) { 0, -g.tl, 1 } }
                g.tlm = x_1.mul(g.tlm)
                g.tm = g.tlm
            }
            "Tc" => {
                if args.length() != 1 {
                    panic("bad g.Tc")
                }
                g.tc = args[0].float64()
            }
            "TD" => {
                if args.length() != 2 {
                    panic("bad Td")
                }
                g.tl = -args[1].float64()
                {
                    if args.length() != 2 {
                        panic("bad Td")
                    }
                    let tx_1 = args[0].float64()
                    let ty = args[1].float64()
                    let x_2 = Matrix { ([float; 3]) { 1, 0, 0 }, ([float; 3]) { 0, 1, 0 }, ([float; 3]) { tx_1, ty, 1 } }
                    g.tlm = x_2.mul(g.tlm)
                    g.tm = g.tlm
                }
            }
            "Td" => {
                if args.length() != 2 {
                    panic("bad Td")
                }
                let tx_2 = args[0].float64()
                let ty_1 = args[1].float64()
                let x_3 = Matrix { ([float; 3]) { 1, 0, 0 }, ([float; 3]) { 0, 1, 0 }, ([float; 3]) { tx_2, ty_1, 1 } }
                g.tlm = x_3.mul(g.tlm)
                g.tm = g.tlm
            }
            "Tf" => {
                if args.length() != 2 {
                    panic("bad TL")
                }
                let f_1 = args[0].name()
                g.tf = p.font(f_1)
                enc = g.tf.encoder()
                if enc == nil {
                    if debug_on {
                        println("no cmap for", f_1)
                    }
                    enc = &NopEncoder {}
                }
                g.tfs = args[1].float64()
            }
            "\"" => {
                if args.length() != 3 {
                    panic("bad \" operator")
                }
                g.tw = args[0].float64()
                g.tc = args[1].float64()
                args = args[2..]
                {
                    if args.length() != 1 {
                        panic("bad ' operator")
                    }
                    let x_4 = Matrix { ([float; 3]) { 1, 0, 0 }, ([float; 3]) { 0, 1, 0 }, ([float; 3]) { 0, -g.tl, 1 } }
                    g.tlm = x_4.mul(g.tlm)
                    g.tm = g.tlm
                    {
                        if args.length() != 1 {
                            panic("bad Tj operator")
                        }
                        show_text(args[0].raw_string())
                    }
                }
            }
            "'" => {
                if args.length() != 1 {
                    panic("bad ' operator")
                }
                let x_5 = Matrix { ([float; 3]) { 1, 0, 0 }, ([float; 3]) { 0, 1, 0 }, ([float; 3]) { 0, -g.tl, 1 } }
                g.tlm = x_5.mul(g.tlm)
                g.tm = g.tlm
                {
                    if args.length() != 1 {
                        panic("bad Tj operator")
                    }
                    show_text(args[0].raw_string())
                }
            }
            "Tj" => {
                if args.length() != 1 {
                    panic("bad Tj operator")
                }
                show_text(args[0].raw_string())
            }
            "TJ" => {
                let v = args[0]
                {
                    let mutable i_3 = 0
                    while i_3 < v.len() {
                        let x_6 = v.index(i_3)
                        if x_6.kind() == STRING {
                            show_text(x_6.raw_string())
                        } else {
                            let tx_3 = (-x_6.float64() / 1000) * g.tfs * g.th
                            g.tm = Matrix { ([float; 3]) { 1, 0, 0 }, ([float; 3]) { 0, 1, 0 }, ([float; 3]) { tx_3, 0, 1 } }.mul(g.tm)
                        }
                        i_3 += 1
                    }
                }
                show_text("\n")
            }
            "TL" => {
                if args.length() != 1 {
                    panic("bad TL")
                }
                g.tl = args[0].float64()
            }
            "Tm" => {
                if args.length() != 6 {
                    panic("bad g.Tm")
                }
                let mutable m_1: Matrix = ([[float; 3]; 3])::zero()
                {
                    let mutable i_4 = 0
                    while i_4 < 6 {
                        m_1[i_4 / 2][i_4 % 2] = args[i_4].float64()
                        i_4 += 1
                    }
                }
                m_1[2][2] = 1
                g.tm = m_1
                g.tlm = m_1
            }
            "Tr" => {
                if args.length() != 1 {
                    panic("bad Tr")
                }
                g.tmode = (args[0].int64() as integer)
            }
            "Ts" => {
                if args.length() != 1 {
                    panic("bad Ts")
                }
                g.trise = args[0].float64()
            }
            "Tw" => {
                if args.length() != 1 {
                    panic("bad g.Tw")
                }
                g.tw = args[0].float64()
            }
            "Tz" => {
                if args.length() != 1 {
                    panic("bad Tz")
                }
                g.th = args[0].float64() / 100
            }
        }
    })
    return Content { text: text, rect: rect }
}

// TextVertical implements sort.Interface for sorting
// a slice of Text values in vertical order, top to bottom,
// and then left to right within a line.
export type TextVertical = [Text]

export function (x: TextVertical).len() -> integer {
    return x.length()
}

export function (mutable x: TextVertical).swap(i: integer, j: integer) {
    (x[i], x[j]) = (x[j], x[i])
}

export function (x: TextVertical).less(i: integer, j: integer) -> boolean {
    if x[i].y != x[j].y {
        return x[i].y > x[j].y
    }
    return x[i].x < x[j].x
}

// TextHorizontal implements sort.Interface for sorting
// a slice of Text values in horizontal order, left to right,
// and then top to bottom within a column.
export type TextHorizontal = [Text]

export function (x: TextHorizontal).len() -> integer {
    return x.length()
}

export function (mutable x: TextHorizontal).swap(i: integer, j: integer) {
    (x[i], x[j]) = (x[j], x[i])
}

export function (x: TextHorizontal).less(i: integer, j: integer) -> boolean {
    if x[i].x != x[j].x {
        return x[i].x < x[j].x
    }
    return x[i].y > x[j].y
}

// An Outline is a tree describing the outline (also known as the table of contents)
// of a document.
export struct Outline {
    export title: string `json:"Title"`,
    export child: [Outline] `json:"Child"`,
}

// Outline returns the document outline.
// The Outline returned is the root of the outline tree and typically has no Title itself.
// That is, the children of the returned root are the top-level entries in the outline.
export function (r: &Reader).outline() -> Outline {
    return build_outline(r.trailer().key("Root").key("Outlines"))
}

function build_outline(entry: Value) -> Outline {
    let mutable x: Outline = Outline {}
    x.title = entry.key("Title").text()
    {
        let mutable child = entry.key("First")
        while child.kind() == DICT {
            x.child = x.child.appending(build_outline(child))
            child = child.key("Next")
        }
    }
    return x
}
