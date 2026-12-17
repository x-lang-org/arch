// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module pdf

import fmt
import io

// A Stack represents a stack of values.
export struct Stack {
    stack: [Value],
}

export function (stk: &Stack).len() -> integer {
    return stk.stack.length()
}

export function (mutable stk: &Stack).push(v: Value) {
    stk.stack = stk.stack.appending(v)
}

export function (mutable stk: &Stack).pop() -> Value {
    let n = stk.stack.length()
    if n == 0 {
        return Value {}
    }
    let v = stk.stack[n - 1]
    stk.stack[n - 1] = Value {}
    stk.stack = stk.stack[..<n - 1]
    return v
}

function new_dict() -> Value {
    return Value { r: nil, ptr: Objptr {}, data: make(Dict) }
}

// Interpret interprets the content in a stream as a basic PostScript program,
// pushing values onto a stack and then calling the do function to execute
// operators. The do function may push or pop values from the stack as needed
// to implement op.
//
// Interpret handles the operators "dict", "currentdict", "begin", "end", "def", and "pop" itself.
//
// Interpret is not a full-blown PostScript interpreter. Its job is to handle the
// very limited PostScript found in certain supporting file formats embedded
// in PDF files, such as cmap files that describe the mapping from font code
// points to Unicode code points.
//
// A stream can also be represented by an array of streams that has to be handled as a single stream
// In the case of a simple stream read only once, otherwise get the length of the stream to handle it properly
//
// There is no support for executable blocks, among other limitations.
export function interpret(strm: Value, do: (stk: &Stack, op: string) -> unit) {
    let stk: Stack = Stack {}
    let mutable dicts: [Dict] = nil
    let mutable s = strm
    let mutable strmlen = 1
    if strm.kind() == ARRAY {
        strmlen = strm.len()
    }
    {
        let mutable i = 0
        while i < strmlen {
            if strm.kind() == ARRAY {
                s = strm.index(i)
            }
            let rd = s.reader()
            let mutable b = new_buffer(rd, 0)
            b.allow_eof = true
            b.allow_objptr = false
            b.allow_stream = false
            label 'reading:
            loop {
                let tok = b.read_token()
                if tok == io::eof {
                    break
                }
                {
                    let (kw, ok) = try_as<Keyword>(tok)
                    if ok {
                        when kw is {
                            "null" | "[" | "]" | "<<" | ">>" => {
                                break
                            }
                            _ => {
                                {
                                    let mutable i_1 = dicts.length() - 1
                                    while i_1 >= 0 {
                                        {
                                            let (v, ok_1) = dicts[i_1][(kw as Name)]
                                            if ok_1 {
                                                stk.push(Value { r: nil, ptr: Objptr {}, data: v })
                                                continue 'reading
                                            }
                                        }
                                        i_1 -= 1
                                    }
                                }
                                do(&stk, (kw as string))
                                continue
                            }
                            "dict" => {
                                stk.pop()
                                stk.push(Value { r: nil, ptr: Objptr {}, data: make(Dict) })
                                continue
                            }
                            "currentdict" => {
                                if dicts.length() == 0 {
                                    panic("no current dictionary")
                                }
                                stk.push(Value { r: nil, ptr: Objptr {}, data: dicts[dicts.length() - 1] })
                                continue
                            }
                            "begin" => {
                                let d = stk.pop()
                                if d.kind() != DICT {
                                    panic("cannot begin non-dict")
                                }
                                dicts = dicts.appending(assert_as<Dict>(d.data))
                                continue
                            }
                            "end" => {
                                if dicts.length() <= 0 {
                                    panic("mismatched begin/end")
                                }
                                dicts = dicts[..<dicts.length() - 1]
                                continue
                            }
                            "def" => {
                                if dicts.length() <= 0 {
                                    panic("def without open dict")
                                }
                                let val = stk.pop()
                                let (key, ok_2) = try_as<Name>(stk.pop().data)
                                if not ok_2 {
                                    continue
                                }
                                dicts[dicts.length() - 1][key] = val.data
                                continue
                            }
                            "pop" => {
                                stk.pop()
                                continue
                            }
                        }
                    }
                }
                b.unread_token(tok)
                let obj = b.read_object()
                stk.push(Value { r: nil, ptr: Objptr {}, data: obj })
            }
            i += 1
        }
    }
}

struct SeqReader {
    rd: io::Reader,
    offset: int64,
}

export function (mutable r: &SeqReader).read_at(buf: [byte], offset: int64) -> (integer, Error) {
    if offset != r.offset {
        return (0, fmt::errorf("non-sequential read of stream"))
    }
    let (n, err) = io::read_full(r.rd, buf)
    r.offset += (n as int64)
    return (n, err)
}
