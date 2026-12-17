// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module xeddata

import bufio
import bytes
import fmt
import io
import iter
import path.filepath
import strings

struct LineInfo {
    export Pos,
    data: [byte],
}

export struct Pos {
    export path: string `json:"Path"`,
    export line: integer `json:"Line"`,
}

export function (p: Pos).string() -> string {
    if p.line == 0 {
        if p.path == "" {
            return "?:?"
        }
        return p.path
    } else if p.path == "" {
        return fmt::sprintf("?:%d", p.line)
    }
    return fmt::sprintf("%s:%d", p.path, p.line)
}

export function (p: Pos).short_string() -> string {
    let mutable p2 = p
    p2.path = filepath::base(p.path)
    return p2.string()
}

// readLines yields lines from r, with continuation lines folded, comments and
// trailing whitespace removed, and blank lines omitted.
//
// The returned lineInfo.data buffer may be reused between yields.
//
// If r has a Name() string method, this is used to populate lineInfo.Path.
function read_lines(r: io::Reader) -> iter::Seq2<LineInfo, Error> {
    interface Named {
        function name() -> string
    }
    let mutable path = ""
    {
        let (f, ok) = try_as<Named>(r)
        if ok {
            path = f.name()
        }
    }
    let s = bufio::new_scanner(r)
    return function(yield: (LineInfo, Error) -> boolean) {
        let mutable info: LineInfo = LineInfo {}
        info.path = path
        let mutable line_buf: [byte] = nil
        while s.scan() {
            info.line += 1
            line_buf = line_buf.extend(s.bytes())
            if (line_buf.length() > 0) and (line_buf[line_buf.length() - 1] == '\\') {
                line_buf = line_buf[..<line_buf.length() - 1]
                continue
            }
            {
                let i = strings::index_byte((line_buf as string), '#')
                if i >= 0 {
                    line_buf = line_buf[..<i]
                }
            }
            line_buf = bytes::trim_right(line_buf, " \t")
            if line_buf.length() == 0 {
                continue
            }
            info.data = line_buf
            if not yield(info, nil) {
                return
            }
            line_buf = line_buf[..<0]
        }
        {
            let err = s.err()
            if err != nil {
                yield(LineInfo {}, err)
                return
            }
        }
        if line_buf.length() > 0 {
            yield(LineInfo {}, fmt::errorf("continuation line at EOF"))
        }
    }
}
