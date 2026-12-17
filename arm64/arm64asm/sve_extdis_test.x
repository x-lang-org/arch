// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module arm64asm

import bytes
import encoding.binary
import fmt
import os
import os.exec
import path.filepath
import regexp
import sort
import strconv
import strings
import testing

const MIN_OBJDUMP_MAJOR = 2
const MIN_OBJDUMP_MINOR = 45
const MIN_LLVM = 22

// sveObjdump returns the objdump that ARM64ASM_OBJDUMP names and its binutils
// version, such as "2.45".
function sve_objdump(t: &testing::T) -> (string, string) {
    let mutable path: string = ""
    _ = path
    t.helper()
    path = os::getenv("ARM64ASM_OBJDUMP")
    if path == "" {
        t.skip("ARM64ASM_OBJDUMP is not set")
    }
    let (out, err) = exec::command(path, "--version").output()
    if err != nil {
        t.skipf("cannot run %s: %v", path, err)
    }
    let m = regexp::must_compile("(?m)^GNU objdump .* (\\d+)\\.(\\d+)").find_submatch(out)
    if m == nil {
        t.skipf("%s is not GNU objdump", path)
    }
    let (major, _) = strconv::atoi((m[1] as string))
    let (minor, _) = strconv::atoi((m[2] as string))
    if (major < MIN_OBJDUMP_MAJOR) or ((major == MIN_OBJDUMP_MAJOR) and (minor < MIN_OBJDUMP_MINOR)) {
        t.skipf("%s is binutils %s.%s; the SVE pins need %d.%d", path, m[1], m[2], MIN_OBJDUMP_MAJOR, MIN_OBJDUMP_MINOR)
    }
    return (path, fmt::sprintf("%d.%d", major, minor))
}

// sveLLVMMC returns the llvm-mc that ARM64ASM_LLVMMC names and its LLVM version,
// such as "22.1.8".
function sve_llvmmc(t: &testing::T) -> (string, string) {
    let mutable path: string = ""
    _ = path
    t.helper()
    path = os::getenv("ARM64ASM_LLVMMC")
    if path == "" {
        t.skip("ARM64ASM_LLVMMC is not set")
    }
    let (out, err) = exec::command(path, "--version").output()
    if err != nil {
        t.skipf("cannot run %s: %v", path, err)
    }
    let m = regexp::must_compile("LLVM version ((\\d+)[.\\d]*)").find_submatch(out)
    if m == nil {
        t.skipf("%s is not llvm-mc", path)
    }
    {
        let (v, _) = strconv::atoi((m[2] as string))
        if v < MIN_LLVM {
            t.skipf("%s is LLVM %s; the SVE pins need %d", path, m[1], MIN_LLVM)
        }
    }
    return (path, (m[1] as string))
}

// llvmmc is an extdis function (see testExtDis) for llvm-mc.
function llvmmc(path: string) -> (&ExtDis) -> Error {
    return function(mutable ext: &ExtDis) -> Error {
        let buf = ([byte])::with_length(ext.size)
        {
            let (_, err) = ext.file.read_at(buf, START)
            if err != nil {
                return err
            }
        }
        let in: bytes::Buffer = bytes::Buffer {}
        {
            let mutable i = 0
            while i < buf.length() {
                fmt::fprintf(&in, "0x%02x,0x%02x,0x%02x,0x%02x\n", buf[i], buf[i + 1], buf[i + 2], buf[i + 3])
                i += 4
            }
        }
        let mutable cmd = exec::command(path, "--disassemble", "-triple=aarch64", "-mattr=+all", "-M", "no-aliases")
        let stdout: bytes::Buffer = bytes::Buffer {}
        let stderr: bytes::Buffer = bytes::Buffer {}
        (cmd.stdin, cmd.stdout, cmd.stderr) = (&in, &stdout, &stderr)
        {
            let err_1 = cmd.run()
            if err_1 != nil {
                {
                    let (_, ok) = try_as<&exec::ExitError>(err_1)
                    if not ok {
                        return err_1
                    }
                }
            }
        }
        let mutable invalid = ({integer: boolean})::new()
        for m in regexp::must_compile("<stdin>:(\\d+):\\d+: warning: invalid instruction encoding").find_all_string_submatch(stderr.string(), -1) {
            let (n, _) = strconv::atoi(m[1])
            invalid[n] = true
        }
        let mutable lines: [string] = nil
        for l in strings::split(stdout.string(), "\n") {
            if strings::has_prefix(l, "\t") and not strings::has_prefix(strings::trim_space(l), ".") {
                lines = lines.appending(l)
            }
        }
        {
            let mutable i_1 = 0
            while i_1 < (buf.length() / 4) {
                let mutable d = ExtInst { addr: START + ((4 * i_1) as uint64), nenc: 4 }
                d.enc[..].copy_from(buf[4 * i_1..])
                if invalid[i_1 + 1] {
                    d.text = "error: unknown instruction"
                } else {
                    if lines.length() == 0 {
                        return fmt::errorf("llvm-mc printed too few lines")
                    }
                    let mutable text = lines[0]
                    lines = lines[1..]
                    {
                        let j = strings::index(text, "//")
                        if j >= 0 {
                            text = text[..<j]
                        }
                    }
                    d.text = (fix_space((text as [byte])) as string)
                }
                ext.dec.send(d)
                i_1 += 1
            }
        }
        if lines.length() != 0 {
            return fmt::errorf("llvm-mc printed %d extra lines", lines.length())
        }
        return nil
    }
}

// sveCounts is what the SVE differential tests add to testExtDis's own report.
// testExtDis only compares words that both sides decode, which hides the two
// outcomes that a decoder is judged by.
struct SveCounts {
    both: integer,
    gap: integer,
    not_sve: integer,
    over_acc: integer,
    neither: integer,
    over_list: [string],
}

// counting wraps an extdis function so that every word it reports is classified.
function (mutable c: &SveCounts).counting(extdis: (&ExtDis) -> Error) -> (&ExtDis) -> Error {
    return function(mutable ext: &ExtDis) -> Error {
        let words = ([byte])::with_length(ext.size)
        {
            let (_, err) = ext.file.read_at(words, START)
            if err != nil {
                return err
            }
        }
        let in = &ExtDis { arch: ext.arch, dec: Channel<ExtInst>::new(), file: ext.file, size: ext.size }
        let mutable errc = Channel<Error>::new(1)
        concurrently { function() {
            let err_1 = extdis(in)
            close(in.dec)
            errc.send(err_1)
        }() }
        for d in in.dec {
            let i = ((d.addr - START) as integer)
            let (_, err_2) = decode(words[i..<i + 4])
            let (ours, theirs) = (err_2 == nil, not strings::contains(d.text, "unknown"))
            when {
                (ours and theirs) => {
                    c.both += 1
                }
                (theirs and not sve_word((words[i..<i + 4] as [byte; 4]), d.text)) => {
                    c.not_sve += 1
                }
                theirs => {
                    c.gap += 1
                }
                ours => {
                    c.over_acc += 1
                    if c.over_list.length() < 10 {
                        c.over_list = c.over_list.appending(fmt::sprintf("%x", words[i..<i + 4]))
                    }
                }
                _ => {
                    c.neither += 1
                }
            }
            ext.dec.send(d)
        }
        return errc.receive()
    }
}

// sveWord reports whether a word that a tool decodes as text is SVE: bits 28:25
// equal to 0010, or bits 31:25 equal to 1010000 and the mnemonic one of the
// SVE2.1 multi-vector loads and stores, which sit in the space SME uses for its
// own instructions. A mutant of one of those loads can be an SME instruction
// such as smops, and no SVE decoder will ever decode it.
function sve_word(enc: [byte; 4], text: string) -> boolean {
    let w = binary::little_endian.uint32(enc[..])
    if ((w >> 25) & 15) == 2 {
        return true
    }
    if (w >> 25) != 0b1010000 {
        return false
    }
    return sve_multi_vector.match_string(text)
}

// sveMultiVector matches the mnemonics of the SVE2.1 multi-vector contiguous
// loads and stores in either syntax.
let sve_multi_vector = regexp::must_compile("(?i)^[zp]?(ld|st)(nt)?1[bhwd]\\b")

// sveRange matches a register range such as {z8.b-z9.b}.
let sve_range = regexp::must_compile("([pz]n?)(\\d+)(\\.[a-z0-9]+)-[pz]n?(\\d+)\\.[a-z0-9]+")

// sveCanon puts text in a form where the spellings the tools and this package
// disagree on, and that mean the same, are equal. Each rule below is one such
// disagreement, found by running the mutant tests against a complete decoder;
// a disagreement that none of them removes is a difference of meaning.
//
//   - Spaces do not matter.
//   - A register range {z8.b-z9.b} is the list of its registers.
//   - A zero offset is omitted: [x7, #0, mul vl] and [z10.s, #0] are [x7] and
//     [z10.s]. llvm-mc prints it for some forms and GNU objdump for others;
//     both mean the same address.
//   - PMOV's lane index [0] is omitted in the byte forms. It is the only index
//     they can mean, and the tools differ on whether to print it.
//   - A floating-point immediate is compared as a number: #1.0, #1.00000000 and
//     #1.000000000000000000e+00 are equal. Each tool has its own spelling.
//   - A logical immediate on a vector (DUPM, AND, ORR, EOR) is compared as the
//     64-bit pattern the element replicates to, on .d elements. llvm-mc always
//     prints it that way, and the others print the element size and the
//     unreplicated value, which is the same instruction.
function sve_canon(mutable s: string) -> string {
    s = strings::join(strings::fields(s), "")
    s = sve_range.replace_all_string_func(s, function(m: string) -> string {
        let p = sve_range.find_string_submatch(m)
        let (lo, _) = strconv::atoi(p[2])
        let (hi, _) = strconv::atoi(p[4])
        let mutable regs: [string] = nil
        {
            let mutable r = lo
            loop {
                regs = regs.appending(fmt::sprintf("%s%d%s", p[1], r, p[3]))
                if (r == hi) or (regs.length() > 4) {
                    break
                }
                r = (r + 1) % 32
            }
        }
        return strings::join(regs, ",")
    })
    s = strings::replace_all(s, ",#0,mulvl]", "]")
    s = strings::replace_all(s, ",#0]", "]")
    if strings::has_prefix(s, "pmov") and strings::contains(s, ".b") {
        s = sve_lane_zero.replace_all_string(s, "$1")
    }
    s = sve_float_lit.replace_all_string_func(s, function(m_1: string) -> string {
        let (f, err) = strconv::parse_float(m_1[1..], 64)
        if err != nil {
            return m_1
        }
        return "#" + strconv::format_float(f, 'g', -1, 64)
    })
    {
        let m_2 = sve_logical_imm.find_string_submatch(s)
        if m_2 != nil {
            let (mutable v, err_1) = strconv::parse_uint(m_2[5], 16, 64)
            if err_1 != nil {
                return s
            }
            let size = ({string: uint}) { "b": 8, "h": 16, "s": 32, "d": 64 }[m_2[3]]
            if size < 64 {
                v &= (1 << size) - 1
                {
                    let mutable n = size
                    while n < 64 {
                        v |= v << n
                        n *= 2
                    }
                }
            }
            let mutable src = ""
            if m_2[4] != "" {
                src = m_2[4] + ".d,"
            }
            return fmt::sprintf("%s%s.d,%s#0x%x", m_2[1], m_2[2], src, v)
        }
    }
    return s
}

// sveLaneZero matches PMOV's register with its index, z25[0].
let sve_lane_zero = regexp::must_compile("(z\\d+)\\[0\\]")
// sveBareZ matches a Z register named without an arrangement or index.
let sve_bare_z = regexp::must_compile("\\b(z\\d+)\\b")
// sveFloatLit matches a decimal floating-point immediate such as #2.5 or
// #1.000000000000000000e+00.
let sve_float_lit = regexp::must_compile("#-?\\d+\\.\\d+(?:e[+-]?\\d+)?")
// sveLogicalImm matches the vector forms of DUPM, AND, ORR and EOR with a
// bitmask immediate, with spaces removed: dupmz6.h,#0x7 or
// andz1.s,z1.s,#0xff.
let sve_logical_imm = regexp::must_compile("^(dupm|and|orr|eor)(z\\d+)\\.([bhsd]),(?:(z\\d+)\\.[bhsd],)?#0x([0-9a-f]+)$")

// allowedMismatchSVE reports whether the mismatch between text, this package's
// disassembly, and dec, the tool's, is expected. It is deliberately not
// allowedMismatchObjdump: that list excuses any text beginning with mov, orr,
// hint and a dozen other words, which are all SVE mnemonics too, and would turn
// these tests off for them.
function allowed_mismatch_sve(text: string, inst: &Inst, dec: ExtInst) -> boolean {
    if strings::has_prefix(text, "error:") {
        if sve_word(dec.enc, dec.text) {
            return true
        }
        return (binary::little_endian.uint32(dec.enc[..]) >> 25) == 0b1010000
    }
    return sve_canon(text) == sve_canon(sve_zero_lane(dec.text))
}

// sveZeroLane spells out the lane index that GNU objdump leaves out of PMOV
// when it is zero, "pmov p11.h, z25" for "pmov p11.h, z25[0]", which is how
// llvm-mc and the decoder print it. The byte forms have no other index, and
// sveCanon drops it from both sides instead.
function sve_zero_lane(s: string) -> string {
    if not strings::has_prefix(s, "pmov") or strings::contains(s, ".b") or strings::contains(s, "[") {
        return s
    }
    return sve_bare_z.replace_all_string(s, "${1}[0]")
}

// svePinWords returns the words that both tools decode alike: svegnucases.txt
// and the edge cases.
function sve_pin_words(t: &testing::T) -> [[byte]] {
    let mutable words: [[byte]] = nil
    for c in load_sve_cases(t, "gnu") {
        words = words.appending(c.enc)
    }
    return words
}

// sveMutantWords returns every pinned word with one of its low 25 bits flipped,
// in a stable order and without duplicates or pins. Bits 31:25 select the
// encoding group and are left alone, so the words stay in the SVE space.
function sve_mutant_words(t: &testing::T) -> [[byte]] {
    let mutable pins = ({uint32: boolean})::new()
    let mutable order: [uint32] = nil
    for c in load_sve_cases(t, "plan9") {
        let w = binary::little_endian.uint32(c.enc)
        pins[w] = true
        order = order.appending(w)
    }
    let mutable seen = ({uint32: boolean})::new()
    let mutable mutants: [uint32] = nil
    for w_1 in order {
        {
            let mutable bit = 0
            while bit < 25 {
                let m = w_1 ^ (1 << (bit as uint))
                if not pins[m] and not seen[m] {
                    seen[m] = true
                    mutants = mutants.appending(m)
                }
                bit += 1
            }
        }
    }
    sort::slice(mutants, function(i: integer, j: integer) -> boolean {
        return mutants[i] < mutants[j]
    })
    let mutable words = ([[byte]])::with_length(mutants.length())
    for (i_1, m_1) in mutants {
        words[i_1] = binary::little_endian.append_uint32(nil, m_1)
    }
    return words
}

// sveLimits are the counts of disagreements a differential test may report.
// They are ratchets: a test fails when a count grows, and logs when one shrinks
// so that the limit is lowered. The counts depend on the tool, so they are
// enforced only with the version they were measured with, and logged with any
// other. The pins tests have none to excuse, with any version.
struct SveLimits {
    version: string,
    gap: integer,
    over_acc: integer,
}

// The mutant tests' known counts, measured with GNU objdump 2.45 and llvm-mc
// 22.1.8 on the 29,993 mutants of the pins and edge cases.
//
// The gap is the same 126 words for both tools: forms the tables have no row
// for, such as PSEL and the strided loads (LD1B { Z16.B, Z20.B, Z24.B, Z28.B }),
// and register lists that wrap from the last register to the first, such as TBL
// with Zn = 31 and PEXT with Pd = 15.
//
// Decode declines every mutant that llvm-mc calls undefined. The words that only
// objdump 2.45 calls undefined are instructions newer than binutils 2.45, such as
// ADDQP and LUTI6, which llvm-mc 22 and objdump 2.46 decode.
let sve_objdump_mutant_limits = SveLimits { version: "2.45", gap: 126, over_acc: 48 }
let sve_llvm_mutant_limits = SveLimits { version: "22.1.8", gap: 126, over_acc: 0 }

function test_sve_ext(t: &testing::T, extdis: (&ExtDis) -> Error, version: string, words: [[byte]], lim: SveLimits) {
    let c: SveCounts = SveCounts {}
    test_ext_dis(t, "gnu", MODE_ARM64, c.counting(extdis), function(try: ([byte]) -> unit) {
        for w in words {
            try(w)
        }
    }, allowed_mismatch_sve)
    t.logf("%d words: %d decoded by both, %d only by the tool (the gap), %d only by this package (over-acceptance), %d by neither, %d not SVE", words.length(), c.both, c.gap, c.over_acc, c.neither, c.not_sve)
    if c.over_list.length() > 0 {
        t.logf("over-accepted, for example: %s", strings::join(c.over_list, " "))
    }
    if (lim.version != "") and (version != lim.version) {
        t.logf("the known counts are for version %s, not %s; not checking them", lim.version, version)
        return
    }
    let check = function(what: string, got: integer, limit: integer) {
        when {
            (got > limit) => {
                t.errorf("%s: %d words, more than the known %d", what, got, limit)
            }
            (got < limit) => {
                t.logf("%s: %d words, fewer than the known %d: lower the limit", what, got, limit)
            }
        }
    }
    check("the decoder declines words the tool decodes", c.gap, lim.gap)
    check("the decoder accepts words the tool calls undefined", c.over_acc, lim.over_acc)
}

function with_objdump(t: &testing::T) -> ((&ExtDis) -> Error, string) {
    let (path, version) = sve_objdump(t)
    let (old_path, old_flags) = (objdump_path, objdump_flags)
    (objdump_path, objdump_flags) = (path, ([string]) { "-M", "no-aliases" })
    t.cleanup(function() {
        (objdump_path, objdump_flags) = (old_path, old_flags)
    })
    return (objdump, version)
}

function with_llvmmc(t: &testing::T) -> ((&ExtDis) -> Error, string) {
    let (path, version) = sve_llvmmc(t)
    return (llvmmc(path), version)
}

export function test_objdump_arm64_sve_pins(t: &testing::T) {
    let (extdis, version) = with_objdump(t)
    test_sve_ext(t, extdis, version, sve_pin_words(t), SveLimits {})
}

export function test_objdump_arm64_sve_mutants(t: &testing::T) {
    let (extdis, version) = with_objdump(t)
    test_sve_ext(t, extdis, version, sve_mutant_words(t), sve_objdump_mutant_limits)
}

export function test_llvmmcarm64_sve_pins(t: &testing::T) {
    let (extdis, version) = with_llvmmc(t)
    test_sve_ext(t, extdis, version, sve_pin_words(t), SveLimits {})
}

export function test_llvmmcarm64_sve_mutants(t: &testing::T) {
    let (extdis, version) = with_llvmmc(t)
    test_sve_ext(t, extdis, version, sve_mutant_words(t), sve_llvm_mutant_limits)
}

// runExtDis runs an extdis function over encs and returns what it reports.
function run_ext_dis(t: &testing::T, extdis: (&ExtDis) -> Error, encs: [[byte]]) -> [ExtInst] {
    t.helper()
    let (file, f, size, err) = write_inst(function(try: ([byte]) -> unit) {
        for e in encs {
            try(e)
        }
    })
    if err != nil {
        t.fatal(err)
    }
    defer function() {
        f.close()
        os::remove(file)
    }()
    let ext = &ExtDis { dec: Channel<ExtInst>::new(), arch: MODE_ARM64, file: f, size: size }
    let mutable errc = Channel<Error>::new(1)
    concurrently { function() {
        let err_1 = extdis(ext)
        if err_1 != nil {
            close(ext.dec)
        }
        errc.send(err_1)
    }() }
    let mutable out: [ExtInst] = nil
    for _ in encs {
        let (d, ok) = ext.dec.receive()
        if not ok {
            break
        }
        out = out.appending(d)
    }
    {
        let err_2 = errc.receive()
        if err_2 != nil {
            t.fatal(err_2)
        }
    }
    if out.length() != encs.length() {
        t.fatalf("tool reported %d of %d words", out.length(), encs.length())
    }
    return out
}

// sveFloatImm matches a floating-point immediate, which Imm_fp prints in one
// spelling and the tools print as #1.0.
let sve_float_imm = regexp::must_compile("#-?\\d+\\.\\d+$")

// TestSVEUpdateCases rewrites svegnucases.txt from the pins in sveplan9cases.txt.
// It does nothing unless -update-sve-cases is set.
export function test_sve_update_cases(t: &testing::T) {
    if not *update_sve_cases {
        t.skip("-update-sve-cases not set")
    }
    let pins = load_sve_pins(t, "plan9")
    let mutable encs: [[byte]] = nil
    for p in pins {
        encs = encs.appending(p.enc)
    }
    let (gnu_dis, _) = with_objdump(t)
    let (llvm_dis, _) = with_llvmmc(t)
    let gnu = run_ext_dis(t, gnu_dis, encs)
    let llvm = run_ext_dis(t, llvm_dis, encs)
    let gnu_out: strings::Builder = strings::Builder {}
    gnu_out.write_string(SVE_GNU_HEADER)
    let mutable n = 0
    for i in 0..<encs.length() {
        if strings::contains(gnu[i].text, "unknown") or strings::contains(llvm[i].text, "unknown") {
            t.errorf("%x: a tool does not decode a pinned encoding (objdump %q, llvm-mc %q)", encs[i], gnu[i].text, llvm[i].text)
            continue
        }
        if (sve_canon(sve_zero_lane(gnu[i].text)) != sve_canon(llvm[i].text)) or (sve_float_imm.match_string(llvm[i].text) and not strings::has_suffix(llvm[i].text, "#0.0")) {
            continue
        }
        fmt::fprintf(&gnu_out, "%x|\t%s\n", encs[i], llvm[i].text)
        n += 1
    }
    {
        let err = os::write_file(filepath::join("testdata", "svegnucases.txt"), (gnu_out.string() as [byte]), 0o644)
        if err != nil {
            t.fatal(err)
        }
    }
    t.logf("wrote %d of %d pins that both tools print alike", n, pins.length())
}
