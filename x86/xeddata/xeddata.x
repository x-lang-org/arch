// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module xeddata

import os
import path.filepath

// WalkInsts calls visit function for each XED instruction found at $xedPath/all-dec-instructions.txt.
export function walk_insts(xed_path: string, visit: (&Inst) -> unit) -> Error {
    let (f, err) = os::open(filepath::join(xed_path, "all-dec-instructions.txt"))
    if err != nil {
        return err
    }
    for (obj, err_1) in read_objects(f) {
        if err_1 != nil {
            return err_1
        }
        for inst in obj.insts {
            visit(inst)
        }
    }
    return nil
}
