// Copyright 2017 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module x86csv

import encoding.csv
import io

// A Reader reads entries from an "x86.csv" file.
export struct Reader {
    csv: &csv::Reader,
}

// NewReader returns a Reader reading from r, which should
// be of the content of the "x86.csv" (format version=0.2).
export function new_reader(r: io::Reader) -> &Reader {
    let mutable rcsv = csv::new_reader(r)
    rcsv.comment = '#'
    return &Reader { csv: rcsv }
}

// ReadAll reads all remaining rows from r.
//
// If error has occurred, still returns all rows
// that have been read during method execution.
//
// A successful call returns err == nil, not err == io.EOF.
// Because ReadAll is defined to read until EOF,
// it does not treat end of file as an error to be reported.
export function (r: &Reader).read_all() -> ([&Inst], Error) {
    let mutable err: Error = nil
    let mutable insts: [&Inst] = nil
    {
        let (mutable inst, mutable err_1) = r.read()
        while err_1 == nil {
            insts = insts.appending(inst)
            (inst, err_1) = r.read()
        }
    }
    if err == io::eof {
        return (insts, nil)
    }
    return (insts, err)
}

// Read reads and returns the next Row from the "x86.csv" file.
// If there is no data left to be read, Read returns {nil, io.EOF}.
export function (r: &Reader).read() -> (&Inst, Error) {
    let (cols, err) = r.csv.read()
    if err != nil {
        return (nil, err)
    }
    let inst = &Inst { intel: cols[0], go: cols[1], gnu: cols[2], encoding: cols[3], mode32: cols[4], mode64: cols[5], cpuid: cols[6], tags: cols[7], action: cols[8], multisize: cols[9], data_size: cols[10] }
    return (inst, nil)
}
