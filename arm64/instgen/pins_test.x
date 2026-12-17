// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import os
import path.filepath
import testing

export function test_write_pins(t: &testing::T) {
    let path = filepath::join(t.temp_dir(), "pins.txt")
    write_pins(path, ([E2eData]) { E2eData { go_op: "PAND", asm: "PAND P4.B, P2.B, P1.Z, P14.B                      ", binary: "// 4e440425" }, E2eData { go_op: "CMPLE", asm: "// TODO: CMPLE" }, E2eData { go_op: "ZABS", asm: "ZABS Z1.B, P2.M, Z3.B   ", binary: "// 63a8040a" } })
    let (got, err) = os::read_file(path)
    if err != nil {
        t.fatal(err)
    }
    let want = PINS_HEADER + "4e440425|\tPAND P4.B, P2.B, P1.Z, P14.B\n63a8040a|\tZABS Z1.B, P2.M, Z3.B\n"
    if (got as string) != want {
        t.errorf("got\n%s\nwant\n%s", got, want)
    }
}
