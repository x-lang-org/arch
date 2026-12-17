// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module xeddata

import errors
import fmt
import io
import iter
import regexp
import strings

// Reader reads enc/dec-instruction objects from XED datafile.
export struct Reader {
    r: io::Reader,
    next: () -> (&Object, Error, boolean),
    stop: () -> unit,
    err: Error,
}

// NewReader returns a new Reader that reads from r.
export function new_reader(r: io::Reader) -> &Reader {
    return &Reader { r: r }
}

// Read reads single XED instruction object from
// the stream backed by reader.
//
// If there is no data left to be read,
// returned error is io.EOF.
export function (mutable r: &Reader).read() -> (&Object, Error) {
    if r.err != nil {
        return (nil, r.err)
    }
    if r.next == nil {
        (r.next, r.stop) = iter::pull2(read_objects(r.r))
    }
    let (obj, mutable err, end) = r.next()
    if end {
        err = io::eof
    }
    if err != nil {
        r.stop()
        (r.err, r.next, r.stop) = (err, nil, nil)
        return (nil, err)
    }
    return (obj, nil)
}

// ReadAll reads all the remaining objects from r.
// A successful call returns err == nil, not err == io.EOF,
// just like csv.Reader.ReadAll().
export function (r: &Reader).read_all() -> ([&Object], Error) {
    let mutable objects: [&Object] = nil
    for (obj, err) in read_objects(r.r) {
        if err != nil {
            return (objects, err)
        }
        objects = objects.appending(obj)
    }
    return (objects, nil)
}

// readObjects yields all of the objects from r.
function read_objects(r: io::Reader) -> iter::Seq2<&Object, Error> {
    let iter_lines = read_lines(r)
    return function(yield: (&Object, Error) -> boolean) {
        let mutable block_pos: Pos = Pos {}
        let mutable block: [string] = nil
        let mutable line_pos: [Pos] = nil
        let mutable in_block = false
        for (line, err) in iter_lines {
            if err != nil {
                yield(nil, err)
                return
            }
            if not in_block {
                in_block = line.data[0] == '{'
                block_pos = line.Pos
            } else if line.data[0] == '}' {
                in_block = false
                let (obj, err_1) = parse_object_lines(block_pos, block, line_pos)
                if not yield(obj, err_1) {
                    return
                }
                (block, line_pos) = (block[..<0], line_pos[..<0])
            } else {
                block = block.appending((line.data as string))
                line_pos = line_pos.appending(line.Pos)
            }
        }
        if in_block {
            yield(nil, errors::new("no matching '}' found"))
        }
    }
}

// instLineRE matches valid XED object/inst line.
// It expects lines that are joined by '\' to be concatenated.
//
// The format can be described as:
//
//	unquoted field name "[A-Z_]+" (captured)
//	field value delimiter ":"
//	field value string (captured)
let inst_line_re = regexp::must_compile("^([A-Z_]+)\\s*:\\s*(.*)")

// parseLines turns collected object lines into Object.
function parse_object_lines(block_pos: Pos, lines: [string], line_pos: [Pos]) -> (&Object, Error) {
    let mutable o = &Object {}
    o.pos = block_pos
    let mutable operands: [string] = nil
    let mutable iforms: [string] = nil
    let mutable patterns: [string] = nil
    let mutable poses: [Pos] = nil
    for (i, l) in lines {
        l = strings::trim_left(l, " ")
        if l[0] == '#' {
            continue
        }
        let m = inst_line_re.find_string_submatch(l)
        if m.length() == 0 {
            return (nil, fmt::errorf("malformed line: %s", l))
        }
        let (key, mutable val) = (m[1], m[2])
        val = strings::trim_space(val)
        when key is {
            "ICLASS" => {
                o.iclass = val
            }
            "DISASM" => {
                o.disasm = val
            }
            "DISASM_INTEL" => {
                o.disasm_intel = val
            }
            "DISASM_ATTSV" => {
                o.disasm_attsv = val
            }
            "ATTRIBUTES" => {
                o.attributes = val
            }
            "UNAME" => {
                o.uname = val
            }
            "CPL" => {
                o.cpl = val
            }
            "CATEGORY" => {
                o.category = val
            }
            "EXTENSION" => {
                o.extension = val
            }
            "EXCEPTIONS" => {
                o.exceptions = val
            }
            "ISA_SET" => {
                o.isa_set = val
            }
            "FLAGS" => {
                o.flags = val
            }
            "COMMENT" => {
                o.comment = val
            }
            "VERSION" => {
                o.version = val
            }
            "REAL_OPCODE" => {
                o.real_opcode = val
            }
            "OPERANDS" => {
                operands = operands.appending(val)
            }
            "PATTERN" => {
                patterns = patterns.appending(val)
                poses = poses.appending(line_pos[i])
            }
            "IFORM" => {
                iforms = iforms.appending(val)
            }
            _ => {
                return (nil, fmt::errorf("unknown key token: %s", key))
            }
        }
    }
    if operands.length() != patterns.length() {
        return (nil, fmt::errorf("%s: OPERANDS and PATTERN lines mismatch", o.opcode()))
    }
    let mutable insts = ([&Inst])::with_length(operands.length())
    for i_1 in 0..<operands.length() {
        insts[i_1] = &Inst { Object: o, index: i_1, pattern: patterns[i_1], pos: poses[i_1], operands: operands[i_1] }
        if i_1 < iforms.length() {
            insts[i_1].iform = iforms[i_1]
        }
    }
    o.insts = insts
    return (o, nil)
}
