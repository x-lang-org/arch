// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Support for testing against external disassembler program.
// Copied and simplified from ../../x86/x86asm/ext_test.go.

module armasm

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
import regexp
import runtime
import strings
import testing
import time

let print_tests = flag::bool_val("printtests", false, "print test cases that exercise new code paths")
let dump_test = flag::bool_val("dump", false, "dump all encodings")
let mismatch = flag::bool_val("mismatch", false, "log allowed mismatches")
let long_test = flag::bool_val("long", false, "long test")
let keep = flag::bool_val("keep", false, "keep object files around")
let debug = false

// An ExtInst represents a single decoded instruction parsed
// from an external disassembler's output.
export struct ExtInst {
    addr: uint32,
    enc: [byte; 4],
    nenc: integer,
    text: string,
}

export function (r: ExtInst).string() -> string {
    return fmt::sprintf("%#x: % x: %s", r.addr, r.enc, r.text)
}

// An ExtDis is a connection between an external disassembler and a test.
export struct ExtDis {
    export arch: Mode `json:"Arch"`,
    export dec: Channel<ExtInst> `json:"Dec"`,
    export file: &os::File `json:"File"`,
    export size: integer `json:"Size"`,
    export keep_file: boolean `json:"KeepFile"`,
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
// The disassembler is expected to produce the given syntax and be run
// in the given architecture mode (16, 32, or 64-bit).
// The extdis function must start the external disassembler
// and then parse its output, sending the parsed instructions on ext.Dec.
// The generate function calls its argument f once for each byte sequence
// to be tested. The generate function itself will be called twice, and it must
// make the same sequence of calls to f each time.
// When a disassembly does not match the internal decoding,
// allowedMismatch determines whether this mismatch should be
// allowed, or else considered an error.
function test_ext_dis(t: &testing::T, syntax: string, arch: Mode, extdis: (ext: &ExtDis) -> Error, generate: (f: ([byte]) -> unit) -> unit, allowed_mismatch: (text: string, size: integer, inst: &Inst, dec: ExtInst) -> boolean) {
    let start = time::now()
    let mutable ext = &ExtDis { dec: Channel<ExtInst>::new(), arch: arch }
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
        let (inst, text) = disasm(syntax, arch, pad(enc))
        total_tests += 1
        if *dump_test {
            fmt::printf("%x -> %s [%d]\n", enc[..<enc.length()], dec.text, dec.nenc)
        }
        if (text != dec.text) or (inst.len != dec.nenc) {
            let mutable suffix = ""
            if allowed_mismatch(text, size, &inst, dec) {
                total_skips += 1
                if not *mismatch {
                    return
                }
                suffix += " (allowed mismatch)"
            }
            total_errors += 1
            if errors.length() >= errors.capacity() {
                let j = rand::intn(total_errors)
                if j >= errors.capacity() {
                    return
                }
                errors = errors[..<j].extend(errors[j + 1..])
            }
            errors = errors.appending(fmt::sprintf("decode(%x) = %q, %d, want %q, %d%s", enc, text, inst.len, dec.text, dec.nenc, suffix))
        }
    })
    if *mismatch {
        total_errors -= total_skips
    }
    for b in errors {
        t.log(b)
    }
    if total_errors > 0 {
        t.fail()
    }
    t.logf("%d test cases, %d expected mismatches, %d failures; %.0f cases/second", total_tests, total_skips, total_errors, (total_tests as float) / time::since(start).seconds())
    {
        let err_2 = errc.receive()
        if err_2 != nil {
            t.fatalf("external disassembler: %v", err_2)
        }
    }
}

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
        (f, err) = ioutil::temp_file("", "armasm")
        if err != nil {
            return
        }
        file = f.name()
        f.seek(START, io::SEEK_START)
        let w = bufio::new_writer(f)
        defer w.flush()
        size = 0
        generate(function(mutable x: [byte]) {
            if x.length() > 4 {
                x = x[..<4]
            }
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
function disasm(syntax: string, mode: Mode, src: [byte]) -> (Inst, string) {
    let mutable inst: Inst = Inst {}
    _ = inst
    let mutable text: string = ""
    _ = text
    let mutable cover: float = 0.0
    if *print_tests {
        cover -= coverage()
    }
    let (_tmp, err) = decode(src, mode)
    inst = _tmp
    if err != nil {
        text = "error: " + err.error()
    } else {
        text = inst.string()
        when syntax is {
            "gnu" => {
                text = gnu_syntax(inst)
            }
            _ => {
                text = "error: unknown syntax " + syntax
            }
        }
    }
    if *print_tests {
        cover += coverage()
        if cover > 0 {
            let mutable max_1 = src.length()
            if (max_1 > 4) and (inst.len <= 4) {
                max_1 = 4
            }
            fmt::printf("%x|%x\t%d\t%s\t%s\n", src[..<inst.len], src[inst.len..<max_1], mode, syntax, text)
        }
    }
    return (inst, text)
}

// coverage returns a floating point number denoting the
// test coverage until now. The number increases when new code paths are exercised,
// both in the Go program and in the decoder byte code.
function coverage() -> float {
    let mutable f: float = 0.0
    f += testing::coverage()
    f += decode_coverage()
    return f
}

function decode_coverage() -> float {
    let mutable n = 0
    for t in decoder_cover {
        if t {
            n += 1
        }
    }
    return ((1 + n) as float) / ((1 + decoder_cover.length()) as float)
}

// hasPrefix reports whether any of the space-separated words in the text s
// begins with any of the given prefixes.
function has_prefix(mutable s: string, prefixes: [string]...) -> boolean {
    for prefix in prefixes {
        {
            let mutable s_1 = s
            while s_1 != "" {
                if strings::has_prefix(s_1, prefix) {
                    return true
                }
                let i = strings::index(s_1, " ")
                if i < 0 {
                    break
                }
                s_1 = s_1[i + 1..]
            }
        }
    }
    return false
}

// contains reports whether the text s contains any of the given substrings.
function contains(s: string, substrings: [string]...) -> boolean {
    for sub in substrings {
        if strings::contains(s, sub) {
            return true
        }
    }
    return false
}

// isHex reports whether b is a hexadecimal character (0-9A-Fa-f).
function is_hex(b: byte) -> boolean {
    return (b == '0') or (unhex[b] > 0)
}

// parseHex parses the hexadecimal byte dump in hex,
// appending the parsed bytes to raw and returning the updated slice.
// The returned bool signals whether any invalid hex was found.
// Spaces and tabs between bytes are okay but any other non-hex is not.
function parse_hex(mutable hex_1: [byte], mutable raw: [byte]) -> ([byte], boolean) {
    hex_1 = trim_space(hex_1)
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
            raw = raw.appending((unhex[hex_1[j]] << 4) | unhex[hex_1[j + 1]])
            j += 2
        }
    }
    return (raw, true)
}

let unhex = ([byte; 256]) { '0': 0, '1': 1, '2': 2, '3': 3, '4': 4, '5': 5, '6': 6, '7': 7, '8': 8, '9': 9, 'A': 10, 'B': 11, 'C': 12, 'D': 13, 'E': 14, 'F': 15, 'a': 10, 'b': 11, 'c': 12, 'd': 13, 'e': 14, 'f': 15 }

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
    s = trim_space(s)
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

// trimSpace trims leading and trailing space from s, returning a subslice of s.
function trim_space(s: [byte]) -> [byte] {
    let mutable j = s.length()
    while (j > 0) and ((s[j - 1] == ' ') or (s[j - 1] == '\t') or (s[j - 1] == '\n')) {
        j -= 1
    }
    let mutable i = 0
    while (i < j) and ((s[i] == ' ') or (s[i] == '\t')) {
        i += 1
    }
    return s[i..<j]
}

// pcrel matches instructions using relative addressing mode.
let pcrel = regexp::must_compile("^((?:.* )?(?:b|bl)x?(?:eq|ne|cs|cc|mi|pl|vs|vc|hi|ls|ge|lt|gt|le)?) 0x([0-9a-f]+)$")

// condCases generates conditional instructions.
function cond_cases(t: &testing::T) -> (([byte]) -> unit) -> unit {
    return function(try: ([byte]) -> unit) {
        let mutable stride = (10007 as uint32)
        let mutable n = (1 << 28) / 7
        if testing::short() {
            stride = 100003
            n = (1 << 28) / 1001
        } else if *long_test {
            stride = 200000033
            n = 1 << 28
        }
        let mutable x = (0 as uint32)
        {
            let mutable i = 0
            while i < n {
                let enc = ((x % 15) << 28) | (x & ((1 << 28) - 1))
                try(([byte]) { (enc as byte), ((enc >> 8) as byte), ((enc >> 16) as byte), ((enc >> 24) as byte) })
                x += stride
                i += 1
            }
        }
    }
}

// uncondCases generates unconditional instructions.
function uncond_cases(t: &testing::T) -> (([byte]) -> unit) -> unit {
    return function(try: ([byte]) -> unit) {
        cond_cases(t)(function(mutable enc: [byte]) {
            enc[3] |= 0xF0
            try(enc)
        })
    }
}

function count_bits(mutable x: uint32) -> integer {
    let mutable n = 0
    while x != 0 {
        n += ((x & 1) as integer)
        x >>= 1
    }
    return n
}

function expand_bits(mutable x: uint32, mutable m: uint32) -> uint32 {
    let mutable out: uint32 = 0
    {
        let mutable i = (0 as uint)
        while i < 32 {
            out >>= 1
            if (m & 1) != 0 {
                out |= (x & 1) << 31
                x >>= 1
            }
            m >>= 1
            i += 1
        }
    }
    return out
}

function try_cond_mask(mask: uint32, val: uint32, try: ([byte]) -> unit) {
    let n = count_bits(~mask)
    let mutable bits = (0 as uint32)
    {
        let mutable i = 0
        while i < (1 << (n as uint)) {
            bits += 848251
            let x = val | expand_bits(bits, ~mask) | (((i as uint32) % 15) << 28)
            try(([byte]) { (x as byte), ((x >> 8) as byte), ((x >> 16) as byte), ((x >> 24) as byte) })
            i += 1
        }
    }
}

// vfpCases generates VFP instructions.
function vfp_cases(t: &testing::T) -> (([byte]) -> unit) -> unit {
    const VFPMASK: uint32 = 0xFF00FE10
    const VFP: uint32 = 0x0E009A00
    return function(try: ([byte]) -> unit) {
        try_cond_mask(0xff00fe10, 0x0e009a00, try)
        try_cond_mask(0xffc00f7f, 0x0e000b10, try)
        try_cond_mask(0xffe00f7f, 0x0e000a10, try)
        try_cond_mask(0xffef0fff, 0x0ee10a10, try)
    }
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

// testdataCases generates the test cases recorded in testdata/decode.txt.
// It only uses the inputs; it ignores the answers recorded in that file.
function testdata_cases(t: &testing::T) -> (([byte]) -> unit) -> unit {
    let mutable codes: [[byte]] = nil
    let (data, err) = ioutil::read_file("testdata/decode.txt")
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

function caller(skip: integer) -> string {
    let (pc, _, _, _) = runtime::caller(skip)
    let f = runtime::func_for_pc(pc)
    let mutable name = "?"
    if f != nil {
        name = f.name()
        {
            let i = strings::last_index(name, ".")
            if i >= 0 {
                name = name[i + 1..]
            }
        }
    }
    return name
}
