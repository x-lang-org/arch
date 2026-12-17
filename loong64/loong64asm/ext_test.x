// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Support for testing against external disassembler program.

module loong64asm

import bufio
import bytes
import encoding.hex
import flag
import fmt
import io
import io.ioutil
import log
import math.rand
import os
import os.exec
import path.filepath
import strings
import testing
import time

let dump_test = flag::bool_val("dump", false, "dump all encodings")
let mismatch = flag::bool_val("mismatch", false, "log allowed mismatches")
let keep = flag::bool_val("keep", false, "keep object files around")
let debug = false

// An ExtInst represents a single decoded instruction parsed
// from an external disassembler's output.
export struct ExtInst {
    addr: uint64,
    enc: [byte; 4],
    nenc: integer,
    text: string,
}

export function (r: ExtInst).string() -> string {
    return fmt::sprintf("%#x: % x: %s", r.addr, r.enc, r.text)
}

// An ExtDis is a connection between an external disassembler and a test.
export struct ExtDis {
    export dec: Channel<ExtInst> `json:"Dec"`,
    export file: &os::File `json:"File"`,
    export size: integer `json:"Size"`,
    export cmd: &exec::Cmd `json:"Cmd"`,
}

// Run runs the given command - the external disassembler - and returns
// a buffered reader of its standard output.
export function (mutable ext: &ExtDis).run(cmd: [string]...) -> (&bufio::Reader, Error) {
    if *keep {
        log::printf("%s\n", strings::join(cmd, " "))
    }
    ext.cmd = exec::command(cmd[0], cmd[1..]...)
    let (out, err) = ext.cmd.stdout_pipe()
    if err != nil {
        return (nil, fmt::errorf("stdoutpipe: %v", err))
    }
    {
        let err_1 = ext.cmd.start()
        if err_1 != nil {
            return (nil, fmt::errorf("exec: %v", err_1))
        }
    }
    let b = bufio::new_reader_size(out, 1 << 20)
    return (b, nil)
}

// Wait waits for the command started with Run to exit.
export function (ext: &ExtDis).wait() -> Error {
    return ext.cmd.wait()
}

// testExtDis tests a set of byte sequences against an external disassembler.
// The disassembler is expected to produce the given syntax and run
// in the given architecture mode (16, 32, or 64-bit).
// The extdis function must start the external disassembler
// and then parse its output, sending the parsed instructions on ext.Dec.
// The generate function calls its argument f once for each byte sequence
// to be tested. The generate function itself will be called twice, and it must
// make the same sequence of calls to f each time.
// When a disassembly does not match the internal decoding,
// allowedMismatch determines whether this mismatch should be
// allowed, or else considered an error.
function test_ext_dis(t: &testing::T, syntax: string, extdis: (ext: &ExtDis) -> Error, generate: (f: ([byte]) -> unit) -> unit, allowed_mismatch: (text: string, inst: &Inst, dec: ExtInst) -> boolean) {
    let start = time::now()
    let mutable ext = &ExtDis { dec: Channel<ExtInst>::new() }
    let mutable errc = Channel<Error>::new()
    let (file, f, size, err) = write_inst(generate)
    if err != nil {
        t.fatal(err)
    }
    ext.size = size
    ext.file = f
    defer function() {
        f.close()
        if not *keep {
            os::remove(file)
        }
    }()
    let mutable total_tests = 0
    let mutable total_skips = 0
    let mutable total_errors = 0
    let mutable errors = ([string])::with_capacity(100)
    concurrently { function() {
        let err_1 = extdis(ext)
        if err_1 != nil {
            close(ext.dec)
        }
        errc.send(err_1)
    }() }
    generate(function(enc: [byte]) {
        let (dec, ok) = ext.dec.receive()
        if not ok {
            t.errorf("decoding stream ended early")
            return
        }
        let (inst, text) = disasm(syntax, pad(enc))
        total_tests += 1
        if *dump_test {
            fmt::printf("%x -> %s [%d]\n", enc[..<enc.length()], dec.text, dec.nenc)
        }
        if (text != dec.text) and not strings::contains(dec.text, "unknown") and (syntax == "gnu") {
            let mutable suffix = ""
            if allowed_mismatch(text, &inst, dec) {
                total_skips += 1
                if not *mismatch {
                    return
                }
                suffix += " (allowed mismatch)"
            }
            total_errors += 1
            let cmp = fmt::sprintf("decode(%x) = %q, %d, want %q, %d%s\n", enc, text, enc.length(), dec.text, dec.nenc, suffix)
            if errors.length() >= errors.capacity() {
                let j = rand::intn(total_errors)
                if j >= errors.capacity() {
                    return
                }
                errors = errors[..<j].extend(errors[j + 1..])
            }
            errors = errors.appending(cmp)
        }
    })
    if *mismatch {
        total_errors -= total_skips
    }
    fmt::printf("totalTest: %d total skip: %d total error: %d\n", total_tests, total_skips, total_errors)
    for b in errors {
        t.log(b)
    }
    if total_errors > 0 {
        t.fail()
    }
    t.logf("%d test cases, %d expected mismatches, %d failures; %.0f cases/second", total_tests, total_skips, total_errors, (total_tests as float) / time::since(start).seconds())
    t.logf("decoder coverage: %.1f%%;\n", decode_coverage())
}

// Start address of text.
const START = 0x8000

// writeInst writes the generated byte sequences to a new file
// starting at offset start. That file is intended to be the input to
// the external disassembler.
function write_inst(generate: (([byte]) -> unit) -> unit) -> (string, &os::File, integer, Error) {
    let mutable file: string = ""
    let mutable f: &os::File = nil
    let mutable size: integer = 0
    let mutable err: Error = nil
    function() {
        (f, err) = ioutil::temp_file("", "loong64asm")
        if err != nil {
            return
        }
        file = f.name()
        f.seek(START, io::SEEK_START)
        let w = bufio::new_writer(f)
        defer w.flush()
        size = 0
        generate(function(x: [byte]) {
            if debug {
                fmt::printf("%#x: %x%x\n", START + size, x, zeros[x.length()..])
            }
            w.write(x)
            w.write(zeros[x.length()..])
            size += zeros.length()
        })
        (file, f, size, err) = (file, f, size, nil)
        return
    }()
    return (file, f, size, err)
}

let zeros = ([byte]) { 0, 0, 0, 0 }

// pad pads the code sequence with pops.
function pad(mutable enc: [byte]) -> [byte] {
    if enc.length() < 4 {
        enc = enc[..<enc.length()].with_max_capacity(enc.length()).extend(zeros[..<4 - enc.length()])
    }
    return enc
}

// disasm returns the decoded instruction and text
// for the given source bytes, using the given syntax and mode.
function disasm(syntax: string, src: [byte]) -> (Inst, string) {
    let mutable inst: Inst = Inst {}
    _ = inst
    let mutable text: string = ""
    _ = text
    let mutable err: Error = nil
    (inst, err) = decode(src)
    if err != nil {
        text = "error: " + err.error()
        return (inst, text)
    }
    when syntax is {
        "gnu" => {
            text = gnu_syntax(inst)
        }
        "plan9" => {
            text = go_syntax(inst, 0, nil)
        }
        _ => {
            text = "error: unknown syntax " + syntax
        }
    }
    return (inst, text)
}

// decodeCoverage returns a floating point number denoting the
// decoder coverage.
function decode_coverage() -> float {
    let mutable n = 0
    for t in decoder_cover {
        if t {
            n += 1
        }
    }
    return (100 * ((1 + n) as float)) / ((1 + decoder_cover.length()) as float)
}

// isHex reports whether b is a hexadecimal character (0-9a-fA-F).
function is_hex(b: byte) -> boolean {
    return (('0' <= b) and (b <= '9')) or (('a' <= b) and (b <= 'f')) or (('A' <= b) and (b <= 'F'))
}

// parseHex parses the hexadecimal byte dump in hex,
// appending the parsed bytes to raw and returning the updated slice.
// The returned bool reports whether any invalid hex was found.
// Spaces and tabs between bytes are okay but any other non-hex is not.
function parse_hex(mutable hex_1: [byte], mutable raw: [byte]) -> ([byte], boolean) {
    hex_1 = bytes::trim_space(hex_1)
    {
        let mutable j = 0
        while j < hex_1.length() {
            while (hex_1[j] == ' ') or (hex_1[j] == '\t') {
                j += 1
            }
            if j >= hex_1.length() {
                break
            }
            if ((j + 2) > hex_1.length()) or not is_hex(hex_1[j]) or not is_hex(hex_1[j + 1]) {
                return (nil, false)
            }
            raw = raw.appending((unhex(hex_1[j]) << 4) | unhex(hex_1[j + 1]))
            j += 2
        }
    }
    return (raw, true)
}

function unhex(b: byte) -> byte {
    if ('0' <= b) and (b <= '9') {
        return b - '0'
    } else if ('A' <= b) and (b <= 'F') {
        return (b - 'A') + 10
    } else if ('a' <= b) and (b <= 'f') {
        return (b - 'a') + 10
    }
    return 0
}

// index is like bytes.Index(s, []byte(t)) but avoids the allocation.
function index(s: [byte], t: string) -> integer {
    let mutable i = 0
    loop {
        let j = bytes::index_byte(s[i..], t[0])
        if j < 0 {
            return -1
        }
        i = i + j
        if (i + t.length()) > s.length() {
            return -1
        }
        {
            let mutable k = 1
            while k < t.length() {
                if s[i + k] != t[k] {
                    jump 'nomatch
                }
                k += 1
            }
        }
        return i
        label 'nomatch:
        i += 1
    }
}

// fixSpace rewrites runs of spaces, tabs, and newline characters into single spaces in s.
// If s must be rewritten, it is rewritten in place.
function fix_space(mutable s: [byte]) -> [byte] {
    s = bytes::trim_space(s)
    {
        let mutable i = 0
        while i < s.length() {
            if (s[i] == '\t') or (s[i] == '\n') or ((i > 0) and (s[i] == ' ') and (s[i - 1] == ' ')) {
                jump 'fix
            }
            i += 1
        }
    }
    return s
    label 'fix:
    let mutable b = s
    let mutable w = 0
    {
        let mutable i_1 = 0
        while i_1 < s.length() {
            let mutable c = s[i_1]
            if (c == '\t') or (c == '\n') {
                c = ' '
            }
            if (c == ' ') and (w > 0) and (b[w - 1] == ' ') {
                i_1 += 1
                continue
            }
            b[w] = c
            w += 1
            i_1 += 1
        }
    }
    if (w > 0) and (b[w - 1] == ' ') {
        w -= 1
    }
    return b[..<w]
}

// hexCases generates the cases written in hexadecimal in the encoded string.
// Spaces in 'encoded' separate entire test cases, not individual bytes.
function hex_cases(t: &testing::T, encoded: string) -> (([byte]) -> unit) -> unit {
    return function(try: ([byte]) -> unit) {
        for x in strings::fields(encoded) {
            let (src, err) = hex::decode_string(x)
            if err != nil {
                t.errorf("parsing %q: %v", x, err)
            }
            try(src)
        }
    }
}

// testdataCases generates the test cases recorded in testdata/cases.txt.
// It only uses the inputs; it ignores the answers recorded in that file.
function testdata_cases(t: &testing::T, syntax: string) -> (([byte]) -> unit) -> unit {
    let mutable codes: [[byte]] = nil
    let input = filepath::join("testdata", syntax + "cases.txt")
    let (data, err) = ioutil::read_file(input)
    if err != nil {
        t.fatal(err)
    }
    for line in strings::split((data as string), "\n") {
        line = strings::trim_space(line)
        if (line == "") or strings::has_prefix(line, "#") {
            continue
        }
        let f = strings::fields(line)[0]
        let i = strings::index(f, "|")
        if i < 0 {
            t.errorf("parsing %q: missing | separator", f)
            continue
        }
        if (i % 2) != 0 {
            t.errorf("parsing %q: misaligned | separator", f)
        }
        let (code, err_1) = hex::decode_string(f[..<i] + f[i + 1..])
        if err_1 != nil {
            t.errorf("parsing %q: %v", f, err_1)
            continue
        }
        codes = codes.appending(code)
    }
    return function(try: ([byte]) -> unit) {
        for code_1 in codes {
            try(code_1)
        }
    }
}
