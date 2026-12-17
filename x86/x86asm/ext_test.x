// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Support for testing against external disassembler program.

module x86asm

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
    enc: [byte; 32],
    nenc: integer,
    text: string,
}

export function (r: ExtInst).string() -> string {
    return fmt::sprintf("%#x: % x: %s", r.addr, r.enc, r.text)
}

// An ExtDis is a connection between an external disassembler and a test.
export struct ExtDis {
    export arch: integer `json:"Arch"`,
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
function test_ext_dis(t: &testing::T, syntax: string, arch: integer, extdis: (ext: &ExtDis) -> Error, generate: (f: ([byte]) -> unit) -> unit, allowed_mismatch: (text: string, size: integer, inst: &Inst, dec: ExtInst) -> boolean) {
    decoder_cover = ([boolean])::with_length(decoder.length())
    defer function() {
        decoder_cover = nil
    }()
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
        (f, err) = ioutil::temp_file("", "x86map")
        if err != nil {
            return
        }
        file = f.name()
        f.seek(START, io::SEEK_START)
        let w = bufio::new_writer(f)
        defer w.flush()
        size = 0
        generate(function(mutable x: [byte]) {
            if x.length() > 16 {
                x = x[..<16]
            }
            if debug {
                fmt::printf("%#x: %x%x\n", START + size, x, pops[x.length()..])
            }
            w.write(x)
            w.write(pops[x.length()..])
            size += pops.length()
        })
        (file, f, size, err) = (file, f, size, nil)
        return
    }()
    return (file, f, size, err)
}

// 0x5F is a single-byte pop instruction.
// We pad the bytes we want decoded with enough 0x5Fs
// that no matter what state the instruction stream is in
// after reading our bytes, the pops will get us back to
// a forced instruction boundary.
let pops = ([byte]) { 0x5f, 0x5f, 0x5f, 0x5f, 0x5f, 0x5f, 0x5f, 0x5f, 0x5f, 0x5f, 0x5f, 0x5f, 0x5f, 0x5f, 0x5f, 0x5f, 0x5f, 0x5f, 0x5f, 0x5f, 0x5f, 0x5f, 0x5f, 0x5f, 0x5f, 0x5f, 0x5f, 0x5f, 0x5f, 0x5f, 0x5f, 0x5f }

// pad pads the code sequence with pops.
function pad(enc: [byte]) -> [byte] {
    return enc[..<enc.length()].with_max_capacity(enc.length()).extend(pops)
}

// disasm returns the decoded instruction and text
// for the given source bytes, using the given syntax and mode.
function disasm(syntax: string, mode: integer, src: [byte]) -> (Inst, string) {
    let mutable inst: Inst = Inst {}
    _ = inst
    let mutable text: string = ""
    _ = text
    let mutable cover: float = 0.0
    if *print_tests {
        cover -= coverage()
    }
    let (_tmp, err) = decode1(src, mode, syntax == "gnu")
    inst = _tmp
    if err != nil {
        text = "error: " + err.error()
    } else {
        when syntax is {
            "gnu" => {
                text = gnu_syntax(inst, 0, nil)
            }
            "intel" => {
                text = intel_syntax(inst, 0, nil)
            }
            "plan9" => {
                text = go_syntax(inst, 0, nil)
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
            if (max_1 > 16) and (inst.len <= 16) {
                max_1 = 16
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

// isPrefix reports whether text is the name of an instruction prefix.
function is_prefix(text: string) -> boolean {
    return prefix_byte[text] > 0
}

// prefixByte maps instruction prefix text to actual prefix byte values.
let prefix_byte = ({string: byte}) { "es": 0x26, "cs": 0x2e, "ss": 0x36, "ds": 0x3e, "fs": 0x64, "gs": 0x65, "data16": 0x66, "addr16": 0x67, "lock": 0xf0, "repn": 0xf2, "repne": 0xf2, "rep": 0xf3, "repe": 0xf3, "xacquire": 0xf2, "xrelease": 0xf3, "bnd": 0xf2, "addr32": 0x66, "data32": 0x67 }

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

// pcrel and pcrelw match instructions using relative addressing mode.
let pcrel = regexp::must_compile("^((?:.* )?(?:j[a-z]+|call|ljmp|loopn?e?w?|xbegin)q?(?:,p[nt])?) 0x([0-9a-f]+)$")
let pcrelw = regexp::must_compile("^((?:.* )?(?:callw|jmpw|xbeginw|ljmpw)(?:,p[nt])?) 0x([0-9a-f]+)$")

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

// manyPrefixes generates all possible 2⁹ combinations of nine chosen prefixes.
// The relative ordering of the prefixes within the combinations varies deterministically.
function many_prefixes(try: ([byte]) -> unit) {
    let prefix_bytes = ([byte]) { 0x66, 0x67, 0xF0, 0xF2, 0xF3, 0x3E, 0x36, 0x66, 0x67 }
    let mutable enc: [byte] = nil
    {
        let mutable i = 0
        while i < (1 << (prefix_bytes.length() as uint)) {
            enc = enc[..<0]
            for (j, p) in prefix_bytes {
                if (i & (1 << (j as uint))) != 0 {
                    enc = enc.appending(p)
                }
            }
            if enc.length() > 0 {
                let k = i % enc.length()
                (enc[0], enc[k]) = (enc[k], enc[0])
            }
            try(enc)
            i += 1
        }
    }
}

// basicPrefixes geneartes 8 different possible prefix cases: no prefix
// and then one each of seven different prefix bytes.
function basic_prefixes(try: ([byte]) -> unit) {
    try(nil)
    for b in ([byte]) { 0x66, 0x67, 0xF0, 0xF2, 0xF3, 0x3E, 0x36 } {
        try(([byte]) { b })
    }
}

function rex_prefixes(try: ([byte]) -> unit) {
    try(nil)
    for b in ([byte]) { 0x40, 0x48, 0x43, 0x4C } {
        try(([byte]) { b })
    }
}

// concat takes two generators and returns a generator for the
// cross product of the two, concatenating the results from each.
function concat(gen1: (([byte]) -> unit) -> unit, gen2: (([byte]) -> unit) -> unit) -> (([byte]) -> unit) -> unit {
    return function(try: ([byte]) -> unit) {
        gen1(function(enc1: [byte]) {
            gen2(function(enc2: [byte]) {
                try(enc1[..<enc1.length()].with_max_capacity(enc1.length()).extend(enc2))
            })
        })
    }
}

// concat3 takes three generators and returns a generator for the
// cross product of the three, concatenating the results from each.
function concat3(gen1: (([byte]) -> unit) -> unit, gen2: (([byte]) -> unit) -> unit, gen3: (([byte]) -> unit) -> unit) -> (([byte]) -> unit) -> unit {
    return function(try: ([byte]) -> unit) {
        gen1(function(enc1: [byte]) {
            gen2(function(enc2: [byte]) {
                gen3(function(enc3: [byte]) {
                    try(enc1[..<enc1.length()].with_max_capacity(enc1.length()).extend(enc2).extend(enc3))
                })
            })
        })
    }
}

// concat4 takes four generators and returns a generator for the
// cross product of the four, concatenating the results from each.
function concat4(gen1: (([byte]) -> unit) -> unit, gen2: (([byte]) -> unit) -> unit, gen3: (([byte]) -> unit) -> unit, gen4: (([byte]) -> unit) -> unit) -> (([byte]) -> unit) -> unit {
    return function(try: ([byte]) -> unit) {
        gen1(function(enc1: [byte]) {
            gen2(function(enc2: [byte]) {
                gen3(function(enc3: [byte]) {
                    gen4(function(enc4: [byte]) {
                        try(enc1[..<enc1.length()].with_max_capacity(enc1.length()).extend(enc2).extend(enc3).extend(enc4))
                    })
                })
            })
        })
    }
}

// filter generates the sequences from gen that satisfy ok.
function filter(gen: (([byte]) -> unit) -> unit, ok: ([byte]) -> boolean) -> (([byte]) -> unit) -> unit {
    return function(try: ([byte]) -> unit) {
        gen(function(enc: [byte]) {
            if ok(enc) {
                try(enc)
            }
        })
    }
}

// enum8bit generates all possible 1-byte sequences, followed by distinctive padding.
function enum8bit(try: ([byte]) -> unit) {
    {
        let mutable i = 0
        while i < (1 << 8) {
            try(([byte]) { (i as byte), 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88 })
            i += 1
        }
    }
}

// enum16bit generates all possible 2-byte sequences, followed by distinctive padding.
function enum16bit(try: ([byte]) -> unit) {
    {
        let mutable i = 0
        while i < (1 << 16) {
            try(([byte]) { (i as byte), ((i >> 8) as byte), 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88 })
            i += 1
        }
    }
}

// enum24bit generates all possible 3-byte sequences, followed by distinctive padding.
function enum24bit(try: ([byte]) -> unit) {
    {
        let mutable i = 0
        while i < (1 << 24) {
            try(([byte]) { (i as byte), ((i >> 8) as byte), ((i >> 16) as byte), 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88 })
            i += 1
        }
    }
}

// enumModRM generates all possible modrm bytes and, for modrm values that indicate
// a following sib byte, all possible modrm, sib combinations.
function enum_mod_rm(try: ([byte]) -> unit) {
    {
        let mutable i = 0
        while i < 256 {
            if (((i >> 3) & 07) == 04) and ((i >> 6) != 3) {
                {
                    let mutable j = 0
                    while j < 256 {
                        try(([byte]) { 0, (i as byte), (j as byte), 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88 })
                        try(([byte]) { 1, (i as byte), (j as byte), 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88 })
                        j += 1
                    }
                }
            } else {
                try(([byte]) { 0, (i as byte), 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88 })
                try(([byte]) { 1, (i as byte), 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88 })
            }
            i += 1
        }
    }
}

// fixed generates the single case b.
// It's mainly useful to prepare an argument for concat or concat3.
function fixed(b: [byte]...) -> (([byte]) -> unit) -> unit {
    return function(try: ([byte]) -> unit) {
        try(b)
    }
}

// testBasic runs the given test function with cases all using opcode as the initial opcode bytes.
// It runs three phases:
//
// First, zero-or-one prefixes followed by opcode followed by all possible 1-byte values.
// If in -short mode, that's all.
//
// Second, zero-or-one prefixes followed by opcode followed by all possible 2-byte values.
// If not in -long mode, that's all. This phase and the next run in parallel with other tests
// (using t.Parallel).
//
// Finally, opcode followed by all possible 3-byte values. The test can take a very long time
// and prints progress messages to package log.
function test_basic(t: &testing::T, testfn: (&testing::T, (([byte]) -> unit) -> unit) -> unit, opcode: [byte]...) {
    testfn(t, concat3(basic_prefixes, fixed(opcode...), enum8bit))
    if testing::short() {
        return
    }
    t.parallel()
    testfn(t, concat3(basic_prefixes, fixed(opcode...), enum16bit))
    if not *long_test {
        return
    }
    let name = caller(2)
    let mutable op1 = ([byte])::with_length(opcode.length() + 1)
    op1.copy_from(opcode)
    {
        let mutable i = 0
        while i < 256 {
            log::printf("%s 24-bit: %d/256\n", name, i)
            op1[opcode.length()] = (i as byte)
            testfn(t, concat(fixed(op1...), enum16bit))
            i += 1
        }
    }
}

function test_basic_rex(t: &testing::T, testfn: (&testing::T, (([byte]) -> unit) -> unit) -> unit, opcode: [byte]...) {
    testfn(t, filter(concat4(basic_prefixes, rex_prefixes, fixed(opcode...), enum8bit), is_valid_rex))
    if testing::short() {
        return
    }
    t.parallel()
    testfn(t, filter(concat4(basic_prefixes, rex_prefixes, fixed(opcode...), enum16bit), is_valid_rex))
    if not *long_test {
        return
    }
    let name = caller(2)
    let mutable op1 = ([byte])::with_length(opcode.length() + 1)
    op1.copy_from(opcode)
    {
        let mutable i = 0
        while i < 256 {
            log::printf("%s 24-bit: %d/256\n", name, i)
            op1[opcode.length()] = (i as byte)
            testfn(t, filter(concat3(rex_prefixes, fixed(op1...), enum16bit), is_valid_rex))
            i += 1
        }
    }
}

// testPrefix runs the given test function for all many prefix possibilities
// followed by all possible 1-byte sequences.
//
// If in -long mode, it then runs a test of all the prefix possibilities followed
// by all possible 2-byte sequences.
function test_prefix(t: &testing::T, testfn: (&testing::T, (([byte]) -> unit) -> unit) -> unit) {
    t.parallel()
    testfn(t, concat(many_prefixes, enum8bit))
    if testing::short() or not *long_test {
        return
    }
    let name = caller(2)
    {
        let mutable i = 0
        while i < 256 {
            log::printf("%s 16-bit: %d/256\n", name, i)
            testfn(t, concat3(many_prefixes, fixed((i as byte)), enum8bit))
            i += 1
        }
    }
}

function test_prefix_rex(t: &testing::T, testfn: (&testing::T, (([byte]) -> unit) -> unit) -> unit) {
    t.parallel()
    testfn(t, filter(concat3(many_prefixes, rex_prefixes, enum8bit), is_valid_rex))
    if testing::short() or not *long_test {
        return
    }
    let name = caller(2)
    {
        let mutable i = 0
        while i < 256 {
            log::printf("%s 16-bit: %d/256\n", name, i)
            testfn(t, filter(concat4(many_prefixes, rex_prefixes, fixed((i as byte)), enum8bit), is_valid_rex))
            i += 1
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

function is_valid_rex(x: [byte]) -> boolean {
    let mutable i = 0
    while (i < x.length()) and is_prefix_byte(x[i]) {
        i += 1
    }
    if (i < x.length()) and (x[i] as Prefix).is_rex() {
        i += 1
        if i < x.length() {
            return not is_prefix_byte(x[i]) and not (x[i] as Prefix).is_rex()
        }
    }
    return true
}

function is_prefix_byte(b: byte) -> boolean {
    when b is {
        0x26 | 0x2E | 0x36 | 0x3E | 0x64 | 0x65 | 0x66 | 0x67 | 0xF0 | 0xF2 | 0xF3 => {
            return true
        }
    }
    return false
}
