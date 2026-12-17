// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module simdgen

import "github.com/ledongthuc/pdf"
import log
import strings

let conds = ([string; 22]) { "CAF", "CUN", "CEQ", "CUEQ", "CLT", "CULT", "CLE", "CULE", "CNE", "COR", "CUNE", "SAF", "SUN", "SEQ", "SUEQ", "SLT", "SULT", "SLE", "SULE", "SNE", "SOR", "SUNE" }

function parse_page(p: pdf::Page, is_fp: boolean) -> [&Instruction] {
    let mutable insts: [&Instruction] = nil
    _ = insts
    let valid_text = extr_text(p, is_fp)
    let text = get_inst(valid_text)
    {
        let mutable i = 0
        while i < text.length() {
            let mutable j = i + 1
            let mutable inst_words = ([string]) { text[i].s }
            while (j < text.length()) and (text[j].y == text[i].y) {
                inst_words = inst_words.appending(text[j].s)
                j += 1
            }
            let asm = inst_words[0]
            if strings::contains(asm, "FCMP") {
                let asm_strs = strings::split(asm, ".")
                for con in conds {
                    let fcmp_inst_asm = asm_strs[0] + con + "." + asm_strs[2]
                    insts = insts.appending(&Instruction { asm: fcmp_inst_asm, operands: inst_words[1] })
                }
            }
            i = j
            if (strings::to_upper(asm) != asm) or (asm == "1") {
                continue
            }
            insts = insts.appending(&Instruction { asm: asm, operands: inst_words[1] })
        }
    }
    return insts
}

// RawInsts loads and parses Loong64 instruction definitions from given file.
export function raw_insts(path: string) -> [&Instruction] {
    let mutable insts: [&Instruction] = nil
    function() {
        let (f, r, err) = pdf::open(path)
        if err != nil {
            log::fatal(err)
        }
        defer f.close()
        let n = r.num_page()
        let mutable fp: integer = 0
        let mutable cur_p: integer = 0
        {
            cur_p = 1
            while cur_p <= n {
                let p = r.page(cur_p)
                if fp == 0 {
                    if not is_first_page(p) {
                        cur_p += 1
                        continue
                    }
                    fp = cur_p
                }
                cur_p += 1
            }
        }
        if fp == 0 {
            log::fatal("not found appendix B from given file: ", path)
        }
        {
            cur_p = fp
            while cur_p <= n {
                let p_1 = r.page(cur_p)
                insts = insts.extend(parse_page(p_1, fp == cur_p))
                cur_p += 1
            }
        }
        return
    }()
    return insts
}

export struct Instruction {
    export asm: string `json:"Asm"`,
    export operands: string `json:"Operands"`,
}
