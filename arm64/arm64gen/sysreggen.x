// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// arm64gen parses Arm A-profile system register XML files and writes the
// system register encoding table used by the Go assembler.
//
// Download the system register XML from
// https://developer.arm.com/downloads/-/exploration-tools, extract it, and run:
//
//	arm64gen -i SysReg_xml_A_profile-2026-03 -o sysRegEnc.go
//
// The output belongs in $GOROOT/src/cmd/internal/obj/arm64.

module main

import bufio
import encoding.xml
import flag
import fmt
import io
import log
import os
import path.filepath
import strconv
import strings

export struct RegisterPage {
    export xml_name: xml::Name `xml:"register_page" json:"XMLName"`,
    export registers: Registers `xml:"registers" json:"Registers"`,
}

export struct Registers {
    export xml_name: xml::Name `xml:"registers" json:"XMLName"`,
    export register: Register `xml:"register" json:"Register"`,
}

export struct Register {
    export xml_name: xml::Name `xml:"register" json:"XMLName"`,
    export reg_short_name: string `xml:"reg_short_name" json:"RegShortName"`,
    export reg_variables: RegVariables `xml:"reg_variables" json:"RegVariables"`,
    export access_mechanisms: AccessMechanisms `xml:"access_mechanisms" json:"AccessMechanisms"`,
}

export struct RegVariables {
    export xml_name: xml::Name `xml:"reg_variables" json:"XMLName"`,
    export reg_variable: RegVariable `xml:"reg_variable" json:"RegVariable"`,
}

export struct RegVariable {
    export xml_name: xml::Name `xml:"reg_variable" json:"XMLName"`,
    export variable: string `xml:"variable,attr" json:"Variable"`,
    export min: string `xml:"min,attr" json:"Min"`,
    export max: string `xml:"max,attr" json:"Max"`,
}

export struct AccessMechanisms {
    export xml_name: xml::Name `xml:"access_mechanisms" json:"XMLName"`,
    export access_mechanism: [AccessMechanism] `xml:"access_mechanism" json:"AccessMechanism"`,
}

export struct AccessMechanism {
    export xml_name: xml::Name `xml:"access_mechanism" json:"XMLName"`,
    export accessor: string `xml:"accessor,attr" json:"Accessor"`,
    export encoding: Encoding `xml:"encoding" json:"Encoding"`,
}

export struct Encoding {
    export xml_name: xml::Name `xml:"encoding" json:"XMLName"`,
    export enc: [Enc] `xml:"enc" json:"Enc"`,
}

export struct Enc {
    export xml_name: xml::Name `xml:"enc" json:"XMLName"`,
    export v: string `xml:"v,attr" json:"V"`,
}

export struct SystemReg {
    export reg_name: string `json:"RegName"`,
    export enc_binary: uint32 `json:"EncBinary"`,
    export reg_access_flags: string `json:"RegAccessFlags"`,
}

function check(e: Error) {
    if e != nil {
        log::fatal(e)
    }
}

type AccessFlag = uint8

export const SR_READ: AccessFlag = 1 << 0
export const SR_WRITE: AccessFlag = 1 << 1

export function (a: AccessFlag).string() -> string {
    when a is {
        SR_READ => {
            return "SR_READ"
        }
        SR_WRITE => {
            return "SR_WRITE"
        }
        (SR_READ | SR_WRITE) => {
            return "SR_READ | SR_WRITE"
        }
        _ => {
            return ""
        }
    }
}

// encodingValue evaluates an XML encoding expression for register index n.
// Expressions are concatenations of binary constants and bit slices, for
// example "0b010:m[3]" and "m[2:0]".
function encoding_value(mutable expr: string, n: integer) -> (uint64, Error) {
    let mutable value: uint64 = 0
    while expr.length() > 0 {
        if expr[0] == ':' {
            expr = expr[1..]
            continue
        }
        let mutable part: uint64 = 0
        let mutable width: integer = 0
        when {
            strings::has_prefix(expr, "0b") => {
                let mutable i = 2
                while (i < expr.length()) and (expr[i] != ':') {
                    if (expr[i] != '0') and (expr[i] != '1') {
                        return (0, fmt::errorf("unsupported encoding %q", expr))
                    }
                    i += 1
                }
                if i == 2 {
                    return (0, fmt::errorf("empty binary constant in %q", expr))
                }
                let mutable err: Error = nil
                (part, err) = strconv::parse_uint(expr[2..<i], 2, 64)
                if err != nil {
                    return (0, err)
                }
                width = i - 2
                expr = expr[i..]
            }
            (strings::has_prefix(expr, "m[") or strings::has_prefix(expr, "n[")) => {
                let end = strings::index_byte(expr, ']')
                if end < 0 {
                    return (0, fmt::errorf("unterminated bit slice in %q", expr))
                }
                let bits = strings::split(expr[2..<end], ":")
                let (hi, mutable err_1) = strconv::atoi(bits[0])
                if err_1 != nil {
                    return (0, err_1)
                }
                let mutable lo = hi
                if bits.length() == 2 {
                    (lo, err_1) = strconv::atoi(bits[1])
                    if err_1 != nil {
                        return (0, err_1)
                    }
                } else if bits.length() != 1 {
                    return (0, fmt::errorf("invalid bit slice in %q", expr))
                }
                if (hi < lo) or (lo < 0) {
                    return (0, fmt::errorf("invalid bit range %d:%d", hi, lo))
                }
                width = (hi - lo) + 1
                part = ((n >> lo) as uint64) & ((1 << width) - 1)
                expr = expr[end + 1..]
            }
            _ => {
                return (0, fmt::errorf("unsupported encoding %q", expr))
            }
        }
        value = (value << width) | part
    }
    return (value, nil)
}

function main() {
    let filename = flag::string_val("o", "sysRegEnc.go", "the name of the automatically generated file")
    let xmlfolder = flag::string_val("i", "./files", "the folder where the data XML files are")
    flag::parse()
    let (out, mutable err) = os::create(*filename)
    check(err)
    defer out.close()
    let (files, _tmp) = os::read_dir(*xmlfolder)
    err = _tmp
    check(err)
    let mutable systemregs: [SystemReg] = nil
    let mutable reg_num = 0
    for file in files {
        if file.is_dir() or not strings::has_prefix(file.name(), "AArch64-") or (filepath::ext(file.name()) != ".xml") {
            continue
        }
        let (xml_file, mutable err_1) = os::open(filepath::join(*xmlfolder, file.name()))
        check(err_1)
        let (value, _tmp_1) = io::read_all(xml_file)
        err_1 = _tmp_1
        check(err_1)
        let regpage: RegisterPage = RegisterPage {}
        err_1 = xml::unmarshal(value, &regpage)
        if err_1 != nil {
            log::printf("%s: The data of this file does not fit into Register_page struct\n", file.name())
            xml_file.close()
            continue
        }
        let sysreg = regpage.registers.register
        let sysreg_name = sysreg.reg_short_name
        if strings::contains(sysreg_name, "EL2") or strings::contains(sysreg_name, "EL3") {
            log::printf("%s: we do not support EL2 and EL3 system registers at the moment!\n", file.name())
            xml_file.close()
            continue
        }
        if strings::contains(sysreg_name, "<op1>_<Cn>_<Cm>_<op2>") {
            log::printf("%s: The register %s is reserved\n", file.name(), sysreg_name)
            xml_file.close()
            continue
        }
        if sysreg.access_mechanisms.access_mechanism.length() == 0 {
            log::printf("%s: The data of this file does not fit into AccessMechanisms struct\n", file.name())
            xml_file.close()
            continue
        }
        let m = sysreg.access_mechanisms.access_mechanism
        let mutable m0: &AccessMechanism = nil
        for i in 0..<m.length() {
            if strings::contains(m[i].accessor, "MRS") or strings::contains(m[i].accessor, "MSR") {
                m0 = &m[i]
                break
            }
        }
        if m0 == nil {
            log::printf("%s: \"%s\" is not a system register for MSR and MRS instructions.\n", file.name(), sysreg_name)
            xml_file.close()
            continue
        }
        let mutable access_f = (0 as AccessFlag)
        for j in 0..<m.length() {
            let accessor = m[j].accessor
            if strings::contains(accessor, "MRS") {
                access_f |= SR_READ
            }
            if strings::contains(accessor, "MSR") {
                access_f |= SR_WRITE
            }
        }
        let a_flags = access_f.string()
        if m0.encoding.enc.length() != 5 {
            log::printf("%s: The data of this file does not fit into S<op0>_<op1>_<Cn>_<Cm>_<op2> encoding\n", file.name())
            xml_file.close()
            continue
        }
        let (mutable min_1, mutable max_1) = (0, 0)
        if strings::contains(sysreg_name, "<n>") {
            if sysreg.reg_variables.reg_variable.min != "" {
                (min_1, err_1) = strconv::atoi(sysreg.reg_variables.reg_variable.min)
                check(err_1)
            }
            (max_1, err_1) = strconv::atoi(sysreg.reg_variables.reg_variable.max)
            check(err_1)
        }
        let mutable regs: [SystemReg] = nil
        {
            let mutable n = min_1
            while n <= max_1 {
                let mutable enc: [uint64; 5] = ([uint64; 5])::zero()
                let mutable valid = true
                for j_1 in 0..<m0.encoding.enc.length() {
                    (enc[j_1], err_1) = encoding_value(m0.encoding.enc[j_1].v, n)
                    if err_1 != nil {
                        log::printf("%s: %v", file.name(), err_1)
                        valid = false
                        break
                    }
                }
                if not valid {
                    regs = nil
                    break
                }
                let name = strings::replace_all(sysreg_name, "<n>", strconv::itoa(n))
                let binary = (((enc[0] << 19) | (enc[1] << 16) | (enc[2] << 12) | (enc[3] << 8) | (enc[4] << 5)) as uint32)
                regs = regs.appending(SystemReg { reg_name: name, enc_binary: binary, reg_access_flags: a_flags })
                n += 1
            }
        }
        systemregs = systemregs.extend(regs)
        reg_num += regs.length()
        xml_file.close()
    }
    log::printf("The total number of parsing registers is %d\n", reg_num)
    let w = bufio::new_writer(out)
    fmt::fprintf(w, "// Code generated by arm64gen -i %s -o %s. DO NOT EDIT.\n", *xmlfolder, *filename)
    fmt::fprintln(w, "\npackage arm64\n\nconst (\n\tSYSREG_BEGIN = REG_SPECIAL + iota")
    {
        let mutable i_1 = 0
        while i_1 < reg_num {
            fmt::fprintf(w, "\tREG_%s\n", systemregs[i_1].reg_name)
            i_1 += 1
        }
    }
    fmt::fprintln(w, "\tSYSREG_END\n)")
    fmt::fprintln(w, "\nconst (\n\tSR_READ = 1 << iota\n\tSR_WRITE\n)\n\nvar SystemReg = []struct {\n\tName string\n\tReg int16\n\tEnc uint32\n\t// AccessFlags is the readable and writeable property of system register.\n\tAccessFlags uint8\n}{")
    {
        let mutable i_2 = 0
        while i_2 < reg_num {
            fmt::fprintf(w, "\t{\"%s\", REG_%s, 0x%x, %s},\n", systemregs[i_2].reg_name, systemregs[i_2].reg_name, systemregs[i_2].enc_binary, systemregs[i_2].reg_access_flags)
            i_2 += 1
        }
    }
    fmt::fprintln(w, "}")
    fmt::fprintln(w, "\nfunc SysRegEnc(r int16) (string, uint32, uint8) {\n\t// The automatic generator guarantees that the order\n\t// of Reg in SystemReg struct is consistent with the\n\t// order of system register declarations\n\tif r <= SYSREG_BEGIN || r >= SYSREG_END {\n\t\treturn \"\", 0, 0\n\t}\n\tv := SystemReg[r-SYSREG_BEGIN-1]\n\treturn v.Name, v.Enc, v.AccessFlags\n}")
    w.flush()
}
