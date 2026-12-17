// Copyright 2024 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// S390xspec reads the Principles of Operation PDF Manual
// to collect instruction encoding details and writes those details to standard output
// in CSV format.
//
// Usage:
//
//	s390xspec z_Architecture_Principles_of_Operation.pdf > s390x.csv
//
// Each CSV line contains three fields:
//
//	instruction
//		The instruction heading, such as "BRANCH AND LINK".
//	mnemonic
//		The instruction mnemonics, such as "BAL R1,D2(X2,B2)".
//	encoding
//		The instruction encoding, a sequence of opcode and operands encoding in respective bit positions
//		such as operand@bitposition each separated by |
//		Ex: "45@0|R1@8|X2@12|B2@16|D2@20|"
//
// For more on the exact meaning of these fields, see the Principle of Operations IBM-Z Architecture PDF Manual.

module main

import bufio
import fmt
import log
import math
import os
import sort
import strconv
import strings
import "rsc.io/pdf"

export struct Inst {
    export name: string `json:"Name"`,
    export text: string `json:"Text"`,
    export enc: string `json:"Enc"`,
    export flags: string `json:"Flags"`,
}

let mutable stdout: &bufio::Writer

function main() {
    log::set_flags(0)
    log::set_prefix("s390xspec: ")
    if os::args.length() != 2 {
        fmt::fprintf(os::stderr, "usage: s390xspec file.pdf\n")
        os::exit(2)
    }
    let (f, err) = pdf::open(os::args[1])
    if err != nil {
        log::fatal(err)
    }
    let mutable all = ([Inst])::with_length(0)
    let mutable n = f.num_page()
    {
        let mutable page_num = 1
        while page_num <= n {
            let page = f.page(page_num)
            let t1 = get_page_content(page)
            if (t1.length() > 0) and match(t1[0], "Helvetica-Bold", 13.98, "Instructions Arranged by Name") {
                {
                    let mutable n_1 = page_num
                    while n_1 < (page_num + 24) {
                        let page_1 = f.page(n_1)
                        let table = parse_page(n_1, page_1)
                        all = all.extend(table)
                        n_1 += 1
                    }
                }
                break
            } else {
                page_num += 1
                continue
            }
            page_num += 1
        }
    }
    stdout = bufio::new_writer(os::stdout)
    for inst in all {
        if strings::contains(inst.name, "\x00I") {
            let r = (0x2190 as character)
            inst.name = strings::replace(inst.name, "\x00I", (r as string), -1)
        } else if strings::contains(inst.name, "I\x00") {
            let r_1 = (0x2192 as character)
            inst.name = strings::replace(inst.name, "I\x00", (r_1 as string), -1)
        }
        fmt::fprintf(stdout, "%q,%q,%q,%q\n", inst.name, inst.text, inst.enc, inst.flags)
    }
    stdout.flush()
}

// getPageContent gets the page content of a single PDF page
function get_page_content(p: pdf::Page) -> [pdf::Text] {
    let mutable text: [pdf::Text] = nil
    let content = p.content()
    for t in content.text {
        text = text.appending(t)
    }
    text = find_words(text)
    return text
}

// parsePage parses single PDF page and returns the instructions content
function parse_page(num: integer, p: pdf::Page) -> [Inst] {
    let mutable insts: [Inst] = nil
    let mutable text = get_page_content(p)
    loop {
        let mutable heading: string = ""
        let mutable mnemonic: string = ""
        let mutable format: string = ""
        while (text.length() > 0) and not (match(text[0], "Helvetica-Narrow", 8, "") and (match_x_cord(text[0], 73.9) or match_x_cord(text[0], 55.9))) {
            text = text[1..]
        }
        if text.length() == 0 {
            break
        }
        heading = text[0].s
        text = text[1..]
        while not (match_x_cord(text[0], 212.2) or match_x_cord(text[0], 230.1) or match_x_cord(text[0], 246.2) or match_x_cord(text[0], 264.2)) {
            heading += text[0].s
            if match(text[0], "Wingdings3", 0, "") {
                heading += text[1].s
                text = text[1..]
            }
            text = text[1..]
        }
        if strings::compare(heading, "DIAGNOSE") == 0 {
            text = text[1..]
            continue
        }
        let (_tmp, check, m) = check_heading(heading)
        heading = _tmp
        if check {
            mnemonic = m
        } else {
            mnemonic = text[0].s
            text = text[1..]
        }
        let index = strings::index(mnemonic, " ")
        if index != -1 {
            format = mnemonic[index + 1..]
            mnemonic = mnemonic[..<index]
        } else {
            format = text[0].s
        }
        text = text[1..]
        if strings::compare(format, "SS") == 0 {
            format += text[0].s
        }
        let (before, _, _) = strings::cut(format, " ")
        format = before
        while (text.length() > 0) and not (match(text[0], "Helvetica-Narrow", 8, "") and (match_x_cord(text[0], 350.82) or match_x_cord(text[0], 363.84) or match_x_cord(text[0], 332.82) or match_x_cord(text[0], 345.84))) {
            if text[0].x > 405.48 {
                break
            }
            text = text[1..]
        }
        let flags = text[0].s
        while (text.length() > 0) and not (match(text[0], "Helvetica-Narrow", 8, "") and ((match_x_cord(text[0], 481.7) and (not match_x_cord(text[1], 496.1))) or match_x_cord(text[0], 496.1) or (match_x_cord(text[0], 499.6) and (not match_x_cord(text[1], 514))) or (match_x_cord(text[0], 514)))) {
            text = text[1..]
        }
        if text.length() == 0 {
            break
        }
        let mutable opcode = text[0].s
        let (b1, b2, _) = strings::cut(opcode, " ")
        if match_x_cord(text[0], 481.7) or match_x_cord(text[0], 499.6) {
            opcode = b2
        } else {
            opcode = b1
        }
        if strings::compare(text[0].s, b1) == 0 {
            text = text[2..]
        } else {
            text = text[1..]
        }
        let (mnemonic1, encoding) = frame_mnemonic(mnemonic, format, opcode)
        while match(text[0], "Helvetica-Narrow", 5.1, "") {
            text = text[1..]
        }
        if match(text[0], "Helvetica-Oblique", 9, "") {
            text = text[2..]
            insts = insts.appending(Inst { name: heading, text: mnemonic1, enc: encoding, flags: flags })
            continue
        }
        if strings::has_prefix(text[0].s, "(") {
            let y123 = text[0].y
            while (text[0].y == y123) and not match_x_cord(text[0], 5.1) {
                heading += text[0].s
                text = text[1..]
            }
        } else if not (math::abs(text[0].y - text[1].y) < 0.3) {
            heading += " " + text[0].s
            text = text[1..]
        }
        insts = insts.appending(Inst { name: heading, text: mnemonic1, enc: encoding, flags: flags })
        if match(text[0], "Helvetica-Oblique", 9, "") {
            break
        }
    }
    return insts
}

function check_heading(mutable heading: string) -> (string, boolean, string) {
    let substr = ([string]) { "ALSI", "ALGSI", "CHRL", "CGHRL", "CUXTR", "IEXTR", "RXSBG", "RISBLG", "VERIM", "VPSOP" }
    let mutable b = false
    for s in substr {
        let r1 = strings::index(heading, s)
        if r1 != -1 {
            heading = heading[..<r1 - 1]
            b = true
            return (heading, b, s)
        }
    }
    return (heading, b, "")
}

function frame_mnemonic(mnemonic: string, format: string, opcode: string) -> (string, string) {
    let mutable mn: string = ""
    let mutable enc: string = ""
    when format is {
        "E" => {
            (mn, enc) = mnemonic_e(mnemonic, opcode)
        }
        "I" => {
            (mn, enc) = mnemonic_i(mnemonic, opcode)
        }
        "IE" => {
            (mn, enc) = mnemonic_ie(mnemonic, opcode)
        }
        "MII" => {
            (mn, enc) = mnemonic_mii(mnemonic, opcode)
        }
        "RI-a" | "RI-b" | "RI-c" => {
            (mn, enc) = mnemonic_ri(mnemonic, format, opcode)
        }
        "RIE-a" | "RIE-b" | "RIE-c" | "RIE-d" | "RIE-e" | "RIE-f" | "RIE-g" => {
            (mn, enc) = mnemonic_rie(mnemonic, format, opcode)
        }
        "RIL-a" | "RIL-b" | "RIL-c" => {
            (mn, enc) = mnemonic_ril(mnemonic, format, opcode)
        }
        "RIS" => {
            (mn, enc) = mnemonic_ris(mnemonic, opcode)
        }
        "RR" => {
            (mn, enc) = mnemonic_rr(mnemonic, opcode)
        }
        "RRD" => {
            (mn, enc) = mnemonic_rrd(mnemonic, opcode)
        }
        "RRE" => {
            (mn, enc) = mnemonic_rre(mnemonic, opcode)
        }
        "RRF-a" | "RRF-b" | "RRF-c" | "RRF-d" | "RRF-e" => {
            (mn, enc) = mnemonic_rrf(mnemonic, format, opcode)
        }
        "RRS" => {
            (mn, enc) = mnemonic_rrs(mnemonic, opcode)
        }
        "RS-a" | "RS-b" => {
            (mn, enc) = mnemonic_rs(mnemonic, format, opcode)
        }
        "RSI" => {
            (mn, enc) = mnemonic_rsi(mnemonic, opcode)
        }
        "RSL-a" | "RSL-b" => {
            (mn, enc) = mnemonic_rsl(mnemonic, format, opcode)
        }
        "RSY-a" | "RSY-b" => {
            (mn, enc) = mnemonic_rsy(mnemonic, format, opcode)
        }
        "RX-a" | "RX-b" => {
            (mn, enc) = mnemonic_rx(mnemonic, format, opcode)
        }
        "RXE" => {
            (mn, enc) = mnemonic_rxe(mnemonic, opcode)
        }
        "RXF" => {
            (mn, enc) = mnemonic_rxf(mnemonic, opcode)
        }
        "RXY-a" | "RXY-b" => {
            (mn, enc) = mnemonic_rxy(mnemonic, format, opcode)
        }
        "S" => {
            (mn, enc) = mnemonic_s(mnemonic, opcode)
        }
        "SI" => {
            (mn, enc) = mnemonic_si(mnemonic, opcode)
        }
        "SIL" => {
            (mn, enc) = mnemonic_sil(mnemonic, opcode)
        }
        "SIY" => {
            (mn, enc) = mnemonic_siy(mnemonic, opcode)
        }
        "SMI" => {
            (mn, enc) = mnemonic_smi(mnemonic, opcode)
        }
        "SS-a" | "SS-b" | "SS-c" | "SS-d" | "SS-e" | "SS-f" => {
            (mn, enc) = mnemonic_ss(mnemonic, format, opcode)
        }
        "SSE" => {
            (mn, enc) = mnemonic_sse(mnemonic, opcode)
        }
        "SSF" => {
            (mn, enc) = mnemonic_ssf(mnemonic, opcode)
        }
        "VRI-a" | "VRI-b" | "VRI-c" | "VRI-d" | "VRI-e" | "VRI-f" | "VRI-g" | "VRI-h" | "VRI-i" => {
            (mn, enc) = mnemonic_vri(mnemonic, format, opcode)
        }
        "VRR-a" | "VRR-b" | "VRR-c" | "VRR-d" | "VRR-e" | "VRR-f" | "VRR-g" | "VRR-h" | "VRR-i" | "VRR-j" | "VRR-k" => {
            (mn, enc) = mnemonic_vrr(mnemonic, format, opcode)
        }
        "VRS-a" | "VRS-b" | "VRS-c" | "VRS-d" => {
            (mn, enc) = mnemonic_vrs(mnemonic, format, opcode)
        }
        "VRV" => {
            (mn, enc) = mnemonic_vrv(mnemonic, opcode)
        }
        "VRX" => {
            (mn, enc) = mnemonic_vrx(mnemonic, opcode)
        }
        "VSI" => {
            (mn, enc) = mnemonic_vsi(mnemonic, opcode)
        }
        _ => {
            mn = mnemonic
        }
    }
    return (mn, enc)
}

function mnemonic_e(mnemonic: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    let (val, _) = strconv::parse_uint(opcode, 16, 16)
    let str = strconv::itoa((val as integer))
    enc = str + "@0|??@16"
    return (mnemonic, enc)
}

function mnemonic_i(mutable mnemonic: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    mnemonic += " I"
    let (val, _) = strconv::parse_uint(opcode, 16, 16)
    let str = strconv::itoa((val as integer))
    enc = str + "@0|I@8|??@16"
    return (mnemonic, enc)
}

function mnemonic_ie(mutable mnemonic: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    mnemonic += " I1,I2"
    let (val, _) = strconv::parse_uint(opcode, 16, 16)
    let str = strconv::itoa((val as integer))
    enc = str + "@0|//@16|I1@24|I2@28|??@32"
    return (mnemonic, enc)
}

function mnemonic_mii(mutable mnemonic: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    mnemonic += " M1,RI2,RI3"
    let (val, _) = strconv::parse_uint(opcode, 16, 16)
    let str = strconv::itoa((val as integer))
    enc = str + "@0|M1@8|RI2@12|RI3@24|??@48"
    return (mnemonic, enc)
}

function mnemonic_ri(mutable mnemonic: string, format: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    let (val1, _) = strconv::parse_uint(opcode[..<2], 16, 16)
    let str1 = strconv::itoa((val1 as integer))
    let (val2, _) = strconv::parse_uint(opcode[2..<3], 16, 16)
    let str2 = strconv::itoa((val2 as integer))
    when format is {
        "RI-a" => {
            mnemonic += " R1,I2"
            enc = str1 + "@0|R1@8|" + str2 + "@12|I2@16|??@32"
        }
        "RI-b" => {
            mnemonic += " R1,RI2"
            enc = str1 + "@0|R1@8|" + str2 + "@12|RI2@16|??@32"
        }
        "RI-c" => {
            mnemonic += " M1,RI2"
            enc = str1 + "@0|M1@8|" + str2 + "@12|RI2@16|??@32"
        }
    }
    return (mnemonic, enc)
}

function mnemonic_rie(mutable mnemonic: string, format: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    let (val1, _) = strconv::parse_uint(opcode[..<2], 16, 16)
    let str1 = strconv::itoa((val1 as integer))
    let (val2, _) = strconv::parse_uint(opcode[2..], 16, 16)
    let str2 = strconv::itoa((val2 as integer))
    when format is {
        "RIE-a" => {
            mnemonic += " R1,I2,M3"
            enc = str1 + "@0|R1@8|//@12|I2@16|M3@32|//@36|" + str2 + "@40|??@48"
        }
        "RIE-b" => {
            mnemonic += " R1,R2,M3,RI4"
            enc = str1 + "@0|R1@8|R2@12|RI4@16|M3@32|//@36|" + str2 + "@40|??@48"
        }
        "RIE-c" => {
            mnemonic += " R1,I2,M3,RI4"
            enc = str1 + "@0|R1@8|M3@12|RI4@16|I2@32|" + str2 + "@40|??@48"
        }
        "RIE-d" => {
            mnemonic += " R1,R3,I2"
            enc = str1 + "@0|R1@8|R3@12|I2@16|//@32|" + str2 + "@40|??@48"
        }
        "RIE-e" => {
            mnemonic += " R1,R3,RI2"
            enc = str1 + "@0|R1@8|R3@12|RI2@16|//@32|" + str2 + "@40|??@48"
        }
        "RIE-f" => {
            mnemonic += " R1,R2,I3,I4,I5"
            enc = str1 + "@0|R1@8|R2@12|I3@16|I4@24|I5@32|" + str2 + "@40|??@48"
        }
        "RIE-g" => {
            mnemonic += " R1,I2,M3"
            enc = str1 + "@0|R1@8|M3@12|I2@16|//@32|" + str2 + "@40|??@48"
        }
    }
    return (mnemonic, enc)
}

function mnemonic_ril(mutable mnemonic: string, format: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    let (val1, _) = strconv::parse_uint(opcode[..<2], 16, 16)
    let str1 = strconv::itoa((val1 as integer))
    let (val2, _) = strconv::parse_uint(opcode[2..], 16, 16)
    let str2 = strconv::itoa((val2 as integer))
    when format is {
        "RIL-a" => {
            mnemonic += " R1,I2"
            enc = str1 + "@0|R1@8|" + str2 + "@12|I2@16|??@48"
        }
        "RIL-b" => {
            mnemonic += " R1,RI2"
            enc = str1 + "@0|R1@8|" + str2 + "@12|RI2@16|??@48"
        }
        "RIL-c" => {
            mnemonic += " M1,RI2"
            enc = str1 + "@0|M1@8|" + str2 + "@12|RI2@16|??@48"
        }
    }
    return (mnemonic, enc)
}

function mnemonic_ris(mutable mnemonic: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    let (val1, _) = strconv::parse_uint(opcode[..<2], 16, 16)
    let str1 = strconv::itoa((val1 as integer))
    let (val2, _) = strconv::parse_uint(opcode[2..], 16, 16)
    let str2 = strconv::itoa((val2 as integer))
    mnemonic += " R1,I2,M3,D4(B4)"
    enc = str1 + "@0|R1@8|M3@12|B4@16|D4@20|I2@32|" + str2 + "@40|??@48"
    return (mnemonic, enc)
}

function mnemonic_rr(mutable mnemonic: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    let (val, _) = strconv::parse_uint(opcode, 16, 16)
    let str = strconv::itoa((val as integer))
    when mnemonic is {
        "BCR" => {
            mnemonic += " M1,R2"
            enc = str + "@0|M1@8|R2@12|??@16"
        }
        "SPM" => {
            mnemonic += " R1"
            enc = str + "@0|R1@8|//@12|??@16"
        }
        _ => {
            mnemonic += " R1,R2"
            enc = str + "@0|R1@8|R2@12|??@16"
        }
    }
    return (mnemonic, enc)
}

function mnemonic_rrd(mutable mnemonic: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    mnemonic += " R1,R3,R2"
    let (val, _) = strconv::parse_uint(opcode, 16, 16)
    let str = strconv::itoa((val as integer))
    enc = str + "@0|R1@16|//@20|R3@24|R2@28|??@32"
    return (mnemonic, enc)
}

function mnemonic_rre(mutable mnemonic: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    let (val, _) = strconv::parse_uint(opcode, 16, 16)
    let str = strconv::itoa((val as integer))
    when mnemonic is {
        "LZER" | "LZDR" | "LZXR" | "EFPC" | "EPAR" | "EPAIR" | "ESEA" | "ESAIR" | "ESAR" | "ETND" | "IAC" | "IPM" | "MSTA" | "PTF" | "SFASR" | "SFPC" | "SSAR" | "SSAIR" => {
            mnemonic += " R1"
            enc = str + "@0|//@16|R1@24|//@28|??@32"
        }
        "NNPA" | "PALB" | "PCC" | "PCKMO" => {
            enc = str + "@0|//@16|??@32"
        }
        _ => {
            mnemonic += " R1,R2"
            enc = str + "@0|//@16|R1@24|R2@28|??@32"
        }
    }
    return (mnemonic, enc)
}

function mnemonic_rrf(mutable mnemonic: string, format: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    let (val, _) = strconv::parse_uint(opcode, 16, 16)
    let str = strconv::itoa((val as integer))
    when format is {
        "RRF-a" => {
            when mnemonic is {
                "SELR" | "SELGR" | "SELFHR" | "IPTE" | "AXTRA" | "ADTRA" | "DDTRA" | "DXTRA" | "MDTRA" | "MXTRA" | "SDTRA" | "SXTRA" => {
                    mnemonic += " R1,R2,R3,M4"
                    enc = str + "@0|R3@16|M4@20|R1@24|R2@28|??@32"
                }
                _ => {
                    mnemonic += " R1,R2,R3"
                    enc = str + "@0|R3@16|//@20|R1@24|R2@28|??@32"
                }
            }
        }
        "RRF-b" => {
            when mnemonic is {
                "CRDTE" | "IDTE" | "LPTEA" | "RDP" | "DIEBR" | "DIDBR" | "QADTR" | "QAXTR" | "RRDTR" | "RRXTR" => {
                    mnemonic += " R1,R3,R2,M4"
                    enc = str + "@0|R3@16|M4@20|R1@24|R2@28|??@32"
                }
                _ => {
                    mnemonic += " R1,R3,R2"
                    enc = str + "@0|R3@16|//@20|R1@24|R2@28|??@32"
                }
            }
        }
        "RRF-c" => {
            mnemonic += " R1,R2,M3"
            enc = str + "@0|M3@16|//@20|R1@24|R2@28|??@32"
        }
        "RRF-d" => {
            mnemonic += " R1,R2,M4"
            enc = str + "@0|//@16|M4@20|R1@24|R2@28|??@32"
        }
        "RRF-e" => {
            when mnemonic is {
                "CXFBRA" | "CXFTR" | "CDFBRA" | "CDFTR" | "CEFBRA" | "CXGBRA" | "CXGTRA" | "CDGBRA" | "CDGTRA" | "CEGBRA" | "CXLFBR" | "CXLFTR" | "CDLFBR" | "CDLFTR" | "CELFBR" | "CXLGBR" | "CXLGTR" | "CDLGBR" | "CDLGTR" | "CELGBR" | "CFXBRA" | "CGXBRA" | "CFXTR" | "CGXTRA" | "CFDBRA" | "CGDBRA" | "CFDTR" | "CGDTRA" | "CFEBRA" | "CGEBRA" | "CLFEBR" | "CLFDBR" | "CLFXBR" | "CLGEBR" | "CLGDBR" | "CLGXBR" | "CLFXTR" | "CLFDTR" | "CLGXTR" | "CLGDTR" | "FIEBRA" | "FIDBRA" | "FIXBRA" | "FIDTR" | "FIXTR" | "LDXBRA" | "LEDBRA" | "LEXBRA" | "LEDTR" | "LDXTR" => {
                    mnemonic += " R1,M3,R2,M4"
                    enc = str + "@0|M3@16|M4@20|R1@24|R2@28|??@32"
                }
                _ => {
                    mnemonic += " R1,M3,R2"
                    enc = str + "@0|M3@16|//@20|R1@24|R2@28|??@32"
                }
            }
        }
    }
    return (mnemonic, enc)
}

function mnemonic_rrs(mutable mnemonic: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    mnemonic += " R1,R2,M3,D4(B4)"
    let (val1, _) = strconv::parse_uint(opcode[..<2], 16, 16)
    let str1 = strconv::itoa((val1 as integer))
    let (val2, _) = strconv::parse_uint(opcode[2..], 16, 16)
    let str2 = strconv::itoa((val2 as integer))
    enc = str1 + "@0|R1@8|R2@12|B4@16|D4@20|M3@32|//@36|" + str2 + "@40|??@48"
    return (mnemonic, enc)
}

function mnemonic_rs(mutable mnemonic: string, format: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    let (val, _) = strconv::parse_uint(opcode, 16, 16)
    let str = strconv::itoa((val as integer))
    when format is {
        "RS-a" => {
            when mnemonic is {
                "SLDA" | "SLDL" | "SLA" | "SLL" | "SRA" | "SRDA" | "SRDL" | "SRL" => {
                    mnemonic += " R1,D2(B2)"
                    enc = str + "@0|R1@8|//@12|B2@16|D2@20|??@32"
                }
                _ => {
                    mnemonic += " R1,R3,D2(B2)"
                    enc = str + "@0|R1@8|R3@12|B2@16|D2@20|??@32"
                }
            }
        }
        "RS-b" => {
            mnemonic += " R1,M3,D2(B2)"
            enc = str + "@0|R1@8|M3@12|B2@16|D2@20|??@32"
        }
    }
    return (mnemonic, enc)
}

function mnemonic_rsi(mutable mnemonic: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    mnemonic += " R1,R3,RI2"
    let (val, _) = strconv::parse_uint(opcode, 16, 16)
    let str = strconv::itoa((val as integer))
    enc = str + "@0|R1@8|R3@12|RI2@16|??@32"
    return (mnemonic, enc)
}

function mnemonic_rsl(mutable mnemonic: string, format: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    let (val1, _) = strconv::parse_uint(opcode[..<2], 16, 16)
    let str1 = strconv::itoa((val1 as integer))
    let (val2, _) = strconv::parse_uint(opcode[2..], 16, 16)
    let str2 = strconv::itoa((val2 as integer))
    when format is {
        "RSL-a" => {
            mnemonic += " D1(L1,B1)"
            enc = str1 + "@0|L1@8|//@12|B1@16|D1@20|//@32|" + str2 + "@40|??@48"
        }
        "RSL-b" => {
            mnemonic += " R1,D2(L2,B2),M3"
            enc = str1 + "@0|L2@8|B2@16|D2@20|R1@32|M3@36|" + str2 + "@40|??@48"
        }
    }
    return (mnemonic, enc)
}

function mnemonic_rsy(mutable mnemonic: string, format: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    let (val1, _) = strconv::parse_uint(opcode[..<2], 16, 16)
    let str1 = strconv::itoa((val1 as integer))
    let (val2, _) = strconv::parse_uint(opcode[2..], 16, 16)
    let str2 = strconv::itoa((val2 as integer))
    when format is {
        "RSY-a" => {
            mnemonic += " R1,R3,D2(B2)"
            enc = str1 + "@0|R1@8|R3@12|B2@16|D2@20|" + str2 + "@40|??@48"
        }
        "RSY-b" => {
            when mnemonic is {
                "LOC" | "LOCFH" | "LOCG" | "STOCFH" | "STOC" | "STOCG" => {
                    mnemonic += " R1,D2(B2),M3"
                }
                _ => {
                    mnemonic += " R1,M3,D2(B2)"
                }
            }
            enc = str1 + "@0|R1@8|M3@12|B2@16|D2@20|" + str2 + "@40|??@48"
        }
    }
    return (mnemonic, enc)
}

function mnemonic_rx(mutable mnemonic: string, format: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    let (val, _) = strconv::parse_int(opcode, 16, 16)
    let str = strconv::itoa((val as integer))
    when format is {
        "RX-a" => {
            mnemonic += " R1,D2(X2,B2)"
            enc = str + "@0|R1@8|X2@12|B2@16|D2@20|??@32"
        }
        "RX-b" => {
            mnemonic += " M1,D2(X2,B2)"
            enc = str + "@0|M1@8|X2@12|B2@16|D2@20|??@32"
        }
    }
    return (mnemonic, enc)
}

function mnemonic_rxe(mutable mnemonic: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    let (val1, _) = strconv::parse_uint(opcode[..<2], 16, 16)
    let str1 = strconv::itoa((val1 as integer))
    let (val2, _) = strconv::parse_uint(opcode[2..], 16, 16)
    let str2 = strconv::itoa((val2 as integer))
    when mnemonic is {
        "LCBB" => {
            mnemonic += " R1,D2(X2,B2),M3"
            enc = str1 + "@0|R1@8|X2@12|B2@16|D2@20|M3@32|//@36|" + str2 + "@40|??@48"
        }
        _ => {
            mnemonic += " R1,D2(X2,B2)"
            enc = str1 + "@0|R1@8|X2@12|B2@16|D2@20|//@32|" + str2 + "@40|??@48"
        }
    }
    return (mnemonic, enc)
}

function mnemonic_rxf(mutable mnemonic: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    mnemonic += " R1,R3,D2(X2,B2)"
    let (val1, _) = strconv::parse_uint(opcode[..<2], 16, 16)
    let str1 = strconv::itoa((val1 as integer))
    let (val2, _) = strconv::parse_uint(opcode[2..], 16, 16)
    let str2 = strconv::itoa((val2 as integer))
    enc = str1 + "@0|R3@8|X2@12|B2@16|D2@20|R1@32|//@36|" + str2 + "@40|??@48"
    return (mnemonic, enc)
}

function mnemonic_rxy(mutable mnemonic: string, format: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    let (val1, _) = strconv::parse_uint(opcode[..<2], 16, 16)
    let str1 = strconv::itoa((val1 as integer))
    let (val2, _) = strconv::parse_uint(opcode[2..], 16, 16)
    let str2 = strconv::itoa((val2 as integer))
    when format is {
        "RXY-a" => {
            mnemonic += " R1,D2(X2,B2)"
            enc = str1 + "@0|R1@8|X2@12|B2@16|D2@20|" + str2 + "@40|??@48"
        }
        "RXY-b" => {
            mnemonic += " M1,D2(X2,B2)"
            enc = str1 + "@0|M1@8|X2@12|B2@16|D2@20|" + str2 + "@40|??@48"
        }
    }
    return (mnemonic, enc)
}

function mnemonic_s(mutable mnemonic: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    let (val, _) = strconv::parse_uint(opcode, 16, 16)
    let str = strconv::itoa((val as integer))
    when mnemonic is {
        "PTLB" | "TEND" | "XSCH" | "CSCH" | "HSCH" | "IPK" | "RCHP" | "RSCH" | "SAL" | "SCHM" => {
            enc = str + "@0|//@16|??@32"
        }
        _ => {
            mnemonic += " D2(B2)"
            enc = str + "@0|B2@16|D2@20|??@32"
        }
    }
    return (mnemonic, enc)
}

function mnemonic_si(mutable mnemonic: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    let (val, _) = strconv::parse_uint(opcode, 16, 16)
    let str = strconv::itoa((val as integer))
    when mnemonic is {
        "TS" | "SSM" | "LPSW" => {
            mnemonic += " D1(B1)"
        }
        _ => {
            mnemonic += " D1(B1),I2"
        }
    }
    enc = str + "@0|I2@8|B1@16|D1@20|??@32"
    return (mnemonic, enc)
}

function mnemonic_sil(mutable mnemonic: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    mnemonic += " D1(B1),I2"
    let (val, _) = strconv::parse_uint(opcode, 16, 16)
    let str = strconv::itoa((val as integer))
    enc = str + "@0|B1@16|D1@20|I2@32|??@48"
    return (mnemonic, enc)
}

function mnemonic_siy(mutable mnemonic: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    let (val1, _) = strconv::parse_uint(opcode[..<2], 16, 16)
    let str1 = strconv::itoa((val1 as integer))
    let (val2, _) = strconv::parse_uint(opcode[2..], 16, 16)
    let str2 = strconv::itoa((val2 as integer))
    when mnemonic is {
        "LPSWEY" => {
            mnemonic += " D1(B1)"
            enc = str1 + "@0|//@8|B1@16|D1@20|" + str2 + "@40|??@48"
        }
        _ => {
            mnemonic += " D1(B1),I2"
            enc = str1 + "@0|I2@8|B1@16|D1@20|" + str2 + "@40|??@48"
        }
    }
    return (mnemonic, enc)
}

function mnemonic_smi(mutable mnemonic: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    mnemonic += " M1,RI2,D3(B3)"
    let (val, _) = strconv::parse_uint(opcode, 16, 16)
    let str = strconv::itoa((val as integer))
    enc = str + "@0|M1@8|//@12|B3@16|D3@20|RI2@32|??@48"
    return (mnemonic, enc)
}

function mnemonic_ss(mutable mnemonic: string, format: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    let (val, _) = strconv::parse_uint(opcode, 16, 16)
    let str = strconv::itoa((val as integer))
    when format is {
        "SS-a" => {
            mnemonic += " D1(L1,B1),D2(B2)"
            enc = str + "@0|L1@8|B1@16|D1@20|B2@32|D2@36|??@48"
        }
        "SS-b" => {
            mnemonic += " D1(L1,B1),D2(L2,B2)"
            enc = str + "@0|L1@8|L2@12|B1@16|D1@20|B2@32|D2@36|??@48"
        }
        "SS-c" => {
            mnemonic += " D1(L1,B1),D2(B2),I3"
            enc = str + "@0|L1@8|I3@12|B1@16|D1@20|B2@32|D2@36|??@48"
        }
        "SS-d" => {
            mnemonic += " D1(R1,B1),D2(B2),R3"
            enc = str + "@0|R1@8|R3@12|B1@16|D1@20|B2@32|D2@36|??@48"
        }
        "SS-e" => {
            when mnemonic is {
                "LMD" => {
                    mnemonic += " R1,R3,D2(B2),D4(B4)"
                }
                _ => {
                    mnemonic += " R1,D2(B2),R3,D4(B4)"
                }
            }
            enc = str + "@0|R1@8|R3@12|B2@16|D2@20|B4@32|D4@36|??@48"
        }
        "SS-f" => {
            mnemonic += " D1(B1),D2(L2,B2)"
            enc = str + "@0|L2@8|B1@16|D1@20|B2@32|D2@36|??@48"
        }
    }
    return (mnemonic, enc)
}

function mnemonic_sse(mutable mnemonic: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    mnemonic += " D1(B1),D2(B2)"
    let (val, _) = strconv::parse_uint(opcode, 16, 16)
    let str = strconv::itoa((val as integer))
    enc = str + "@0|B1@16|D1@20|B2@32|D2@36|??@48"
    return (mnemonic, enc)
}

function mnemonic_ssf(mutable mnemonic: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    let (val1, _) = strconv::parse_uint(opcode[..<2], 16, 16)
    let str1 = strconv::itoa((val1 as integer))
    let (val2, _) = strconv::parse_uint(opcode[2..], 16, 16)
    let str2 = strconv::itoa((val2 as integer))
    when mnemonic is {
        "LPD" | "LPDG" => {
            mnemonic += " R3,D1(B1),D2(B2)"
        }
        _ => {
            mnemonic += " D1(B1),D2(B2),R3"
        }
    }
    enc = str1 + "@0|R3@8|" + str2 + "@12|B1@16|D1@20|B2@32|D2@36|??@48"
    return (mnemonic, enc)
}

function mnemonic_vri(mutable mnemonic: string, format: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    let (val1, _) = strconv::parse_uint(opcode[..<2], 16, 16)
    let str1 = strconv::itoa((val1 as integer))
    let (val2, _) = strconv::parse_uint(opcode[2..], 16, 16)
    let str2 = strconv::itoa((val2 as integer))
    when format is {
        "VRI-a" => {
            if strings::contains(mnemonic, "VGBM") {
                mnemonic += " V1,I2"
                enc = str1 + "@0|V1@8|//@12|I2@16|//@32|RXB@36|" + str2 + "@40|??@48"
            } else {
                mnemonic += " V1,I2,M3"
                enc = str1 + "@0|V1@8|//@12|I2@16|M3@32|RXB@36|" + str2 + "@40|??@48"
            }
        }
        "VRI-b" => {
            mnemonic += " V1,I2,I3,M4"
            enc = str1 + "@0|V1@8|//@12|I2@16|I3@24|M4@32|RXB@36|" + str2 + "@40|??@48"
        }
        "VRI-c" => {
            mnemonic += " V1,V3,I2,M4"
            enc = str1 + "@0|V1@8|V3@12|I2@16|M4@32|RXB@36|" + str2 + "@40|??@48"
        }
        "VRI-d" => {
            if strings::contains(mnemonic, "VERIM") {
                mnemonic += " V1,V2,V3,I4,M5"
                enc = str1 + "@0|V1@8|V2@12|V3@16|//@20|I4@24|M5@32|RXB@36|" + str2 + "@40|??@48"
            } else {
                mnemonic += " V1,V2,V3,I4"
                enc = str1 + "@0|V1@8|V2@12|V3@16|//@20|I4@24|//@32|RXB@36|" + str2 + "@40|??@48"
            }
        }
        "VRI-e" => {
            mnemonic += " V1,V2,I3,M4,M5"
            enc = str1 + "@0|V1@8|V2@12|I3@16|M5@28|M4@32|RXB@36|" + str2 + "@40|??@48"
        }
        "VRI-f" => {
            mnemonic += " V1,V2,V3,I4,M5"
            enc = str1 + "@0|V1@8|V2@12|V3@16|//@20|M5@24|I4@28|RXB@36|" + str2 + "@40|??@48"
        }
        "VRI-g" => {
            mnemonic += " V1,V2,I3,I4,M5"
            enc = str1 + "@0|V1@8|V2@12|I4@16|M5@24|I3@28|RXB@36|" + str2 + "@40|??@48"
        }
        "VRI-h" => {
            mnemonic += " V1,I2,I3"
            enc = str1 + "@0|V1@8|//@12|I2@16|I3@32|RXB@36|" + str2 + "@40|??@48"
        }
        "VRI-i" => {
            mnemonic += " V1,R2,I3,M4"
            enc = str1 + "@0|V1@8|R2@12|//@16|M4@24|I3@28|RXB@36|" + str2 + "@40|??@48"
        }
    }
    return (mnemonic, enc)
}

function mnemonic_vrr(mutable mnemonic: string, format: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    let (val1, _) = strconv::parse_uint(opcode[..<2], 16, 16)
    let str1 = strconv::itoa((val1 as integer))
    let (val2, _) = strconv::parse_uint(opcode[2..], 16, 16)
    let str2 = strconv::itoa((val2 as integer))
    when format is {
        "VRR-a" => {
            when mnemonic is {
                "VLR" | "VTM" => {
                    mnemonic += " V1,V2"
                    enc = str1 + "@0|V1@8|V2@12|//@16|RXB@36|" + str2 + "@40|??@48"
                }
                "VSEG" | "VUPH" | "VUPLH" | "VUPL" | "VUPLL" | "VCLZ" | "VCTZ" | "VEC" | "VECL" | "VLC" | "VLP" | "VPOPCT" => {
                    mnemonic += " V1,V2,M3"
                    enc = str1 + "@0|V1@8|V2@12|//@16|M3@32|RXB@36|" + str2 + "@40|??@48"
                }
                "VISTR" => {
                    mnemonic += " V1,V2,M3,M5"
                    enc = str1 + "@0|V1@8|V2@12|//@16|M5@24|//@28|M3@32|RXB@36|" + str2 + "@40|??@48"
                }
                "WFC" | "WFK" | "VFLL" | "VFSQ" | "VCLFNH" | "VCLFNL" | "VCFN" | "VCNF" => {
                    mnemonic += " V1,V2,M3,M4"
                    enc = str1 + "@0|V1@8|V2@12|//@16|M4@28|M3@32|RXB@36|" + str2 + "@40|??@48"
                }
                "VCFPS" | "VCDG" | "VCDLG" | "VCGD" | "VCFPL" | "VCSFP" | "VCLFP" | "VCLGD" | "VFI" | "VFLR" | "VFPSO" => {
                    mnemonic += " V1,V2,M3,M4,M5"
                    enc = str1 + "@0|V1@8|V2@12|//@16|M5@24|M4@28|M3@32|RXB@36|" + str2 + "@40|??@48"
                }
            }
        }
        "VRR-b" => {
            when mnemonic is {
                "VSCSHP" => {
                    mnemonic += " V1,V2,V3"
                    enc = str1 + "@0|V1@8|V2@12|V3@16|//@20|RXB@36|" + str2 + "@40|??@48"
                }
                _ => {
                    mnemonic += " V1,V2,V3,M4,M5"
                    enc = str1 + "@0|V1@8|V2@12|V3@16|//@20|M5@24|//@28|M4@32|RXB@36|" + str2 + "@40|??@48"
                }
            }
        }
        "VRR-c" => {
            when mnemonic is {
                "VFA" | "VFD" | "VFM" | "VFS" | "VCRNF" => {
                    mnemonic += " V1,V2,V3,M4,M5"
                    enc = str1 + "@0|V1@8|V2@12|V3@16|//@20|M5@28|M4@32|RXB@36|" + str2 + "@40|??@48"
                }
                "VFCE" | "VFCH" | "VFCHE" | "VFMAX" | "VFMIN" => {
                    mnemonic += " V1,V2,V3,M4,M5,M6"
                    enc = str1 + "@0|V1@8|V2@12|V3@16|//@20|M6@24|M5@28|M4@32|RXB@36|" + str2 + "@40|??@48"
                }
                "VBPERM" | "VN" | "VNC" | "VCKSM" | "VX" | "VNN" | "VNO" | "VNX" | "VO" | "VOC" | "VSL" | "VSLB" | "VSRA" | "VSRAB" | "VSRL" | "VSRLB" => {
                    mnemonic += " V1,V2,V3"
                    enc = str1 + "@0|V1@8|V2@12|V3@16|//@20|RXB@36|" + str2 + "@40|??@48"
                }
                _ => {
                    mnemonic += " V1,V2,V3,M4"
                    enc = str1 + "@0|V1@8|V2@12|V3@16|//@20|M4@32|RXB@36|" + str2 + "@40|??@48"
                }
            }
        }
        "VRR-d" => {
            when mnemonic is {
                "VMSL" | "VSTRC" | "VSTRS" => {
                    mnemonic += " V1,V2,V3,V4,M5,M6"
                    enc = str1 + "@0|V1@8|V2@12|V3@16|M5@20|M6@24|//@28|V4@32|RXB@36|" + str2 + "@40|??@48"
                }
                _ => {
                    mnemonic += " V1,V2,V3,V4,M5"
                    enc = str1 + "@0|V1@8|V2@12|V3@16|M5@20|//@24|V4@32|RXB@36|" + str2 + "@40|??@48"
                }
            }
        }
        "VRR-e" => {
            when mnemonic is {
                "VPERM" | "VSEL" => {
                    mnemonic += " V1,V2,V3,V4"
                    enc = str1 + "@0|V1@8|V2@12|V3@16|//@20|V4@32|RXB@36|" + str2 + "@40|??@48"
                }
                _ => {
                    mnemonic += " V1,V2,V3,V4,M5,M6"
                    enc = str1 + "@0|V1@8|V2@12|V3@16|M6@20|//@24|M5@28|V4@32|RXB@36|" + str2 + "@40|??@48"
                }
            }
        }
        "VRR-f" => {
            mnemonic += " V1,R2,R3"
            enc = str1 + "@0|V1@8|R2@12|R3@16|//@20|RXB@36|" + str2 + "@40|??@48"
        }
        "VRR-g" => {
            mnemonic += " V1"
            enc = str1 + "@0|//@8|V1@12|//@16|RXB@36|" + str2 + "@40|??@48"
        }
        "VRR-h" => {
            mnemonic += " V1,V2,M3"
            enc = str1 + "@0|//@8|V1@12|V2@16|//@20|M3@24|//@28|RXB@36|" + str2 + "@40|??@48"
        }
        "VRR-i" => {
            mnemonic += " R1,V2,M3,M4"
            enc = str1 + "@0|R1@8|V2@12|//@16|M3@24|M4@28|//@32|RXB@36|" + str2 + "@40|??@48"
        }
        "VRR-j" => {
            mnemonic += " V1,V2,V3,M4"
            enc = str1 + "@0|V1@8|V2@12|V3@16|//@20|M4@24|//@28|RXB@36|" + str2 + "@40|??@48"
        }
        "VRR-k" => {
            mnemonic += " V1,V2,M3"
            enc = str1 + "@0|V1@8|V2@12|//@16|M3@24|//@28|RXB@36|" + str2 + "@40|??@48"
        }
    }
    return (mnemonic, enc)
}

function mnemonic_vrs(mutable mnemonic: string, format: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    let (val1, _) = strconv::parse_uint(opcode[..<2], 16, 16)
    let str1 = strconv::itoa((val1 as integer))
    let (val2, _) = strconv::parse_uint(opcode[2..], 16, 16)
    let str2 = strconv::itoa((val2 as integer))
    when format is {
        "VRS-a" => {
            mnemonic += " V1,V3,D2(B2),M4"
            enc = str1 + "@0|V1@8|V3@12|B2@16|D2@20|M4@32|RXB@36|" + str2 + "@40|??@48"
        }
        "VRS-b" => {
            if strings::contains(mnemonic, "VLVG") {
                mnemonic += " V1,R3,D2(B2),M4"
                enc = str1 + "@0|V1@8|R3@12|B2@16|D2@20|M4@32|RXB@36|" + str2 + "@40|??@48"
            } else {
                mnemonic += " V1,R3,D2(B2)"
                enc = str1 + "@0|V1@8|R3@12|B2@16|D2@20|//@32|RXB@36|" + str2 + "@40|??@48"
            }
        }
        "VRS-c" => {
            mnemonic += " R1,V3,D2(B2),M4"
            enc = str1 + "@0|R1@8|V3@12|B2@16|D2@20|M4@32|RXB@36|" + str2 + "@40|??@48"
        }
        "VRS-d" => {
            mnemonic += " V1,R3,D2(B2)"
            enc = str1 + "@0|//@8|R3@12|B2@16|D2@20|V1@32|RXB@36|" + str2 + "@40|??@48"
        }
    }
    return (mnemonic, enc)
}

function mnemonic_vrv(mutable mnemonic: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    let (val1, _) = strconv::parse_uint(opcode[..<2], 16, 16)
    let str1 = strconv::itoa((val1 as integer))
    let (val2, _) = strconv::parse_uint(opcode[2..], 16, 16)
    let str2 = strconv::itoa((val2 as integer))
    mnemonic += " V1,D2(V2,B2),M3"
    enc = str1 + "@0|V1@8|V2@12|B2@16|D2@20|M3@32|RXB@36|" + str2 + "@40|??@48"
    return (mnemonic, enc)
}

function mnemonic_vrx(mutable mnemonic: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    let (val1, _) = strconv::parse_uint(opcode[..<2], 16, 16)
    let str1 = strconv::itoa((val1 as integer))
    let (val2, _) = strconv::parse_uint(opcode[2..], 16, 16)
    let str2 = strconv::itoa((val2 as integer))
    mnemonic += " V1,D2(X2,B2),M3"
    enc = str1 + "@0|V1@8|X2@12|B2@16|D2@20|M3@32|RXB@36|" + str2 + "@40|??@48"
    return (mnemonic, enc)
}

function mnemonic_vsi(mutable mnemonic: string, opcode: string) -> (string, string) {
    let mutable enc: string = ""
    mnemonic += " V1,D2(B2),I3"
    let (val1, _) = strconv::parse_uint(opcode[..<2], 16, 16)
    let str1 = strconv::itoa((val1 as integer))
    let (val2, _) = strconv::parse_uint(opcode[2..], 16, 16)
    let str2 = strconv::itoa((val2 as integer))
    enc = str1 + "@0|I3@8|B2@16|D2@20|V1@32|RXB@36|" + str2 + "@40|??@48"
    return (mnemonic, enc)
}

function match_x_cord(t: pdf::Text, xcord: float) -> boolean {
    return math::abs(t.x - xcord) < 0.9
}

function match(t: pdf::Text, font: string, size: float, substr: string) -> boolean {
    return (t.font == font) and ((size == 0) or (math::abs(t.font_size - size) < 0.2)) and strings::contains(t.s, substr)
}

function find_words(mutable chars: [pdf::Text]) -> [pdf::Text] {
    let mutable words: [pdf::Text] = nil
    _ = words
    const NUDGE = 1.5
    sort::sort((chars as pdf::TextVertical))
    let mutable old = -100000.0
    for (i, c) in chars {
        if (c.y != old) and (math::abs(old - c.y) < NUDGE) {
            chars[i].y = old
        } else {
            old = c.y
        }
    }
    sort::sort((chars as pdf::TextVertical))
    {
        let mutable i_1 = 0
        while i_1 < chars.length() {
            let mutable j = i_1 + 1
            while (j < chars.length()) and (chars[j].y == chars[i_1].y) {
                j += 1
            }
            let mutable end: float = 0.0
            {
                let mutable k = i_1
                while k < j {
                    let ck = &chars[k]
                    let mutable s = ck.s
                    end = ck.x + ck.w
                    let char_space = ck.font_size / 6
                    let word_space = (ck.font_size * 2) / 3
                    let mutable l = k + 1
                    while l < j {
                        let cl = &chars[l]
                        if same_font(cl.font, ck.font) and (math::abs(cl.font_size - ck.font_size) < 0.1) and (cl.x <= (end + char_space)) {
                            s += cl.s
                            end = cl.x + cl.w
                            l += 1
                            continue
                        }
                        if same_font(cl.font, ck.font) and (math::abs(cl.font_size - ck.font_size) < 0.1) and (cl.x <= (end + word_space)) {
                            s += " " + cl.s
                            end = cl.x + cl.w
                            l += 1
                            continue
                        }
                        break
                    }
                    let mutable f = ck.font
                    f = strings::trim_suffix(f, ",Italic")
                    f = strings::trim_suffix(f, "-Italic")
                    words = words.appending(pdf::Text { font: f, font_size: ck.font_size, x: ck.x, y: ck.y, w: end - ck.x, s: s })
                    k = l
                }
            }
            i_1 = j
        }
    }
    return words
}

function same_font(mutable f1: string, mutable f2: string) -> boolean {
    f1 = strings::trim_suffix(f1, ",Italic")
    f1 = strings::trim_suffix(f1, "-Italic")
    f2 = strings::trim_suffix(f1, ",Italic")
    f2 = strings::trim_suffix(f1, "-Italic")
    return (strings::trim_suffix(f1, ",Italic") == strings::trim_suffix(f2, ",Italic")) or (f1 == "Symbol") or (f2 == "Symbol") or (f1 == "TimesNewRoman") or (f2 == "TimesNewRoman")
}
