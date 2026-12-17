// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module pdf

import fmt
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
    return Font { v: p.resources().key("Font").key(name) }
}

// A Font represent a font in a PDF file.
// The methods interpret a Font dictionary stored in V.
export struct Font {
    export v: Value `json:"V"`,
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
export function (f: Font).encoder() -> TextEncoding {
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
                    return &NopEncoder {}
                }
                _ => {
                    println("unknown encoding", enc.name())
                    return &NopEncoder {}
                }
            }
        }
        DICT => {
            return &DictEncoder { v: enc.key("Differences") }
        }
        NULL => {
        }
        _ => {
            println("unexpected encoding", enc.string())
            return &NopEncoder {}
        }
    }
    let to_unicode = f.v.key("ToUnicode")
    if to_unicode.kind() == DICT {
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

struct Cmap {
    space: [[[string; 2]]; 4],
    bfrange: [Bfrange],
}

export function (m: &Cmap).decode(mutable raw: string) -> string {
    let mutable r: [character] = nil
    label 'parse:
    while raw.length() > 0 {
        {
            let mutable n = 1
            while (n <= 4) and (n <= raw.length()) {
                for space in m.space[n - 1] {
                    if (space[0] <= raw[..<n]) and (raw[..<n] <= space[1]) {
                        let text_1 = raw[..<n]
                        raw = raw[n..]
                        for bf in m.bfrange {
                            if (bf.lo.length() == n) and (bf.lo <= text_1) and (text_1 <= bf.hi) {
                                if bf.dst.kind() == STRING {
                                    let mutable s = bf.dst.raw_string()
                                    if bf.lo != text_1 {
                                        let mutable b = (s as [byte])
                                        b[b.length() - 1] += text_1[text_1.length() - 1] - bf.lo[bf.lo.length() - 1]
                                        s = (b as string)
                                    }
                                    r = r.extend((utf16_decode(s) as [character]))
                                    continue 'parse
                                }
                                if bf.dst.kind() == ARRAY {
                                    fmt::printf("array %v\n", bf.dst)
                                } else {
                                    fmt::printf("unknown dst %v\n", bf.dst)
                                }
                                r = r.appending(NO_RUNE)
                                continue 'parse
                            }
                        }
                        fmt::printf("no text for %q", text_1)
                        r = r.appending(NO_RUNE)
                        continue 'parse
                    }
                }
                n += 1
            }
        }
        println("no code space found")
        r = r.appending(NO_RUNE)
        raw = raw[1..]
    }
    return (r as string)
}

struct Bfrange {
    lo: string,
    hi: string,
    dst: Value,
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
                let category = stk.pop()
                let key = stk.pop()
                fmt::println("findresource", key, category)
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
                    println("missing begincodespacerange")
                    ok = false
                    return
                }
                {
                    let mutable i = 0
                    while i < n {
                        let (hi, lo) = (stk.pop().raw_string(), stk.pop().raw_string())
                        if (lo.length() == 0) or (lo.length() != hi.length()) {
                            println("bad codespace range")
                            ok = false
                            return
                        }
                        m.space[lo.length() - 1] = m.space[lo.length() - 1].appending(([string; 2]) { lo, hi })
                        i += 1
                    }
                }
                n = -1
            }
            "beginbfrange" => {
                n = (stk.pop().int64() as integer)
            }
            "endbfrange" => {
                if n < 0 {
                    panic("missing beginbfrange")
                }
                {
                    let mutable i_1 = 0
                    while i_1 < n {
                        let (dst, src_hi, src_lo) = (stk.pop(), stk.pop().raw_string(), stk.pop().raw_string())
                        m.bfrange = m.bfrange.appending(Bfrange { lo: src_lo, hi: src_hi, dst: dst })
                        i_1 += 1
                    }
                }
            }
            "defineresource" => {
                let category_1 = stk.pop().name()
                let value = stk.pop()
                let key_1 = stk.pop().name()
                fmt::println("defineresource", key_1, value, category_1)
                stk.push(value)
            }
            _ => {
                println("interp\t", op)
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

// Content returns the page's content.
export function (p: Page).content() -> Content {
    let strm = p.v.key("Contents")
    let mutable enc: TextEncoding = &NopEncoder {}
    let mutable g = Gstate { th: 1, ctm: ident }
    let mutable text: [Text] = nil
    let show_text = function(s: string) {
        let mutable n = 0
        for ch in enc.decode(s) {
            let trm = Matrix { ([float; 3]) { g.tfs * g.th, 0, 0 }, ([float; 3]) { 0, g.tfs, 0 }, ([float; 3]) { 0, g.trise, 1 } }.mul(g.tm).mul(g.ctm)
            let w0 = g.tf.width((s[n] as integer))
            n += 1
            if ch != ' ' {
                let mutable f = g.tf.base_font()
                {
                    let i = strings::index(f, "+")
                    if i >= 0 {
                        f = f[i + 1..]
                    }
                }
                text = text.appending(Text { font: f, font_size: trm[0][0], x: trm[2][0], y: trm[2][1], w: (w0 / 1000) * trm[0][0], s: (ch as string) })
            }
            let mutable tx = ((w0 / 1000) * g.tfs) + g.tc
            if ch == ' ' {
                tx += g.tw
            }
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
                let gs = p.resources().key("ExtGState").key(args[0].name())
                let font = gs.key("Font")
                if (font.kind() == ARRAY) and (font.len() == 2) {
                }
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
                    println("no cmap for", f_1)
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

// TextVertical implements sort.Interface for sorting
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
