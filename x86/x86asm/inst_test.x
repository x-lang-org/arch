// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module x86asm

import strings
import testing

export function test_reg_string(t: &testing::T) {
    {
        let mutable r = (1 as Reg)
        while r <= REG_MAX {
            if reg_names[r] == "" {
                t.errorf("regNames[%d] is missing", (r as integer))
            } else {
                {
                    let s = r.string()
                    if strings::contains(s, "Reg(") {
                        t.errorf("Reg(%d).String() = %s, want proper name", (r as integer), s)
                    }
                }
            }
            r += 1
        }
    }
}
