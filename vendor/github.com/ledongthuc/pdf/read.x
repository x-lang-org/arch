// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package pdf implements reading of PDF files.
//
// Overview
//
// PDF is Adobe's Portable Document Format, ubiquitous on the internet.
// A PDF document is a complex data format built on a fairly simple structure.
// This package exposes the simple structure along with some wrappers to
// extract basic information. If more complex information is needed, it is
// possible to extract that information by interpreting the structure exposed
// by this package.
//
// Specifically, a PDF is a data structure built from Values, each of which has
// one of the following Kinds:
//
//	Null, for the null object.
//	Integer, for an integer.
//	Real, for a floating-point number.
//	Bool, for a boolean value.
//	Name, for a name constant (as in /Helvetica).
//	String, for a string constant.
//	Dict, for a dictionary of name-value pairs.
//	Array, for an array of values.
//	Stream, for an opaque data stream and associated header dictionary.
//
// The accessors on Value—Int64, Float64, Bool, Name, and so on—return
// a view of the data as the given type. When there is no appropriate view,
// the accessor returns a zero result. For example, the Name accessor returns
// the empty string if called on a Value v for which v.Kind() != Name.
// Returning zero values this way, especially from the Dict and Array accessors,
// which themselves return Values, makes it possible to traverse a PDF quickly
// without writing any error checking. On the other hand, it means that mistakes
// can go unreported.
//
// The basic structure of the PDF file is exposed as the graph of Values.
//
// Most richer data structures in a PDF file are dictionaries with specific interpretations
// of the name-value pairs. The Font and Page wrappers make the interpretation
// of a specific Value as the corresponding type easier. They are only helpers, though:
// they are implemented only in terms of the Value API and could be moved outside
// the package. Equally important, traversal of other PDF data structures can be implemented
// in other packages as needed.
//

module pdf

import bytes
import compress.zlib
import crypto.aes
import crypto.cipher
import crypto.md5
import crypto.rc4
import encoding.ascii85
import fmt
import io
import io.ioutil
import os
import sort
import strconv

// DebugOn is responsible for logging messages into stdout. If problems arise during reading, set it true.
export let debug_on = false

// A Reader is a single PDF file open for reading.
export struct Reader {
    f: io::ReaderAt,
    end: int64,
    xref: [Xref],
    trailer_field: Dict,
    trailerptr: Objptr,
    key: [byte],
    use_aes: boolean,
}

struct Xref {
    ptr: Objptr,
    in_stream: boolean,
    stream: Objptr,
    offset: int64,
}

function (r: &Reader).errorf(format: string, args: [any]...) {
    panic(fmt::errorf(format, args...))
}

// Open opens a file for reading.
export function open(file: string) -> (&os::File, &Reader, Error) {
    let (f, mutable err) = os::open(file)
    if err != nil {
        f.close()
        return (nil, nil, err)
    }
    let (fi, _tmp) = f.stat()
    err = _tmp
    if err != nil {
        f.close()
        return (nil, nil, err)
    }
    let (reader, _tmp_1) = new_reader(f, fi.size())
    err = _tmp_1
    if err != nil {
        f.close()
        return (nil, nil, err)
    }
    return (f, reader, err)
}

// NewReader opens a file for reading, using the data in f with the given total size.
export function new_reader(f: io::ReaderAt, size: int64) -> (&Reader, Error) {
    return new_reader_encrypted(f, size, nil)
}

// NewReaderEncrypted opens a file for reading, using the data in f with the given total size.
// If the PDF is encrypted, NewReaderEncrypted calls pw repeatedly to obtain passwords
// to try. If pw returns the empty string, NewReaderEncrypted stops trying to decrypt
// the file and returns an error.
export function new_reader_encrypted(f: io::ReaderAt, size: int64, pw: () -> string) -> (&Reader, Error) {
    let mutable buf = ([byte])::with_length(10)
    f.read_at(buf, 0)
    if not bytes::has_prefix(buf, ("%PDF-1." as [byte])) or (buf[7] < '0') or (buf[7] > '7') or ((buf[8] != '\r') and (buf[8] != '\n')) {
        return (nil, fmt::errorf("not a PDF file: invalid header"))
    }
    let end = size
    const END_CHUNK = 100
    buf = ([byte])::with_length(END_CHUNK)
    f.read_at(buf, end - END_CHUNK)
    while ((buf.length() > 0) and (buf[buf.length() - 1] == '\n')) or (buf[buf.length() - 1] == '\r') {
        buf = buf[..<buf.length() - 1]
    }
    buf = bytes::trim_right(buf, "\r\n\t ")
    if not bytes::has_suffix(buf, ("%%EOF" as [byte])) {
        return (nil, fmt::errorf("not a PDF file: missing %%%%EOF"))
    }
    let i = find_last_line(buf, "startxref")
    if i < 0 {
        return (nil, fmt::errorf("malformed PDF file: missing final startxref"))
    }
    let mutable r = &Reader { f: f, end: end }
    let pos = (end - END_CHUNK) + (i as int64)
    let mutable b = new_buffer(io::new_section_reader(f, pos, end - pos), pos)
    if b.read_token() != ("startxref" as Keyword) {
        return (nil, fmt::errorf("malformed PDF file: missing startxref"))
    }
    let (startxref, ok) = try_as<int64>(b.read_token())
    if not ok {
        return (nil, fmt::errorf("malformed PDF file: startxref not followed by integer"))
    }
    b = new_buffer(io::new_section_reader(r.f, startxref, r.end - startxref), startxref)
    let (xref, trailerptr, trailer, mutable err) = read_xref(r, b)
    if err != nil {
        return (nil, err)
    }
    r.xref = xref
    r.trailer_field = trailer
    r.trailerptr = trailerptr
    if trailer["Encrypt"] == nil {
        return (r, nil)
    }
    err = r.init_encrypt("")
    if err == nil {
        return (r, nil)
    }
    if (pw == nil) or (err != err_invalid_password) {
        return (nil, err)
    }
    loop {
        let next = pw()
        if next == "" {
            break
        }
        if r.init_encrypt(next) == nil {
            return (r, nil)
        }
    }
    return (nil, err)
}

// Trailer returns the file's Trailer value.
export function (r: &Reader).trailer() -> Value {
    return Value { r: r, ptr: r.trailerptr, data: r.trailer_field }
}

function read_xref(r: &Reader, b: &Buffer) -> ([Xref], Objptr, Dict, Error) {
    let tok = b.read_token()
    if tok == ("xref" as Keyword) {
        return read_xref_table(r, b)
    }
    {
        let (_, ok) = try_as<int64>(tok)
        if ok {
            b.unread_token(tok)
            return read_xref_stream(r, b)
        }
    }
    return (nil, Objptr {}, nil, fmt::errorf("malformed PDF: cross-reference table not found: %v", tok))
}

function read_xref_stream(r: &Reader, b: &Buffer) -> ([Xref], Objptr, Dict, Error) {
    let obj1 = b.read_object()
    let (obj, mutable ok) = try_as<Objdef>(obj1)
    if not ok {
        return (nil, Objptr {}, nil, fmt::errorf("malformed PDF: cross-reference table not found: %v", objfmt(obj1)))
    }
    let strmptr = obj.ptr
    let (strm, _tmp) = try_as<Stream>(obj.obj)
    ok = _tmp
    if not ok {
        return (nil, Objptr {}, nil, fmt::errorf("malformed PDF: cross-reference table not found: %v", objfmt(obj)))
    }
    if strm.hdr["Type"] != ("XRef" as Name) {
        return (nil, Objptr {}, nil, fmt::errorf("malformed PDF: xref stream does not have type XRef"))
    }
    let (size, _tmp_1) = try_as<int64>(strm.hdr["Size"])
    ok = _tmp_1
    if not ok {
        return (nil, Objptr {}, nil, fmt::errorf("malformed PDF: xref stream missing Size"))
    }
    let mutable table = ([Xref])::with_length(size)
    let (_tmp_2, mutable err) = read_xref_stream_data(r, strm, table, size)
    table = _tmp_2
    if err != nil {
        return (nil, Objptr {}, nil, fmt::errorf("malformed PDF: %v", err))
    }
    {
        let mutable prevoff = strm.hdr["Prev"]
        while prevoff != nil {
            let (off, mutable ok_1) = try_as<int64>(prevoff)
            if not ok_1 {
                return (nil, Objptr {}, nil, fmt::errorf("malformed PDF: xref Prev is not integer: %v", prevoff))
            }
            let b_1 = new_buffer(io::new_section_reader(r.f, off, r.end - off), off)
            let obj1_1 = b_1.read_object()
            let (obj_1, _tmp_3) = try_as<Objdef>(obj1_1)
            ok_1 = _tmp_3
            if not ok_1 {
                return (nil, Objptr {}, nil, fmt::errorf("malformed PDF: xref prev stream not found: %v", objfmt(obj1_1)))
            }
            let (prevstrm, _tmp_4) = try_as<Stream>(obj_1.obj)
            ok_1 = _tmp_4
            if not ok_1 {
                return (nil, Objptr {}, nil, fmt::errorf("malformed PDF: xref prev stream not found: %v", objfmt(obj_1)))
            }
            prevoff = prevstrm.hdr["Prev"]
            let prev = Value { r: r, ptr: Objptr {}, data: prevstrm }
            if prev.kind() != STREAM {
                return (nil, Objptr {}, nil, fmt::errorf("malformed PDF: xref prev stream is not stream: %v", prev))
            }
            if prev.key("Type").name() != "XRef" {
                return (nil, Objptr {}, nil, fmt::errorf("malformed PDF: xref prev stream does not have type XRef"))
            }
            let psize = prev.key("Size").int64()
            if psize > size {
                return (nil, Objptr {}, nil, fmt::errorf("malformed PDF: xref prev stream larger than last stream"))
            }
            {
                (table, err) = read_xref_stream_data(r, assert_as<Stream>(prev.data), table, psize)
                if err != nil {
                    return (nil, Objptr {}, nil, fmt::errorf("malformed PDF: reading xref prev stream: %v", err))
                }
            }
        }
    }
    return (table, strmptr, strm.hdr, nil)
}

function read_xref_stream_data(r: &Reader, strm: Stream, mutable table: [Xref], size: int64) -> ([Xref], Error) {
    let (mutable index, _) = try_as<Array>(strm.hdr["Index"])
    if index == nil {
        index = Array { (0 as int64), size }
    }
    if (index.length() % 2) != 0 {
        return (nil, fmt::errorf("invalid Index array %v", objfmt(index)))
    }
    let (ww, ok) = try_as<Array>(strm.hdr["W"])
    if not ok {
        return (nil, fmt::errorf("xref stream missing W array"))
    }
    let mutable w: [integer] = nil
    for x in ww {
        let (mutable i, ok_1) = try_as<int64>(x)
        if not ok_1 or (((i as integer) as int64) != i) {
            return (nil, fmt::errorf("invalid W array %v", objfmt(ww)))
        }
        w = w.appending((i as integer))
    }
    if w.length() < 3 {
        return (nil, fmt::errorf("invalid W array %v", objfmt(ww)))
    }
    let v = Value { r: r, ptr: Objptr {}, data: strm }
    let mutable wtotal = 0
    for wid in w {
        wtotal += wid
    }
    let buf = ([byte])::with_length(wtotal)
    let data = v.reader()
    while index.length() > 0 {
        let (start, ok1) = try_as<int64>(index[0])
        let (n, ok2) = try_as<int64>(index[1])
        if not ok1 or not ok2 {
            return (nil, fmt::errorf("malformed Index pair %v %v %T %T", objfmt(index[0]), objfmt(index[1]), index[0], index[1]))
        }
        index = index[2..]
        {
            let mutable i_1 = 0
            while i_1 < (n as integer) {
                let (_, err) = io::read_full(data, buf)
                if err != nil {
                    return (nil, fmt::errorf("error reading xref stream: %v", err))
                }
                let mutable v1 = decode_int(buf[0..<w[0]])
                if w[0] == 0 {
                    v1 = 1
                }
                let v2 = decode_int(buf[w[0]..<w[0] + w[1]])
                let v3 = decode_int(buf[w[0] + w[1]..<w[0] + w[1] + w[2]])
                let x_1 = (start as integer) + i_1
                while table.capacity() <= x_1 {
                    table = table[..<table.capacity()].appending(Xref {})
                }
                if table[x_1].ptr != (Objptr {}) {
                    i_1 += 1
                    continue
                }
                when v1 is {
                    0 => {
                        table[x_1] = Xref { ptr: Objptr { id: 0, gen: 65535 } }
                    }
                    1 => {
                        table[x_1] = Xref { ptr: Objptr { id: (x_1 as uint32), gen: (v3 as uint16) }, offset: (v2 as int64) }
                    }
                    2 => {
                        table[x_1] = Xref { ptr: Objptr { id: (x_1 as uint32), gen: 0 }, in_stream: true, stream: Objptr { id: (v2 as uint32), gen: 0 }, offset: (v3 as int64) }
                    }
                    _ => {
                        if debug_on {
                            fmt::printf("invalid xref stream type %d: %x\n", v1, buf)
                        }
                    }
                }
                i_1 += 1
            }
        }
    }
    return (table, nil)
}

function decode_int(b: [byte]) -> integer {
    let mutable x = 0
    for c in b {
        x = (x << 8) | (c as integer)
    }
    return x
}

function read_xref_table(r: &Reader, b: &Buffer) -> ([Xref], Objptr, Dict, Error) {
    let mutable table: [Xref] = nil
    let (_tmp, mutable err) = read_xref_table_data(b, table)
    table = _tmp
    if err != nil {
        return (nil, Objptr {}, nil, fmt::errorf("malformed PDF: %v", err))
    }
    let (trailer, mutable ok) = try_as<Dict>(b.read_object())
    if not ok {
        return (nil, Objptr {}, nil, fmt::errorf("malformed PDF: xref table not followed by trailer dictionary"))
    }
    {
        let mutable prevoff = trailer["Prev"]
        while prevoff != nil {
            let (off, mutable ok_1) = try_as<int64>(prevoff)
            if not ok_1 {
                return (nil, Objptr {}, nil, fmt::errorf("malformed PDF: xref Prev is not integer: %v", prevoff))
            }
            let b_1 = new_buffer(io::new_section_reader(r.f, off, r.end - off), off)
            let tok = b_1.read_token()
            if tok != ("xref" as Keyword) {
                return (nil, Objptr {}, nil, fmt::errorf("malformed PDF: xref Prev does not point to xref"))
            }
            (table, err) = read_xref_table_data(b_1, table)
            if err != nil {
                return (nil, Objptr {}, nil, fmt::errorf("malformed PDF: %v", err))
            }
            let (trailer_1, _tmp_1) = try_as<Dict>(b_1.read_object())
            ok_1 = _tmp_1
            if not ok_1 {
                return (nil, Objptr {}, nil, fmt::errorf("malformed PDF: xref Prev table not followed by trailer dictionary"))
            }
            prevoff = trailer_1["Prev"]
        }
    }
    let (size, _tmp_2) = try_as<int64>(trailer[("Size" as Name)])
    ok = _tmp_2
    if not ok {
        return (nil, Objptr {}, nil, fmt::errorf("malformed PDF: trailer missing /Size entry"))
    }
    if size < (table.length() as int64) {
        table = table[..<size]
    }
    return (table, Objptr {}, trailer, nil)
}

function read_xref_table_data(b: &Buffer, mutable table: [Xref]) -> ([Xref], Error) {
    loop {
        let tok = b.read_token()
        if tok == ("trailer" as Keyword) {
            break
        }
        let (start, ok1) = try_as<int64>(tok)
        let (n, ok2) = try_as<int64>(b.read_token())
        if not ok1 or not ok2 {
            return (nil, fmt::errorf("malformed xref table"))
        }
        {
            let mutable i = 0
            while i < (n as integer) {
                let (off, ok1_1) = try_as<int64>(b.read_token())
                let (gen, ok2_1) = try_as<int64>(b.read_token())
                let (alloc, ok3) = try_as<Keyword>(b.read_token())
                if not ok1_1 or not ok2_1 or not ok3 or ((alloc != ("f" as Keyword)) and (alloc != ("n" as Keyword))) {
                    return (nil, fmt::errorf("malformed xref table"))
                }
                let x = (start as integer) + i
                while table.capacity() <= x {
                    table = table[..<table.capacity()].appending(Xref {})
                }
                if table.length() <= x {
                    table = table[..<x + 1]
                }
                if (alloc == "n") and (table[x].offset == 0) {
                    table[x] = Xref { ptr: Objptr { id: (x as uint32), gen: (gen as uint16) }, offset: (off as int64) }
                }
                i += 1
            }
        }
    }
    return (table, nil)
}

function find_last_line(buf: [byte], s: string) -> integer {
    let bs = (s as [byte])
    let mutable max_1 = buf.length()
    loop {
        let i = bytes::last_index(buf[..<max_1], bs)
        if (i <= 0) or ((i + bs.length()) >= buf.length()) {
            return -1
        }
        if ((buf[i - 1] == '\n') or (buf[i - 1] == '\r')) and ((buf[i + bs.length()] == '\n') or (buf[i + bs.length()] == '\r')) {
            return i
        }
        max_1 = i
    }
}

// A Value is a single PDF value, such as an integer, dictionary, or array.
// The zero Value is a PDF null (Kind() == Null, IsNull() = true).
export struct Value {
    r: &Reader,
    ptr: Objptr,
    data: any,
}

// IsNull reports whether the value is a null. It is equivalent to Kind() == Null.
export function (v: Value).is_null() -> boolean {
    return v.data == nil
}

// A ValueKind specifies the kind of data underlying a Value.
export type ValueKind = integer

// The PDF value kinds.
export const NULL: ValueKind = 0
export const BOOL: ValueKind = 1
export const INTEGER: ValueKind = 2
export const REAL: ValueKind = 3
export const STRING: ValueKind = 4
export const NAME: ValueKind = 5
export const DICT: ValueKind = 6
export const ARRAY: ValueKind = 7
export const STREAM: ValueKind = 8

// Kind reports the kind of value underlying v.
export function (v: Value).kind() -> ValueKind {
    when v.data is {
        _ => {
            return NULL
        }
        boolean => {
            return BOOL
        }
        int64 => {
            return INTEGER
        }
        float => {
            return REAL
        }
        string => {
            return STRING
        }
        Name => {
            return NAME
        }
        Dict => {
            return DICT
        }
        Array => {
            return ARRAY
        }
        Stream => {
            return STREAM
        }
    }
}

// String returns a textual representation of the value v.
// Note that String is not the accessor for values with Kind() == String.
// To access such values, see RawString, Text, and TextFromUTF16.
export function (v: Value).string() -> string {
    return objfmt(v.data)
}

function objfmt(x: any) -> string {
    when x is {
        _ => {
            let x_1 = x
            return fmt::sprint(x_1)
        }
        string as x_1 => {
            if is_pdf_doc_encoded(x_1) {
                return strconv::quote(pdf_doc_decode(x_1))
            }
            if is_utf16(x_1) {
                return strconv::quote(utf16_decode(x_1[2..]))
            }
            return strconv::quote(x_1)
        }
        Name as x_1 => {
            return "/" + (x_1 as string)
        }
        Dict as x_1 => {
            let mutable keys: [string] = nil
            for k in x_1.keys() {
                keys = keys.appending((k as string))
            }
            sort::strings(keys)
            let buf: bytes::Buffer = bytes::Buffer {}
            buf.write_string("<<")
            for (i, k_1) in keys {
                let elem = x_1[(k_1 as Name)]
                if i > 0 {
                    buf.write_string(" ")
                }
                buf.write_string("/")
                buf.write_string(k_1)
                buf.write_string(" ")
                buf.write_string(objfmt(elem))
            }
            buf.write_string(">>")
            return buf.string()
        }
        Array as x_1 => {
            let buf_1: bytes::Buffer = bytes::Buffer {}
            buf_1.write_string("[")
            for (i_1, elem_1) in x_1 {
                if i_1 > 0 {
                    buf_1.write_string(" ")
                }
                buf_1.write_string(objfmt(elem_1))
            }
            buf_1.write_string("]")
            return buf_1.string()
        }
        Stream as x_1 => {
            return fmt::sprintf("%v@%d", objfmt(x_1.hdr), x_1.offset)
        }
        Objptr as x_1 => {
            return fmt::sprintf("%d %d R", x_1.id, x_1.gen)
        }
        Objdef as x_1 => {
            return fmt::sprintf("{%d %d obj}%v", x_1.ptr.id, x_1.ptr.gen, objfmt(x_1.obj))
        }
    }
}

// Bool returns v's boolean value.
// If v.Kind() != Bool, Bool returns false.
export function (v: Value).bool() -> boolean {
    let (x, ok) = try_as<boolean>(v.data)
    if not ok {
        return false
    }
    return x
}

// Int64 returns v's int64 value.
// If v.Kind() != Int64, Int64 returns 0.
export function (v: Value).int64() -> int64 {
    let (x, ok) = try_as<int64>(v.data)
    if not ok {
        return 0
    }
    return x
}

// Float64 returns v's float64 value, converting from integer if necessary.
// If v.Kind() != Float64 and v.Kind() != Int64, Float64 returns 0.
export function (v: Value).float64() -> float {
    let (x, ok) = try_as<float>(v.data)
    if not ok {
        let (x_1, ok_1) = try_as<int64>(v.data)
        if ok_1 {
            return (x_1 as float)
        }
        return 0
    }
    return x
}

// RawString returns v's string value.
// If v.Kind() != String, RawString returns the empty string.
export function (v: Value).raw_string() -> string {
    let (x, ok) = try_as<string>(v.data)
    if not ok {
        return ""
    }
    return x
}

// Text returns v's string value interpreted as a ``text string'' (defined in the PDF spec)
// and converted to UTF-8.
// If v.Kind() != String, Text returns the empty string.
export function (v: Value).text() -> string {
    let (x, ok) = try_as<string>(v.data)
    if not ok {
        return ""
    }
    if is_pdf_doc_encoded(x) {
        return pdf_doc_decode(x)
    }
    if is_utf16(x) {
        return utf16_decode(x[2..])
    }
    return x
}

// TextFromUTF16 returns v's string value interpreted as big-endian UTF-16
// and then converted to UTF-8.
// If v.Kind() != String or if the data is not valid UTF-16, TextFromUTF16 returns
// the empty string.
export function (v: Value).text_from_utf16() -> string {
    let (x, ok) = try_as<string>(v.data)
    if not ok {
        return ""
    }
    if (x.length() % 2) == 1 {
        return ""
    }
    if x == "" {
        return ""
    }
    return utf16_decode(x)
}

// Name returns v's name value.
// If v.Kind() != Name, Name returns the empty string.
// The returned name does not include the leading slash:
// if v corresponds to the name written using the syntax /Helvetica,
// Name() == "Helvetica".
export function (v: Value).name() -> string {
    let (x, ok) = try_as<Name>(v.data)
    if not ok {
        return ""
    }
    return (x as string)
}

// Key returns the value associated with the given name key in the dictionary v.
// Like the result of the Name method, the key should not include a leading slash.
// If v is a stream, Key applies to the stream's header dictionary.
// If v.Kind() != Dict and v.Kind() != Stream, Key returns a null Value.
export function (v: Value).key(key: string) -> Value {
    let (mutable x, ok) = try_as<Dict>(v.data)
    if not ok {
        let (strm, ok_1) = try_as<Stream>(v.data)
        if not ok_1 {
            return Value {}
        }
        x = strm.hdr
    }
    return v.r.resolve(v.ptr, x[(key as Name)])
}

// Keys returns a sorted list of the keys in the dictionary v.
// If v is a stream, Keys applies to the stream's header dictionary.
// If v.Kind() != Dict and v.Kind() != Stream, Keys returns nil.
export function (v: Value).keys() -> [string] {
    let (mutable x, ok) = try_as<Dict>(v.data)
    if not ok {
        let (strm, ok_1) = try_as<Stream>(v.data)
        if not ok_1 {
            return nil
        }
        x = strm.hdr
    }
    let mutable keys = ([string])::with_length(0)
    for k in x.keys() {
        keys = keys.appending((k as string))
    }
    sort::strings(keys)
    return keys
}

// Index returns the i'th element in the array v.
// If v.Kind() != Array or if i is outside the array bounds,
// Index returns a null Value.
export function (v: Value).index(i: integer) -> Value {
    let (x, ok) = try_as<Array>(v.data)
    if not ok or (i < 0) or (i >= x.length()) {
        return Value {}
    }
    return v.r.resolve(v.ptr, x[i])
}

// Len returns the length of the array v.
// If v.Kind() != Array, Len returns 0.
export function (v: Value).len() -> integer {
    let (x, ok) = try_as<Array>(v.data)
    if not ok {
        return 0
    }
    return x.length()
}

function (r: &Reader).resolve(mutable parent: Objptr, mutable x: any) -> Value {
    {
        let (ptr, ok) = try_as<Objptr>(x)
        if ok {
            if ptr.id >= (r.xref.length() as uint32) {
                return Value {}
            }
            let xref = r.xref[ptr.id]
            if (xref.ptr != ptr) or (not xref.in_stream and (xref.offset == 0)) {
                return Value {}
            }
            let mutable obj: Object = nil
            if xref.in_stream {
                let mutable strm = r.resolve(parent, xref.stream)
                label 'search:
                loop {
                    if strm.kind() != STREAM {
                        panic("not a stream")
                    }
                    if strm.key("Type").name() != "ObjStm" {
                        panic("not an object stream")
                    }
                    let n = (strm.key("N").int64() as integer)
                    let first = strm.key("First").int64()
                    if first == 0 {
                        panic("missing First")
                    }
                    let mutable b = new_buffer(strm.reader(), 0)
                    b.allow_eof = true
                    {
                        let mutable i = 0
                        while i < n {
                            let (id, _) = try_as<int64>(b.read_token())
                            let (off, _) = try_as<int64>(b.read_token())
                            if (id as uint32) == ptr.id {
                                b.seek_forward(first + off)
                                x = b.read_object()
                                break 'search
                            }
                            i += 1
                        }
                    }
                    let ext = strm.key("Extends")
                    if ext.kind() != STREAM {
                        panic("cannot find object in stream")
                    }
                    strm = ext
                }
            } else {
                let mutable b_1 = new_buffer(io::new_section_reader(r.f, xref.offset, r.end - xref.offset), xref.offset)
                b_1.key = r.key
                b_1.use_aes = r.use_aes
                obj = b_1.read_object()
                let (def, ok_1) = try_as<Objdef>(obj)
                if not ok_1 {
                    panic(fmt::errorf("loading %v: found %T instead of objdef", ptr, obj))
                }
                if def.ptr != ptr {
                    panic(fmt::errorf("loading %v: found %v", ptr, def.ptr))
                }
                x = def.obj
            }
            parent = ptr
        }
    }
    when x is {
        nil | boolean | int64 | float | Name | Dict | Array | Stream as x_1 => {
            return Value { r: r, ptr: parent, data: x_1 }
        }
        string as x_1 => {
            return Value { r: r, ptr: parent, data: x_1 }
        }
        _ => {
            let mutable x_1 = x
            panic(fmt::errorf("unexpected value type %T in resolve", x_1))
        }
    }
}

struct ErrorReadCloser {
    err: Error,
}

export function (e: &ErrorReadCloser).read(_: [byte]) -> (integer, Error) {
    return (0, e.err)
}

export function (e: &ErrorReadCloser).close() -> Error {
    return e.err
}

// Reader returns the data contained in the stream v.
// If v.Kind() != Stream, Reader returns a ReadCloser that
// responds to all reads with a ``stream not present'' error.
export function (v: Value).reader() -> io::ReadCloser {
    let (x, ok) = try_as<Stream>(v.data)
    if not ok {
        return &ErrorReadCloser { err: fmt::errorf("stream not present") }
    }
    let mutable rd: io::Reader = nil
    rd = io::new_section_reader(v.r.f, x.offset, v.key("Length").int64())
    if v.r.key != nil {
        rd = decrypt_stream(v.r.key, v.r.use_aes, x.ptr, rd)
    }
    let filter = v.key("Filter")
    let param = v.key("DecodeParms")
    when filter.kind() is {
        _ => {
            panic(fmt::errorf("unsupported filter %v", filter))
        }
        NULL => {
        }
        NAME => {
            rd = apply_filter(rd, filter.name(), param)
        }
        ARRAY => {
            {
                let mutable i = 0
                while i < filter.len() {
                    rd = apply_filter(rd, filter.index(i).name(), param.index(i))
                    i += 1
                }
            }
        }
    }
    return ioutil::nop_closer(rd)
}

function apply_filter(rd: io::Reader, name: string, param: Value) -> io::Reader {
    when name is {
        _ => {
            panic("unknown filter " + name)
        }
        "FlateDecode" => {
            let (zr, err) = zlib::new_reader(rd)
            if err != nil {
                panic(err)
            }
            let pred = param.key("Predictor")
            if pred.kind() == NULL {
                return zr
            }
            let columns = param.key("Columns").int64()
            when pred.int64() is {
                _ => {
                    if debug_on {
                        fmt::println("unknown predictor", pred)
                    }
                    panic("pred")
                }
                12 => {
                    return &PngUpReader { r: zr, hist: ([byte])::with_length(1 + columns), tmp: ([byte])::with_length(1 + columns) }
                }
            }
        }
        "ASCII85Decode" => {
            let clean_ascii85 = new_alpha_reader(rd)
            let decoder = ascii85::new_decoder(clean_ascii85)
            when param.keys() is {
                _ => {
                    if debug_on {
                        fmt::println("param=", param)
                    }
                    panic("not expected DecodeParms for ascii85")
                }
                nil => {
                    return decoder
                }
            }
        }
    }
}

struct PngUpReader {
    r: io::Reader,
    hist: [byte],
    tmp: [byte],
    pend: [byte],
}

export function (mutable r: &PngUpReader).read(mutable b: [byte]) -> (integer, Error) {
    let mutable n = 0
    while b.length() > 0 {
        if r.pend.length() > 0 {
            let m = b.copy_from(r.pend)
            n += m
            b = b[m..]
            r.pend = r.pend[m..]
            continue
        }
        let (_, err) = io::read_full(r.r, r.tmp)
        if err != nil {
            return (n, err)
        }
        if r.tmp[0] != 2 {
            return (n, fmt::errorf("malformed PNG-Up encoding"))
        }
        for (i, b_1) in r.tmp {
            r.hist[i] += b_1
        }
        r.pend = r.hist[1..]
    }
    return (n, nil)
}

let password_pad = ([byte]) { 0x28, 0xBF, 0x4E, 0x5E, 0x4E, 0x75, 0x8A, 0x41, 0x64, 0x00, 0x4E, 0x56, 0xFF, 0xFA, 0x01, 0x08, 0x2E, 0x2E, 0x00, 0xB6, 0xD0, 0x68, 0x3E, 0x80, 0x2F, 0x0C, 0xA9, 0xFE, 0x64, 0x53, 0x69, 0x7A }

function (mutable r: &Reader).init_encrypt(password: string) -> Error {
    let (encrypt, _) = try_as<Dict>(r.resolve(Objptr {}, r.trailer_field["Encrypt"]).data)
    if encrypt["Filter"] != ("Standard" as Name) {
        return fmt::errorf("unsupported PDF: encryption filter %v", objfmt(encrypt["Filter"]))
    }
    let (mutable n, _) = try_as<int64>(encrypt["Length"])
    if n == 0 {
        n = 40
    }
    if ((n % 8) != 0) or (n > 128) or (n < 40) {
        return fmt::errorf("malformed PDF: %d-bit encryption key", n)
    }
    let (v, _) = try_as<int64>(encrypt["V"])
    if (v != 1) and (v != 2) and ((v != 4) or not okay_v4(encrypt)) {
        return fmt::errorf("unsupported PDF: encryption version V=%d; %v", v, objfmt(encrypt))
    }
    let (ids, mutable ok) = try_as<Array>(r.trailer_field["ID"])
    if not ok or (ids.length() < 1) {
        return fmt::errorf("malformed PDF: missing ID in trailer")
    }
    let (idstr, _tmp) = try_as<string>(ids[0])
    ok = _tmp
    if not ok {
        return fmt::errorf("malformed PDF: missing ID in trailer")
    }
    let id = (idstr as [byte])
    let (r_1, _) = try_as<int64>(encrypt["R"])
    if r_1 < 2 {
        return fmt::errorf("malformed PDF: encryption revision R=%d", r_1)
    }
    if r_1 > 4 {
        return fmt::errorf("unsupported PDF: encryption revision R=%d", r_1)
    }
    let (o, _) = try_as<string>(encrypt["O"])
    let (u, _) = try_as<string>(encrypt["U"])
    if (o.length() != 32) or (u.length() != 32) {
        return fmt::errorf("malformed PDF: missing O= or U= encryption parameters")
    }
    let (p, _) = try_as<int64>(encrypt["P"])
    let p_1 = (p as uint32)
    let pw = (password as [byte])
    let h = md5::new()
    if pw.length() >= 32 {
        h.write(pw[..<32])
    } else {
        h.write(pw)
        h.write(password_pad[..<32 - pw.length()])
    }
    h.write((o as [byte]))
    h.write(([byte]) { (p_1 as byte), ((p_1 >> 8) as byte), ((p_1 >> 16) as byte), ((p_1 >> 24) as byte) })
    h.write((id as [byte]))
    let mutable key = h.sum(nil)
    if r_1 >= 3 {
        {
            let mutable i = 0
            while i < 50 {
                h.reset()
                h.write(key[..<n / 8])
                key = h.sum(key[..<0])
                i += 1
            }
        }
        key = key[..<n / 8]
    } else {
        key = key[..<40 / 8]
    }
    let (mutable c, err) = rc4::new_cipher(key)
    if err != nil {
        return fmt::errorf("malformed PDF: invalid RC4 key: %v", err)
    }
    let mutable u_1: [byte] = nil
    if r_1 == 2 {
        u_1 = ([byte])::with_length(32)
        u_1.copy_from(password_pad)
        c.xor_key_stream(u_1, u_1)
    } else {
        h.reset()
        h.write(password_pad)
        h.write((id as [byte]))
        u_1 = h.sum(nil)
        c.xor_key_stream(u_1, u_1)
        {
            let mutable i_1 = 1
            while i_1 <= 19 {
                let mutable key1 = ([byte])::with_length(key.length())
                key1.copy_from(key)
                for j in 0..<key1.length() {
                    key1[j] ^= (i_1 as byte)
                }
                (c, _) = rc4::new_cipher(key1)
                c.xor_key_stream(u_1, u_1)
                i_1 += 1
            }
        }
    }
    if not bytes::has_prefix((u as [byte]), u_1) {
        return err_invalid_password
    }
    r.key = key
    r.use_aes = v == 4
    return nil
}

export let err_invalid_password = fmt::errorf("encrypted PDF: invalid password")

function okay_v4(encrypt: Dict) -> boolean {
    let (cf, mutable ok) = try_as<Dict>(encrypt["CF"])
    if not ok {
        return false
    }
    let (stmf, _tmp) = try_as<Name>(encrypt["StmF"])
    ok = _tmp
    if not ok {
        return false
    }
    let (strf, _tmp_1) = try_as<Name>(encrypt["StrF"])
    ok = _tmp_1
    if not ok {
        return false
    }
    if stmf != strf {
        return false
    }
    let (cfparam, _tmp_2) = try_as<Dict>(cf[stmf])
    ok = _tmp_2
    if (cfparam["AuthEvent"] != nil) and (cfparam["AuthEvent"] != ("DocOpen" as Name)) {
        return false
    }
    if (cfparam["Length"] != nil) and (cfparam["Length"] != (16 as int64)) {
        return false
    }
    if cfparam["CFM"] != ("AESV2" as Name) {
        return false
    }
    return true
}

function crypt_key(key: [byte], use_aes: boolean, ptr: Objptr) -> [byte] {
    let h = md5::new()
    h.write(key)
    h.write(([byte]) { (ptr.id as byte), ((ptr.id >> 8) as byte), ((ptr.id >> 16) as byte), (ptr.gen as byte), ((ptr.gen >> 8) as byte) })
    if use_aes {
        h.write(("sAlT" as [byte]))
    }
    return h.sum(nil)
}

function decrypt_string(mutable key: [byte], use_aes: boolean, ptr: Objptr, mutable x: string) -> string {
    key = crypt_key(key, use_aes, ptr)
    if use_aes {
        let mutable s = (x as [byte])
        if s.length() < aes::BLOCK_SIZE {
            panic("Encrypted text shorter that AES block size")
        }
        let (block, _) = aes::new_cipher(key)
        let iv = s[..<aes::BLOCK_SIZE]
        s = s[aes::BLOCK_SIZE..]
        let stream = cipher::new_cbc_decrypter(block, iv)
        stream.crypt_blocks(s, s)
        x = (s as string)
    } else {
        let (c, _) = rc4::new_cipher(key)
        let data = (x as [byte])
        c.xor_key_stream(data, data)
        x = (data as string)
    }
    return x
}

function decrypt_stream(mutable key: [byte], use_aes: boolean, ptr: Objptr, mutable rd: io::Reader) -> io::Reader {
    key = crypt_key(key, use_aes, ptr)
    if use_aes {
        let (cb, err) = aes::new_cipher(key)
        if err != nil {
            panic("AES: " + err.error())
        }
        let iv = ([byte])::with_length(16)
        io::read_full(rd, iv)
        let cbc = cipher::new_cbc_decrypter(cb, iv)
        rd = &CbcReader { cbc: cbc, rd: rd, buf: ([byte])::with_length(16) }
    } else {
        let (c, _) = rc4::new_cipher(key)
        rd = (function() -> &cipher::StreamReader { let mutable v = cipher::StreamReader { s: c, r: rd }; return &v })()
    }
    return rd
}

struct CbcReader {
    cbc: cipher::BlockMode,
    rd: io::Reader,
    buf: [byte],
    pend: [byte],
}

export function (mutable r: &CbcReader).read(b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    _ = n
    let mutable err: Error = nil
    _ = err
    if r.pend.length() == 0 {
        (_, err) = io::read_full(r.rd, r.buf)
        if err != nil {
            return (0, err)
        }
        r.cbc.crypt_blocks(r.buf, r.buf)
        r.pend = r.buf
    }
    n = b.copy_from(r.pend)
    r.pend = r.pend[n..]
    return (n, nil)
}
