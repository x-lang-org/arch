// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module arm64asm

import bufio
import encoding.hex
import flag
import fmt
import os
import path.filepath
import strings
import testing

// sveDecoderComplete says whether Decode is expected to handle every pinned SVE
// encoding. While it is false the test reports how many are undecodable and
// passes; it still fails on a wrong decoding, and it fails if every encoding
// decodes, so that nobody forgets to set this. When it is true any undecodable
// encoding is an error. The generated tables decode all of them.
const SVE_DECODER_COMPLETE = true

const SVE_GNU_HEADER = "# SVE round-trip testdata, GNU syntax. The pinned encodings of sveplan9cases.txt\n# on which GNU objdump 2.45 and llvm-mc 22 (both with no aliases) print the same\n# text, ignoring spaces and the spelling of a register pair. The text is\n# llvm-mc's. Read by sve_oracle_test.go, which also says how to regenerate it.\n"

let update_sve_cases = flag::bool_val("update-sve-cases", false, "rewrite svegnucases.txt from the pins, using objdump and llvm-mc")

// An sveCase is one line of an SVE testdata file.
struct SveCase {
    enc: [byte],
    text: string,
    line: integer,
}

// loadSVEFile reads a testdata file of "bytes|<tab>text" lines. A line may have
// more tab-separated columns after the first, which are returned as cols.
function load_sve_file(t: &testing::T, mutable name: string) -> ([SveCase], [[string]]) {
    let mutable cases: [SveCase] = nil
    let mutable cols: [[string]] = nil
    function() {
        t.helper()
        name = filepath::join("testdata", name)
        let (f, err) = os::open(name)
        if err != nil {
            t.fatal(err)
        }
        defer f.close()
        let sc = bufio::new_scanner(f)
        {
            let mutable n = 1
            while sc.scan() {
                let line = strings::trim_space(sc.text())
                if (line == "") or strings::has_prefix(line, "#") {
                    n += 1
                    continue
                }
                let bar = strings::index(line, "|\t")
                if bar != 8 {
                    t.fatalf("%s:%d: want 8 hex digits, a bar and a tab", name, n)
                }
                let (enc, err_1) = hex::decode_string(line[..<bar])
                if err_1 != nil {
                    t.fatalf("%s:%d: %v", name, n, err_1)
                }
                let c = strings::split(line[bar + 2..], "\t")
                cases = cases.appending(SveCase { enc: enc, text: strings::trim_space(c[0]), line: n })
                cols = cols.appending(c)
                n += 1
            }
        }
        {
            let err_2 = sc.err()
            if err_2 != nil {
                t.fatal(err_2)
            }
        }
        if cases.length() == 0 {
            t.fatalf("%s has no cases", name)
        }
        (cases, cols) = (cases, cols)
        return
    }()
    return (cases, cols)
}

// loadSVEPins reads the pinned forms in one syntax, "plan9" or "gnu".
function load_sve_pins(t: &testing::T, syntax: string) -> [SveCase] {
    let (cases, _) = load_sve_file(t, "sve" + syntax + "cases.txt")
    return cases
}

// loadSVECases reads the pins in one syntax and then the edge cases, which
// carry both syntaxes.
function load_sve_cases(t: &testing::T, syntax: string) -> [SveCase] {
    t.helper()
    let mutable cases = load_sve_pins(t, syntax)
    let (edges, cols) = load_sve_file(t, "sveedgecases.txt")
    for (i, e) in edges {
        if cols[i].length() != 2 {
            t.fatalf("sveedgecases.txt:%d: want a Go line and a GNU line", e.line)
        }
        e.text = strings::trim_space(cols[i][({string: integer}) { "plan9": 0, "gnu": 1 }[syntax]])
        cases = cases.appending(e)
    }
    return cases
}

// sveSpaceless is how the text is compared. Like decode_test.go it ignores
// spaces: MemExtend prints "[x1,x2]" where the tools print "[x1, x2]", and the
// Go assembler's testdata aligns its columns.
function sve_spaceless(s: string) -> string {
    return strings::join(strings::fields(s), "")
}

// sveRoundTrip decodes every case in one syntax and returns the cases that
// decoded to something else and the number that did not decode at all.
function sve_round_trip(t: &testing::T, syntax: string, cases: [SveCase]) -> ([string], integer) {
    let mutable wrong: [string] = nil
    _ = wrong
    let mutable undecodable: integer = 0
    _ = undecodable
    t.helper()
    for c in cases {
        let (inst, err) = decode(c.enc)
        if err != nil {
            undecodable += 1
            continue
        }
        let mutable got: string = ""
        when syntax is {
            "gnu" => {
                got = gnu_syntax(inst)
            }
            "plan9" => {
                got = go_syntax(inst, 0, nil, nil)
            }
        }
        if sve_spaceless(got) != sve_spaceless(c.text) {
            wrong = wrong.appending(fmt::sprintf("%x decoded as %q, want %q", c.enc, got, c.text))
        }
    }
    return (wrong, undecodable)
}

function test_sve_pins(t: &testing::T, syntax: string) {
    let cases = load_sve_cases(t, syntax)
    let (wrong, undecodable) = sve_round_trip(t, syntax, cases)
    for (i, w) in wrong {
        if i == 20 {
            t.errorf("... and %d more", wrong.length() - i)
            break
        }
        t.error(w)
    }
    t.logf("%s syntax: %d pinned encodings, %d round-tripped, %d wrong, %d undecodable", syntax, cases.length(), cases.length() - wrong.length() - undecodable, wrong.length(), undecodable)
    when {
        (SVE_DECODER_COMPLETE and (undecodable != 0)) => {
            t.errorf("%d pinned encodings are undecodable", undecodable)
        }
        (not SVE_DECODER_COMPLETE and (undecodable == 0)) => {
            t.errorf("every pinned encoding decodes: set sveDecoderComplete to true")
        }
    }
}

// TestSVEPinsGoSyntax checks the Go assembler syntax against the lines that
// cmd/asm's own tests pin.
export function test_sve_pins_go_syntax(t: &testing::T) {
    test_sve_pins(t, "plan9")
}

// TestSVEPinsGNUSyntax checks the GNU syntax against the text on which two
// independent disassemblers agree.
export function test_sve_pins_gnu_syntax(t: &testing::T) {
    test_sve_pins(t, "gnu")
}

// TestSVEPinsDecodeAsSVE checks that no pinned word is decoded as something that
// is not SVE. The stock decoder predates SVE, and a pattern in its table that
// matched an SVE word would shadow the SVE decoder. It must hold with and
// without a decoder, so it looks at the words and not at the text.
export function test_sve_pins_decode_as_sve(t: &testing::T) {
    for c in load_sve_cases(t, "plan9") {
        let (inst, err) = decode(c.enc)
        if err != nil {
            continue
        }
        if not sve_word((c.enc as [byte; 4]), c.text) {
            t.errorf("%x decoded as %v, which is not in the SVE encoding space", c.enc, inst)
        }
    }
}
