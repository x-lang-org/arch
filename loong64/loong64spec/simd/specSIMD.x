// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// loong64spec reads the "LoongArchReferenceManual-VolumeII(VectorInstructionExtensions)V1.11.pdf" [1]
// to collect instruction encoding details and output to tables.go.
//
// usage: go run specSIMD.go LoongArchReferenceManual-VolumeII(VectorInstructionExtensions)V1.11.pdf
//
// [1]: https://file.loongfans.cn/loonginfo/LoongArchReferenceManual-VolumeII%28VectorInstructionExtensions%29V1.11.pdf
//
// Note: Before running this tool, please first execute the loong64spec/spec.go
// tool to generate the base instruction table file. This tool focuses on
// appending new SIMD instructions to the `tables.go` file.

module main

import bytes
import fmt
import log
import os
import regexp
import sort
import strconv
import strings
import "github.com/ledongthuc/pdf"
import "golang.org/x/arch/loong64/loong64spec/simdgen"

function merge_map(mutable m1: {string: string}, m2: {string: string}) {
    for k in m2.keys() {
        m1[k] = m2[k]
    }
}

function main() {
    log::set_flags(0)
    log::set_prefix("loong64specSIMD: ")
    if os::args.length() != 2 {
        fmt::fprintf(os::stderr, "usage: loong64specSIMD LoongArchReferenceManual-VolumeII(VectorInstructionExtensions)V1.11.pdf\n")
        os::exit(2)
    }
    let (content, mutable err) = os::read_file("../tables.go")
    if err != nil {
        let e = fmt::sprintf("%s", err.error())
        if strings::contains(e, "no such file or directory") {
            log::fatal("The file 'tables.go' does not exist, please generate base instructions table using the tool loong64spec/base/spec.go.\n")
        }
        log::fatal(err)
    }
    let tables = (content as string)
    let mutable strs = strings::split(tables, ")")
    let base_ops = strs[0] + strs[1]
    strs = strings::split(strs[2], "var instFormats = [...]instFormat{")
    let base_opstrs = strings::split("var opstr = [...]string{" + strings::split(strs[0], "var opstr = [...]string{")[1], "}")[0]
    let base_inst_formats = "var instFormats = [...]instFormat{" + strings::split(strs[1], ",\n}")[0] + ",\n"
    let op_f: bytes::Buffer = bytes::Buffer {}
    op_f.write((base_ops as [byte]))
    let opstr_f: bytes::Buffer = bytes::Buffer {}
    opstr_f.write((base_opstrs as [byte]))
    let inst_formats_f: bytes::Buffer = bytes::Buffer {}
    inst_formats_f.write((base_inst_formats as [byte]))
    let (f, r, _tmp) = pdf::open(os::args[1])
    err = _tmp
    if err != nil {
        log::fatal(err)
    }
    defer f.close()
    let n = r.num_page()
    let mutable ops: [string] = nil
    let opstrs = ({string: string})::new()
    let inst_format_comments = ({string: string})::new()
    let inst_formats = ({string: string})::new()
    let mutable fp: integer = 0
    {
        let mutable page_num = 1
        while page_num <= n {
            let p = r.page(page_num)
            if fp == 0 {
                if not simdgen::is_first_page(p) {
                    page_num += 1
                    continue
                }
                fp = page_num
            }
            let (c_page_ops, c_page_opstrs, c_page_inst_format_comments, c_page_inst_formats) = parse_page(page_num, p, fp == page_num)
            ops = ops.extend(c_page_ops)
            merge_map(opstrs, c_page_opstrs)
            merge_map(inst_format_comments, c_page_inst_format_comments)
            merge_map(inst_formats, c_page_inst_formats)
            page_num += 1
        }
    }
    sort::strings(ops)
    for op in ops {
        op_f.write((fmt::sprintf("\t%s\n", op) as [byte]))
        opstr_f.write((fmt::sprintf("\t%s\n", opstrs[op]) as [byte]))
        inst_formats_f.write((fmt::sprintf("\t%s\n\t%s\n", inst_format_comments[op], inst_formats[op]) as [byte]))
    }
    op_f.write((")\n\n" as [byte]))
    opstr_f.write(("}\n\n" as [byte]))
    inst_formats_f.write(("}\n" as [byte]))
    let (file_tables, _) = os::create("../tables.go")
    defer file_tables.close()
    file_tables.write(op_f.bytes())
    file_tables.write(opstr_f.bytes())
    file_tables.write(inst_formats_f.bytes())
}

function get_arg(op_name: string, name: string) -> (integer, string) {
    let mutable length: integer = 0
    _ = length
    let mutable arg_name: string = ""
    _ = arg_name
    when {
        strings::contains("arg_va", name) => {
            return (5, "arg_va")
        }
        strings::contains("arg_vk", name) => {
            return (5, "arg_vk")
        }
        strings::contains("arg_vj", name) => {
            return (5, "arg_vj")
        }
        strings::contains("arg_vd", name) => {
            return (5, "arg_vd")
        }
        strings::contains("arg_xa", name) => {
            return (5, "arg_xa")
        }
        strings::contains("arg_xk", name) => {
            return (5, "arg_xk")
        }
        strings::contains("arg_xj", name) => {
            return (5, "arg_xj")
        }
        (strings::contains("arg_xd", name) or strings::contains("arg_XD", name)) => {
            return (5, "arg_xd")
        }
        strings::contains("arg_rd", name) => {
            return (5, "arg_rd")
        }
        strings::contains("arg_rj", name) => {
            return (5, "arg_rj")
        }
        strings::contains("arg_rk", name) => {
            return (5, "arg_rk")
        }
        strings::contains("arg_cd", name) => {
            return (3, "arg_cd")
        }
        (name == "idx") => {
            when op_name is {
                "VSTELM_W" | "XVSTELM_D" => {
                    return (2, "arg_idx2_19_18")
                }
                "VSTELM_H" | "XVSTELM_W" => {
                    return (3, "arg_idx3_20_18")
                }
                "VSTELM_B" | "XVSTELM_H" => {
                    return (4, "arg_idx4_21_18")
                }
                "XVSTELM_B" => {
                    return (5, "arg_idx5_22_18")
                }
            }
            log::fatal("unprocessed argument: ", name)
        }
        strings::contains(name, "ui") => {
            (length, _) = strconv::atoi(strings::split(name, "ui")[1])
            when length is {
                _ => {
                    log::fatal("unprocessed argument: ", name)
                }
                2 => {
                    arg_name = "arg_ui2_11_10"
                }
                3 => {
                    arg_name = "arg_ui3_12_10"
                }
                4 => {
                    arg_name = "arg_ui4_13_10"
                }
                5 => {
                    arg_name = "arg_ui5_14_10"
                }
                6 => {
                    arg_name = "arg_ui6_15_10"
                }
                7 => {
                    arg_name = "arg_ui7_16_10"
                }
                8 => {
                    arg_name = "arg_ui8_17_10"
                }
            }
        }
        strings::contains(name, "si") => {
            (length, _) = strconv::atoi(strings::split(name, "si")[1])
            when length is {
                _ => {
                    log::fatal("unprocessed argument: ", name)
                }
                5 => {
                    arg_name = "arg_si5_14_10"
                }
                8 => {
                    arg_name = "arg_si8_17_10"
                }
                9 => {
                    arg_name = "arg_si9_18_10"
                }
                10 => {
                    arg_name = "arg_si10_19_10"
                }
                11 => {
                    arg_name = "arg_si11_20_10"
                }
                12 => {
                    arg_name = "arg_si12_21_10"
                }
            }
        }
        strings::has_prefix(name, "i") => {
            (length, _) = strconv::atoi(strings::split(name, "i")[1])
            when length is {
                _ => {
                    log::fatal("unprocessed argument: ", name)
                }
                13 => {
                    arg_name = "arg_i13_17_5"
                }
            }
        }
    }
    return (length, arg_name)
}

function binstr_to_hex(str: string) -> string {
    let mutable rst = 0
    let mutable hex = "0x"
    let char_array = (str as [byte])
    {
        let mutable i = 0
        while i < 32 {
            rst = (1 * ((char_array[i + 3] as integer) - 48)) + (2 * ((char_array[i + 2] as integer) - 48)) + (4 * ((char_array[i + 1] as integer) - 48)) + (8 * ((char_array[i] as integer) - 48))
            when rst is {
                10 => {
                    hex = hex + "a"
                }
                11 => {
                    hex = hex + "b"
                }
                12 => {
                    hex = hex + "c"
                }
                13 => {
                    hex = hex + "d"
                }
                14 => {
                    hex = hex + "e"
                }
                15 => {
                    hex = hex + "f"
                }
                _ => {
                    hex += strconv::itoa(rst)
                }
            }
            i = i + 4
        }
    }
    return hex
}

/*
Here we deal with the instruction FCMP.cond.S/D, which has the following format:

	| 31 - 20 | 19 - 15 | 14 - 10 | 9 - 5 | 4 | 3 | 2 - 0 |
	|---------|---------|---------|-------|---|---|-------|
	|   op    |  cond   |    fk   |   fj  | 0 | 0 |  cd   |

The `cond` field has these possible values:

	"CAF": "00",
	"CUN": "08",
	"CEQ": "04",
	"CUEQ": "0c",
	"CLT": "02",
	"CULT": "0a",
	"CLE": "06",
	"CULE": "0e",
	"CNE": "10",
	"COR": "14",
	"CUNE": "18",
	"SAF": "01",
	"SUN": "09",
	"SEQ": "05",
	"SUEQ": "0d",
	"SLT": "03",
	"SULT": "0b",
	"SLE": "07",
	"SULE": "0f",
	"SNE": "11",
	"SOR": "15",
	"SUNE": "19",

These values are the hexadecimal numbers of bits 19 to 15, the same as
described in the instruction set manual.

The following code defines a map, the values in it represent the hexadecimal
encoding of the cond field in the entire instruction. In this case, the upper
4 bits and the lowest 1 bit are encoded separately, so the encoding is
different from the encoding described above.
*/
function deal_with_fcmp(inst_name: string) -> {string: {string: string}} {
    let mutable fcmp_conditions: {string: {string: string}} = nil
    _ = fcmp_conditions
    let conds = ({string: string}) { "CAF": "00", "CUN": "40", "CEQ": "20", "CUEQ": "60", "CLT": "10", "CULT": "50", "CLE": "30", "CULE": "70", "CNE": "80", "COR": "a0", "CUNE": "c0", "SAF": "08", "SUN": "48", "SEQ": "28", "SUEQ": "68", "SLT": "18", "SULT": "58", "SLE": "38", "SULE": "78", "SNE": "88", "SOR": "a8", "SUNE": "c8" }
    let ins_p = strings::split(inst_name, ".")
    let prefix = ins_p[0]
    let ds = ins_p[2]
    fcmp_conditions = ({string: {string: string}})::new()
    let mutable arg_str = "arg_vd, arg_vj, arg_vk"
    let mutable value = "0x0c5"
    when {
        ((ins_p[0] == "VFCMP") and (ins_p[2] == "S")) => {
        }
        ((ins_p[0] == "VFCMP") and (ins_p[2] == "D")) => {
            value = "0x0c6"
        }
        ((ins_p[0] == "XVFCMP") and (ins_p[2] == "S")) => {
            value = "0x0c9"
            arg_str = "arg_xd, arg_xj, arg_xk"
        }
        ((ins_p[0] == "XVFCMP") and (ins_p[2] == "D")) => {
            value = "0x0ca"
            arg_str = "arg_xd, arg_xj, arg_xk"
        }
    }
    for (k, v) in conds {
        let op = fmt::sprintf("%s_%s_%s", prefix, k, ds)
        let opstr = fmt::sprintf("%s_%s_%s:\t\"%s.%s.%s\",", prefix, k, ds, prefix, k, ds)
        let inst_format_comment = fmt::sprintf("// %s.%s.%s %s", prefix, k, ds, arg_str)
        let inst_format = fmt::sprintf("{mask: 0xffff8000, value: %s%s000, op: %s_%s_%s, args: instArgs{%s}},", value, v, prefix, k, ds, arg_str)
        fcmp_conditions[op] = ({string: string})::new()
        fcmp_conditions[op]["op"] = op
        fcmp_conditions[op]["opstr"] = opstr
        fcmp_conditions[op]["instFormatComment"] = inst_format_comment
        fcmp_conditions[op]["instFormat"] = inst_format
    }
    return fcmp_conditions
}

function need_special_handle(op: string) -> boolean {
    when op is {
        "XVBITSEL_V" | "VSHUF_B" | "VSTELM_D" | "VINSGR2VR_D" | "VPICKVE2GR_D" | "VPICKVE2GR_DU" | "VREPLVEI_D" | "XVREPL128VEI_D" => {
            return true
        }
    }
    return false
}

function deal_with_special_inst(op: string) -> (string, string, integer) {
    let mutable comment: string = ""
    _ = comment
    let mutable inst_format: string = ""
    _ = inst_format
    let mutable next_i: integer = 0
    _ = next_i
    when op is {
        "XVBITSEL_V" => {
            comment = "// XVBITSEL.V xd, xj, xk, xa"
            inst_format = fmt::sprintf("{mask: 0xfff00000, value: 0x0d200000, op: %s, args: instArgs{arg_xd, arg_xj, arg_xk, arg_xa}},", op)
            next_i = 10
        }
        "VSHUF_B" => {
            comment = "// VSHUF.B vd, vj, vk, va"
            inst_format = fmt::sprintf("{mask: 0xfff00000, value: 0x0d500000, op: %s, args: instArgs{arg_vd, arg_vj, arg_vk, arg_va}},", op)
            next_i = 4
        }
        "VSTELM_D" => {
            comment = "// VSTELM.D vd, rj, si8, idx"
            inst_format = fmt::sprintf("{mask: 0xfff00000, value: 0x31100000, op: %s, args: instArgs{arg_vd, arg_rj, arg_si8_17_10, arg_idx1_18_18}},", op)
            next_i = 8
        }
        "VINSGR2VR_D" => {
            comment = "// VINSGR2VR.D vd, rj, ui1"
            inst_format = fmt::sprintf("{mask: 0xfffff000, value: 0x72ebf000, op: %s, args: instArgs{arg_vd, arg_rj, arg_ui1_10_10}},", op)
            next_i = 7
        }
        "VPICKVE2GR_D" => {
            comment = "// VPICKVE2GR.D rd, vj, ui1"
            inst_format = fmt::sprintf("{mask: 0xfffff000, value: 0x72eff000, op: %s, args: instArgs{arg_rd, arg_vj, arg_ui1_10_10}},", op)
            next_i = 7
        }
        "VPICKVE2GR_DU" => {
            comment = "// VPICKVE2GR.DU rd, vj, ui1"
            inst_format = fmt::sprintf("{mask: 0xfffff000, value: 0x72f3f000, op: %s, args: instArgs{arg_rd, arg_vj, arg_ui1_10_10}},", op)
            next_i = 7
        }
        "VREPLVEI_D" => {
            comment = "// VREPLVEI.D vd, vj, ui1"
            inst_format = fmt::sprintf("{mask: 0xfffff000, value: 0x72f7f000, op: %s, args: instArgs{arg_vd, arg_vj, arg_ui1_10_10}},", op)
            next_i = 7
        }
        "XVREPL128VEI_D" => {
            comment = "// XVREPL128VEI.D xd, xj, ui1"
            inst_format = fmt::sprintf("{mask: 0xfffff000, value: 0x76f7f000, op: %s, args: instArgs{arg_xd, arg_xj, arg_ui1_10_10}},", op)
            next_i = 7
        }
    }
    return (comment, inst_format, next_i)
}

function parse_page(num: integer, p: pdf::Page, is_fp: boolean) -> ([string], {string: string}, {string: string}, {string: string}) {
    let mutable ops: [string] = nil
    _ = ops
    let mutable opstrs: {string: string} = nil
    _ = opstrs
    let mutable inst_format_comments: {string: string} = nil
    _ = inst_format_comments
    let mutable inst_formats: {string: string} = nil
    _ = inst_formats
    opstrs = ({string: string})::new()
    inst_format_comments = ({string: string})::new()
    inst_formats = ({string: string})::new()
    let valid_text = simdgen::extr_text(p, is_fp)
    let text = simdgen::get_inst(valid_text)
    {
        let mutable i = 0
        while i < text.length() {
            let mutable fcmp_conditions: {string: {string: string}} = nil
            if strings::contains(text[i].s, "FCMP") {
                fcmp_conditions = deal_with_fcmp(text[i].s)
                for (fc, inst) in fcmp_conditions {
                    ops = ops.appending(inst["op"])
                    opstrs[fc] = inst["opstr"]
                    inst_format_comments[fc] = inst["instFormatComment"]
                    inst_formats[fc] = inst["instFormat"]
                }
                let mutable t = i + 1
                while text[t].y == text[i].y {
                    t += 1
                    continue
                    t += 1
                }
                i = t
                continue
            }
            let op = strings::replace(text[i].s, ".", "_", -1)
            let opstr = fmt::sprintf("%s:\t\"%s\",", op, text[i].s)
            let mutable inst_format_comment = ""
            if need_special_handle(op) {
                let (mutable inst_format_comment_1, inst_format, next_i) = deal_with_special_inst(op)
                ops = ops.appending(op)
                opstrs[op] = opstr
                inst_format_comments[op] = inst_format_comment_1
                inst_formats[op] = inst_format
                i += next_i
                continue
            }
            let mutable bin_value = ""
            let mutable bin_mask = ""
            let mutable inst_args = ""
            let mutable j = i + 1
            while (j < text.length()) and (text[j].y == text[i].y) {
                {
                    let (res, _) = regexp::match_string("^\\d+$", text[j].s)
                    if (j == (i + 1)) and (res == false) {
                        inst_format_comment = fmt::sprintf("// %s %s", text[i].s, strings::replace(text[j].s, ",", ", ", -1))
                        j += 1
                        continue
                    }
                }
                {
                    let (res_1, _) = regexp::match_string("^\\d+$", text[j].s)
                    if res_1 {
                        bin_value += text[j].s
                        bin_mask += strings::repeat("1", text[j].s.length())
                    } else {
                        let (arg_len, arg_name) = get_arg(op, text[j].s)
                        let addend = strings::repeat("0", arg_len)
                        bin_value += addend
                        bin_mask += addend
                        if inst_args != "" {
                            inst_args = ", " + inst_args
                        }
                        inst_args = arg_name + inst_args
                    }
                }
                j += 1
            }
            ops = ops.appending(op)
            opstrs[op] = opstr
            inst_format_comments[op] = inst_format_comment
            let inst_format_1 = fmt::sprintf("{mask: %s, value: %s, op: %s, args: instArgs{%s}},", binstr_to_hex(bin_mask), binstr_to_hex(bin_value), op, inst_args)
            inst_formats[op] = inst_format_1
            i = j
        }
    }
    return (ops, opstrs, inst_format_comments, inst_formats)
}
