// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module simdgen

import strings
import "github.com/ledongthuc/pdf"

export function is_first_page(page: pdf::Page) -> boolean {
    let content = page.content()
    let simd_appendixb_prefix = "LoongArchReferenceManualVolumeII-a:VectorInstructionExtensions"
    let simd_appendixb_suffix = "AppendixB"
    let simd_appendixb_len = simd_appendixb_prefix.length() + simd_appendixb_suffix.length() + 4
    let mutable ct = ""
    for t in content.text {
        ct += t.s
        if strings::has_suffix(ct, simd_appendixb_suffix) {
            return true
        }
        if strings::has_prefix(simd_appendixb_prefix, ct) or strings::has_prefix(ct, simd_appendixb_prefix) {
            if ct.length() >= simd_appendixb_len {
                return false
            }
            continue
        } else {
            return false
        }
    }
    return false
}

export function extr_text(page: pdf::Page, is_fp: boolean) -> [pdf::Text] {
    let content = page.content()
    let mutable text: [pdf::Text] = nil
    for t in content.text {
        text = text.appending(t)
    }
    if is_fp {
        text = text[159..<text.length()]
    } else {
        text = text[129..<text.length()]
    }
    return text
}

export function get_inst(chars: [pdf::Text]) -> [pdf::Text] {
    let mutable inst_words: [pdf::Text] = nil
    _ = inst_words
    {
        let mutable i = 0
        while i < chars.length() {
            let mutable x_range = ([float]) { chars[i].x, chars[i].x }
            let mutable j = i + 1
            while (j < chars.length()) and (chars[j].y == chars[i].y) {
                x_range[1] = chars[j].x
                j += 1
            }
            {
                let mutable k = i
                while k < j {
                    let ck = &chars[k]
                    let mutable s = ck.s
                    let mutable pre_x: float = ck.x
                    let mutable l = k + 1
                    while l < j {
                        let cl = &chars[l]
                        if (cl.x - pre_x) < 10 {
                            s += cl.s
                            pre_x = cl.x
                            l += 1
                            continue
                        }
                        if (cl.x - pre_x) >= 10 {
                            let f = ck.font
                            inst_words = inst_words.appending(pdf::Text { font: f, font_size: ck.font_size, x: ck.x, y: ck.y, w: pre_x - ck.x, s: s })
                            s = cl.s
                            pre_x = cl.x
                            l += 1
                            continue
                        }
                        l += 1
                    }
                    let f_1 = ck.font
                    inst_words = inst_words.appending(pdf::Text { font: f_1, font_size: ck.font_size, x: ck.x, y: ck.y, w: pre_x - ck.x, s: s })
                    k = l
                }
            }
            i = j
        }
    }
    return inst_words
}
