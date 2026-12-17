// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Reading of PDF tokens and objects from a raw byte stream.

module pdf

import fmt
import io
import strconv

// A token is a PDF token in the input stream, one of the following Go types:
//
//	bool, a PDF boolean
//	int64, a PDF integer
//	float64, a PDF real
//	string, a PDF string literal
//	keyword, a PDF keyword
//	name, a PDF name without the leading slash
interface Token {}

// A name is a PDF name, without the leading slash.
type Name = string

// A keyword is a PDF keyword.
// Delimiter tokens used in higher-level syntax,
// such as "<<", ">>", "[", "]", "{", "}", are also treated as keywords.
type Keyword = string

// A buffer holds buffered input bytes from the PDF file.
struct Buffer {
    r: io::Reader,
    buf: [byte],
    pos: integer,
    offset: int64,
    tmp: [byte],
    unread: [Token],
    allow_eof: boolean,
    allow_objptr: boolean,
    allow_stream: boolean,
    eof: boolean,
    key: [byte],
    use_aes: boolean,
    objptr: Objptr,
}

// newBuffer returns a new buffer reading from r at the given offset.
function new_buffer(r: io::Reader, offset: int64) -> &Buffer {
    return &Buffer { r: r, offset: offset, buf: ([byte])::with_capacity(4096), allow_objptr: true, allow_stream: true }
}

function (mutable b: &Buffer).seek(offset: int64) {
    b.offset = offset
    b.buf = b.buf[..<0]
    b.pos = 0
    b.unread = b.unread[..<0]
}

function (mutable b: &Buffer).read_byte() -> byte {
    if b.pos >= b.buf.length() {
        b.reload()
        if b.pos >= b.buf.length() {
            return '\n'
        }
    }
    let c = b.buf[b.pos]
    b.pos += 1
    return c
}

function (b: &Buffer).errorf(format: string, args: [any]...) {
    panic(fmt::errorf(format, args...))
}

function (mutable b: &Buffer).reload() -> boolean {
    let mutable n = b.buf.capacity() - ((b.offset % (b.buf.capacity() as int64)) as integer)
    let (_tmp, err) = b.r.read(b.buf[..<n])
    n = _tmp
    if (n == 0) and (err != nil) {
        b.buf = b.buf[..<0]
        b.pos = 0
        if b.allow_eof and (err == io::eof) {
            b.eof = true
            return false
        }
        b.errorf("malformed PDF: reading at offset %d: %v", b.offset, err)
        return false
    }
    b.offset += (n as int64)
    b.buf = b.buf[..<n]
    b.pos = 0
    return true
}

function (mutable b: &Buffer).seek_forward(offset: int64) {
    while b.offset < offset {
        if not b.reload() {
            return
        }
    }
    b.pos = b.buf.length() - ((b.offset - offset) as integer)
}

function (b: &Buffer).read_offset() -> int64 {
    return (b.offset - (b.buf.length() as int64)) + (b.pos as int64)
}

function (mutable b: &Buffer).unread_byte() {
    if b.pos > 0 {
        b.pos -= 1
    }
}

function (mutable b: &Buffer).unread_token(t: Token) {
    b.unread = b.unread.appending(t)
}

function (mutable b: &Buffer).read_token() -> Token {
    {
        let n = b.unread.length()
        if n > 0 {
            let t = b.unread[n - 1]
            b.unread = b.unread[..<n - 1]
            return t
        }
    }
    let mutable c = b.read_byte()
    loop {
        if is_space(c) {
            if b.eof {
                return io::eof
            }
            c = b.read_byte()
        } else if c == '%' {
            while (c != '\r') and (c != '\n') {
                c = b.read_byte()
            }
        } else {
            break
        }
    }
    when c is {
        '<' => {
            if b.read_byte() == '<' {
                return ("<<" as Keyword)
            }
            b.unread_byte()
            return b.read_hex_string()
        }
        '(' => {
            return b.read_literal_string()
        }
        '[' | ']' | '{' | '}' => {
            return ((c as string) as Keyword)
        }
        '/' => {
            return b.read_name()
        }
        '>' => {
            if b.read_byte() == '>' {
                return (">>" as Keyword)
            }
            b.unread_byte()
            {
                if is_delim(c) {
                    b.errorf("unexpected delimiter %#q", (c as character))
                    return nil
                }
                b.unread_byte()
                return b.read_keyword()
            }
        }
        _ => {
            if is_delim(c) {
                b.errorf("unexpected delimiter %#q", (c as character))
                return nil
            }
            b.unread_byte()
            return b.read_keyword()
        }
    }
}

function (mutable b: &Buffer).read_hex_string() -> Token {
    let mutable tmp = b.tmp[..<0]
    loop {
        label 'loop_:
        let c = b.read_byte()
        if c == '>' {
            break
        }
        if is_space(c) {
            jump 'loop_
        }
        label 'loop2:
        let c2 = b.read_byte()
        if is_space(c2) {
            jump 'loop2
        }
        let x = (unhex(c) << 4) | unhex(c2)
        if x < 0 {
            b.errorf("malformed hex string %c %c %s", c, c2, b.buf[b.pos..])
            break
        }
        tmp = tmp.appending((x as byte))
    }
    b.tmp = tmp
    return (tmp as string)
}

function unhex(b: byte) -> integer {
    when {
        (('0' <= b) and (b <= '9')) => {
            return (b as integer) - '0'
        }
        (('a' <= b) and (b <= 'f')) => {
            return ((b as integer) - 'a') + 10
        }
        (('A' <= b) and (b <= 'F')) => {
            return ((b as integer) - 'A') + 10
        }
    }
    return -1
}

function (mutable b: &Buffer).read_literal_string() -> Token {
    let mutable tmp = b.tmp[..<0]
    let mutable depth = 1
    label 'loop_:
    while not b.eof {
        let mutable c = b.read_byte()
        when c is {
            _ => {
                tmp = tmp.appending(c)
            }
            '(' => {
                depth += 1
                tmp = tmp.appending(c)
            }
            ')' => {
                {
                    depth -= 1
                    if depth == 0 {
                        break 'loop_
                    }
                }
                tmp = tmp.appending(c)
            }
            '\\' => {
                {
                    c = b.read_byte()
                    when c is {
                        _ => {
                            b.errorf("invalid escape sequence \\%c", c)
                            tmp = tmp.appending_all(['\\', c])
                        }
                        'n' => {
                            tmp = tmp.appending('\n')
                        }
                        'r' => {
                            tmp = tmp.appending('\r')
                        }
                        'b' => {
                            tmp = tmp.appending('\b')
                        }
                        't' => {
                            tmp = tmp.appending('\t')
                        }
                        'f' => {
                            tmp = tmp.appending('\f')
                        }
                        '(' | ')' | '\\' => {
                            tmp = tmp.appending(c)
                        }
                        '\r' => {
                            if b.read_byte() != '\n' {
                                b.unread_byte()
                            }
                            {
                            }
                        }
                        '\n' => {
                        }
                        '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' => {
                            let mutable x = ((c - '0') as integer)
                            {
                                let mutable i = 0
                                while i < 2 {
                                    c = b.read_byte()
                                    if (c < '0') or (c > '7') {
                                        b.unread_byte()
                                        break
                                    }
                                    x = (x * 8) + ((c - '0') as integer)
                                    i += 1
                                }
                            }
                            if x > 255 {
                                b.errorf("invalid octal escape \\%03o", x)
                            }
                            tmp = tmp.appending((x as byte))
                        }
                    }
                }
            }
        }
    }
    b.tmp = tmp
    return (tmp as string)
}

function (mutable b: &Buffer).read_name() -> Token {
    let mutable tmp = b.tmp[..<0]
    loop {
        let c = b.read_byte()
        if is_delim(c) or is_space(c) {
            b.unread_byte()
            break
        }
        if c == '#' {
            let x = (unhex(b.read_byte()) << 4) | unhex(b.read_byte())
            if x < 0 {
                b.errorf("malformed name")
            }
            tmp = tmp.appending((x as byte))
            continue
        }
        tmp = tmp.appending(c)
    }
    b.tmp = tmp
    return ((tmp as string) as Name)
}

function (mutable b: &Buffer).read_keyword() -> Token {
    let mutable tmp = b.tmp[..<0]
    loop {
        let c = b.read_byte()
        if is_delim(c) or is_space(c) {
            b.unread_byte()
            break
        }
        tmp = tmp.appending(c)
    }
    b.tmp = tmp
    let s = (tmp as string)
    when {
        (s == "true") => {
            return true
        }
        (s == "false") => {
            return false
        }
        is_integer(s) => {
            let (x, err) = strconv::parse_int(s, 10, 64)
            if err != nil {
                b.errorf("invalid integer %s", s)
            }
            return x
        }
        is_real(s) => {
            let (x_1, err_1) = strconv::parse_float(s, 64)
            if err_1 != nil {
                b.errorf("invalid real %s", s)
            }
            return x_1
        }
    }
    return ((tmp as string) as Keyword)
}

function is_integer(mutable s: string) -> boolean {
    if (s.length() > 0) and ((s[0] == '+') or (s[0] == '-')) {
        s = s[1..]
    }
    if s.length() == 0 {
        return false
    }
    for c in s {
        if (c < '0') or ('9' < c) {
            return false
        }
    }
    return true
}

function is_real(mutable s: string) -> boolean {
    if (s.length() > 0) and ((s[0] == '+') or (s[0] == '-')) {
        s = s[1..]
    }
    if s.length() == 0 {
        return false
    }
    let mutable ndot = 0
    for c in s {
        if c == '.' {
            ndot += 1
            continue
        }
        if (c < '0') or ('9' < c) {
            return false
        }
    }
    return ndot == 1
}

// An object is a PDF syntax object, one of the following Go types:
//
//	bool, a PDF boolean
//	int64, a PDF integer
//	float64, a PDF real
//	string, a PDF string literal
//	name, a PDF name without the leading slash
//	dict, a PDF dictionary
//	array, a PDF array
//	stream, a PDF stream
//	objptr, a PDF object reference
//	objdef, a PDF object definition
//
// An object may also be nil, to represent the PDF null.
interface Object {}

type Dict = {Name: Object}

type Array = [Object]

struct Stream {
    hdr: Dict,
    ptr: Objptr,
    offset: int64,
}

struct Objptr {
    id: uint32,
    gen: uint16,
}

struct Objdef {
    ptr: Objptr,
    obj: Object,
}

function (mutable b: &Buffer).read_object() -> Object {
    let mutable tok = b.read_token()
    {
        let (kw, ok) = try_as<Keyword>(tok)
        if ok {
            when kw is {
                "null" => {
                    return nil
                }
                "<<" => {
                    return b.read_dict()
                }
                "[" => {
                    return b.read_array()
                }
                ">>" => {
                    return nil
                }
            }
            b.errorf("unexpected keyword %q parsing object", kw)
            return nil
        }
    }
    {
        let (str, ok_1) = try_as<string>(tok)
        if ok_1 and (b.key != nil) and (b.objptr.id != 0) {
            tok = decrypt_string(b.key, b.use_aes, b.objptr, str)
        }
    }
    if not b.allow_objptr {
        return tok
    }
    {
        let (t1, ok_2) = try_as<int64>(tok)
        if ok_2 and (((t1 as uint32) as int64) == t1) {
            let tok2 = b.read_token()
            {
                let (t2, ok_3) = try_as<int64>(tok2)
                if ok_3 and (((t2 as uint16) as int64) == t2) {
                    let tok3 = b.read_token()
                    when tok3 is {
                        ("R" as Keyword) => {
                            return Objptr { id: (t1 as uint32), gen: (t2 as uint16) }
                        }
                        ("obj" as Keyword) => {
                            let old = b.objptr
                            b.objptr = Objptr { id: (t1 as uint32), gen: (t2 as uint16) }
                            let obj = b.read_object()
                            {
                                let (_, ok_4) = try_as<Stream>(obj)
                                if not ok_4 {
                                    let tok4 = b.read_token()
                                    if tok4 != ("endobj" as Keyword) {
                                        b.errorf("missing endobj after indirect object definition")
                                        b.unread_token(tok4)
                                    }
                                }
                            }
                            b.objptr = old
                            return Objdef { ptr: Objptr { id: (t1 as uint32), gen: (t2 as uint16) }, obj: obj }
                        }
                    }
                    b.unread_token(tok3)
                }
            }
            b.unread_token(tok2)
        }
    }
    return tok
}

function (b: &Buffer).read_array() -> Object {
    let mutable x: Array = nil
    loop {
        let tok = b.read_token()
        if (tok == nil) or (tok == ("]" as Keyword)) {
            break
        }
        b.unread_token(tok)
        x = x.appending(b.read_object())
    }
    return x
}

function (b: &Buffer).read_dict() -> Object {
    let mutable x = make(Dict)
    loop {
        let mutable tok = b.read_token()
        if (tok == nil) or (tok == (">>" as Keyword)) {
            break
        }
        if tok == io::eof {
            tok = b.read_token()
            break
        }
        let (n, ok) = try_as<Name>(tok)
        if not ok {
            fmt::printf("DEBUG: %T(%v)\n. Skip dict", tok, tok)
            b.errorf("unexpected non-name key %T(%v) parsing dictionary", tok, tok)
            continue
        }
        x[n] = b.read_object()
    }
    if not b.allow_stream {
        return x
    }
    let mutable tok_1 = b.read_token()
    if tok_1 != ("stream" as Keyword) {
        b.unread_token(tok_1)
        return x
    }
    when b.read_byte() is {
        '\r' => {
            if b.read_byte() != '\n' {
                b.unread_byte()
            }
        }
        '\n' => {
        }
        _ => {
            b.errorf("stream keyword not followed by newline")
        }
    }
    return Stream { hdr: x, ptr: b.objptr, offset: b.read_offset() }
}

function is_space(b: byte) -> boolean {
    when b is {
        '\x00' | '\t' | '\n' | '\f' | '\r' | ' ' => {
            return true
        }
    }
    return false
}

function is_delim(b: byte) -> boolean {
    when b is {
        '<' | '>' | '(' | ')' | '[' | ']' | '{' | '}' | '/' | '%' => {
            return true
        }
    }
    return false
}
