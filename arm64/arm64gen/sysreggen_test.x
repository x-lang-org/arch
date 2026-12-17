// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import testing

export function test_encoding_value(t: &testing::T) {
    let tests = ([struct { expr: string, n: integer, want: uint64 }]) { struct { expr: string, n: integer, want: uint64 } { expr: "0b010", n: 0, want: 0b010 }, struct { expr: string, n: integer, want: uint64 } { expr: "0b010:m[3]", n: 8, want: 0b0101 }, struct { expr: string, n: integer, want: uint64 } { expr: "0b1:n[1:0]", n: 2, want: 0b110 }, struct { expr: string, n: integer, want: uint64 } { expr: "m[2:0]", n: 5, want: 0b101 }, struct { expr: string, n: integer, want: uint64 } { expr: "m[2:0]:0b0", n: 5, want: 0b1010 } }
    for test in tests {
        let (got, err) = encoding_value(test.expr, test.n)
        if err != nil {
            t.errorf("encodingValue(%q, %d): %v", test.expr, test.n, err)
            continue
        }
        if got != test.want {
            t.errorf("encodingValue(%q, %d) = %#b, want %#b", test.expr, test.n, got, test.want)
        }
    }
}

export function test_encoding_value_error(t: &testing::T) {
    for expr in ([string]) { "0b00x", "m[", "m[0:1]", "op1[2:0]" } {
        {
            let (_, err) = encoding_value(expr, 0)
            if err == nil {
                t.errorf("encodingValue(%q, 0) succeeded, want error", expr)
            }
        }
    }
}
