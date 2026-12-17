// Copyright 2024 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module s390xasm

// Typ1 - Instructions having different base and extended mnemonic strings.
//
//	These instructions have single M-field value and single offset.
struct Typ1ExtndMnics {
    export base_op_str: string `json:"BaseOpStr"`,
    export value: uint8 `json:"Value"`,
    export offset: uint8 `json:"Offset"`,
    export extn_op_str: string `json:"ExtnOpStr"`,
}

// Typ2 - Instructions having couple of extra strings added to the base mnemonic string,
//
//	depending on the condition code evaluation.
//	These instructions have single M-field value and single offset.
struct Typ2ExtndMnics {
    export value: uint8 `json:"Value"`,
    export offset: uint8 `json:"Offset"`,
    export extn_op_str: string `json:"ExtnOpStr"`,
}

// Typ3 - Instructions having couple of extra strings added to the base mnemonic string,
//
//	depending on the condition code evaluation.
//	These instructions have two M-field values and two offsets.
struct Typ3ExtndMnics {
    export value1: uint8 `json:"Value1"`,
    export value2: uint8 `json:"Value2"`,
    export offset1: uint8 `json:"Offset1"`,
    export offset2: uint8 `json:"Offset2"`,
    export extn_op_str: string `json:"ExtnOpStr"`,
}

// Typ4 - Instructions having different base and extended mnemonic strings.
//
//	These instructions have two M-field values and two offsets.
struct Typ4ExtndMnics {
    export base_op_str: string `json:"BaseOpStr"`,
    export value1: uint8 `json:"Value1"`,
    export value2: uint8 `json:"Value2"`,
    export offset1: uint8 `json:"Offset1"`,
    export offset2: uint8 `json:"Offset2"`,
    export extn_op_str: string `json:"ExtnOpStr"`,
}

// Typ5 - Instructions having different base and extended mnemonic strings.
//
//	These instructions have three M-field values and three offsets.
struct Typ5ExtndMnics {
    export base_op_str: string `json:"BaseOpStr"`,
    export value1: uint8 `json:"Value1"`,
    export value2: uint8 `json:"Value2"`,
    export value3: uint8 `json:"Value3"`,
    export offset1: uint8 `json:"Offset1"`,
    export offset2: uint8 `json:"Offset2"`,
    export offset3: uint8 `json:"Offset3"`,
    export extn_op_str: string `json:"ExtnOpStr"`,
}

// "func Handleextndmnemonic" - This is the function where the extended mnemonic logic
// is implemented. This function defines various structures to keep a list of base
// instructions and their extended mnemonic strings. These structure will also have
// M-field values and offset values defined, based on their type.
// HandleExtndMnemonic takes "inst" structure as the input variable.
// Inst structure will have all the details related to an instruction. Based on the
// opcode base string, a switch-case statement is executed. In that, based on the
// M-field value and the offset value of that particular M-field, extended mnemonic
// string is either searched or constructed by adding couple of extra strings to the base
// opcode string from one of the structure defined below.
export function handle_extnd_mnemonic(mutable inst: &Inst) -> string {
    let brnch_instr_extnd_mnics = ([Typ1ExtndMnics]) { Typ1ExtndMnics { base_op_str: "bic", value: 1, offset: 0, extn_op_str: "bio" }, Typ1ExtndMnics { base_op_str: "bic", value: 2, offset: 0, extn_op_str: "bih" }, Typ1ExtndMnics { base_op_str: "bic", value: 4, offset: 0, extn_op_str: "bil" }, Typ1ExtndMnics { base_op_str: "bic", value: 7, offset: 0, extn_op_str: "bine" }, Typ1ExtndMnics { base_op_str: "bic", value: 8, offset: 0, extn_op_str: "bie" }, Typ1ExtndMnics { base_op_str: "bic", value: 11, offset: 0, extn_op_str: "binl" }, Typ1ExtndMnics { base_op_str: "bic", value: 13, offset: 0, extn_op_str: "binh" }, Typ1ExtndMnics { base_op_str: "bic", value: 14, offset: 0, extn_op_str: "bino" }, Typ1ExtndMnics { base_op_str: "bic", value: 15, offset: 0, extn_op_str: "bi" }, Typ1ExtndMnics { base_op_str: "bcr", value: 0, offset: 0, extn_op_str: "nopr" }, Typ1ExtndMnics { base_op_str: "bcr", value: 1, offset: 0, extn_op_str: "bor" }, Typ1ExtndMnics { base_op_str: "bcr", value: 2, offset: 0, extn_op_str: "bhr" }, Typ1ExtndMnics { base_op_str: "bcr", value: 4, offset: 0, extn_op_str: "blr" }, Typ1ExtndMnics { base_op_str: "bcr", value: 7, offset: 0, extn_op_str: "bner" }, Typ1ExtndMnics { base_op_str: "bcr", value: 8, offset: 0, extn_op_str: "ber" }, Typ1ExtndMnics { base_op_str: "bcr", value: 11, offset: 0, extn_op_str: "bnlr" }, Typ1ExtndMnics { base_op_str: "bcr", value: 13, offset: 0, extn_op_str: "bnhr" }, Typ1ExtndMnics { base_op_str: "bcr", value: 14, offset: 0, extn_op_str: "bnor" }, Typ1ExtndMnics { base_op_str: "bcr", value: 15, offset: 0, extn_op_str: "br" }, Typ1ExtndMnics { base_op_str: "bc", value: 0, offset: 0, extn_op_str: "nopr" }, Typ1ExtndMnics { base_op_str: "bc", value: 1, offset: 0, extn_op_str: "bo" }, Typ1ExtndMnics { base_op_str: "bc", value: 2, offset: 0, extn_op_str: "bh" }, Typ1ExtndMnics { base_op_str: "bc", value: 4, offset: 0, extn_op_str: "bl" }, Typ1ExtndMnics { base_op_str: "bc", value: 7, offset: 0, extn_op_str: "bne" }, Typ1ExtndMnics { base_op_str: "bc", value: 8, offset: 0, extn_op_str: "be" }, Typ1ExtndMnics { base_op_str: "bc", value: 11, offset: 0, extn_op_str: "bnl" }, Typ1ExtndMnics { base_op_str: "bc", value: 13, offset: 0, extn_op_str: "bnh" }, Typ1ExtndMnics { base_op_str: "bc", value: 14, offset: 0, extn_op_str: "bno" }, Typ1ExtndMnics { base_op_str: "bc", value: 15, offset: 0, extn_op_str: "b" }, Typ1ExtndMnics { base_op_str: "brc", value: 0, offset: 0, extn_op_str: "jnop" }, Typ1ExtndMnics { base_op_str: "brc", value: 1, offset: 0, extn_op_str: "jo" }, Typ1ExtndMnics { base_op_str: "brc", value: 2, offset: 0, extn_op_str: "jh" }, Typ1ExtndMnics { base_op_str: "brc", value: 4, offset: 0, extn_op_str: "jl" }, Typ1ExtndMnics { base_op_str: "brc", value: 7, offset: 0, extn_op_str: "jne" }, Typ1ExtndMnics { base_op_str: "brc", value: 8, offset: 0, extn_op_str: "je" }, Typ1ExtndMnics { base_op_str: "brc", value: 11, offset: 0, extn_op_str: "jnl" }, Typ1ExtndMnics { base_op_str: "brc", value: 13, offset: 0, extn_op_str: "jnh" }, Typ1ExtndMnics { base_op_str: "brc", value: 14, offset: 0, extn_op_str: "jno" }, Typ1ExtndMnics { base_op_str: "brc", value: 15, offset: 0, extn_op_str: "j" }, Typ1ExtndMnics { base_op_str: "brcl", value: 0, offset: 0, extn_op_str: "jgnop" }, Typ1ExtndMnics { base_op_str: "brcl", value: 1, offset: 0, extn_op_str: "jgo" }, Typ1ExtndMnics { base_op_str: "brcl", value: 2, offset: 0, extn_op_str: "jgh" }, Typ1ExtndMnics { base_op_str: "brcl", value: 4, offset: 0, extn_op_str: "jgl" }, Typ1ExtndMnics { base_op_str: "brcl", value: 7, offset: 0, extn_op_str: "jgne" }, Typ1ExtndMnics { base_op_str: "brcl", value: 8, offset: 0, extn_op_str: "jge" }, Typ1ExtndMnics { base_op_str: "brcl", value: 11, offset: 0, extn_op_str: "jgnl" }, Typ1ExtndMnics { base_op_str: "brcl", value: 13, offset: 0, extn_op_str: "jgnh" }, Typ1ExtndMnics { base_op_str: "brcl", value: 14, offset: 0, extn_op_str: "jgno" }, Typ1ExtndMnics { base_op_str: "brcl", value: 15, offset: 0, extn_op_str: "jg" } }
    let mutable cmp_instr_extnd_mnics = ([Typ2ExtndMnics]) { Typ2ExtndMnics { value: 2, offset: 2, extn_op_str: "h" }, Typ2ExtndMnics { value: 4, offset: 2, extn_op_str: "l" }, Typ2ExtndMnics { value: 6, offset: 2, extn_op_str: "ne" }, Typ2ExtndMnics { value: 8, offset: 2, extn_op_str: "e" }, Typ2ExtndMnics { value: 10, offset: 2, extn_op_str: "nl" }, Typ2ExtndMnics { value: 12, offset: 2, extn_op_str: "nh" } }
    let mutable ld_st_instr_extnd_mnics = ([Typ2ExtndMnics]) { Typ2ExtndMnics { value: 1, offset: 2, extn_op_str: "o" }, Typ2ExtndMnics { value: 2, offset: 2, extn_op_str: "h" }, Typ2ExtndMnics { value: 3, offset: 2, extn_op_str: "nle" }, Typ2ExtndMnics { value: 4, offset: 2, extn_op_str: "l" }, Typ2ExtndMnics { value: 5, offset: 2, extn_op_str: "nhe" }, Typ2ExtndMnics { value: 6, offset: 2, extn_op_str: "lh" }, Typ2ExtndMnics { value: 7, offset: 2, extn_op_str: "ne" }, Typ2ExtndMnics { value: 8, offset: 2, extn_op_str: "e" }, Typ2ExtndMnics { value: 9, offset: 2, extn_op_str: "nlh" }, Typ2ExtndMnics { value: 10, offset: 2, extn_op_str: "he" }, Typ2ExtndMnics { value: 11, offset: 2, extn_op_str: "nl" }, Typ2ExtndMnics { value: 12, offset: 2, extn_op_str: "le" }, Typ2ExtndMnics { value: 13, offset: 2, extn_op_str: "nh" }, Typ2ExtndMnics { value: 14, offset: 2, extn_op_str: "no" } }
    let vec_instr_extnd_mnics = ([Typ2ExtndMnics]) { Typ2ExtndMnics { value: 0, offset: 3, extn_op_str: "b" }, Typ2ExtndMnics { value: 1, offset: 3, extn_op_str: "h" }, Typ2ExtndMnics { value: 2, offset: 3, extn_op_str: "f" }, Typ2ExtndMnics { value: 3, offset: 3, extn_op_str: "g" }, Typ2ExtndMnics { value: 4, offset: 3, extn_op_str: "q" }, Typ2ExtndMnics { value: 6, offset: 3, extn_op_str: "lf" } }
    let vec2_instr_extnd_mnics = ([Typ3ExtndMnics]) { Typ3ExtndMnics { value1: 0, value2: 0, offset1: 3, offset2: 4, extn_op_str: "b" }, Typ3ExtndMnics { value1: 1, value2: 0, offset1: 3, offset2: 4, extn_op_str: "h" }, Typ3ExtndMnics { value1: 2, value2: 0, offset1: 3, offset2: 4, extn_op_str: "f" }, Typ3ExtndMnics { value1: 3, value2: 0, offset1: 3, offset2: 4, extn_op_str: "g" }, Typ3ExtndMnics { value1: 0, value2: 1, offset1: 3, offset2: 4, extn_op_str: "bs" }, Typ3ExtndMnics { value1: 1, value2: 1, offset1: 3, offset2: 4, extn_op_str: "hs" }, Typ3ExtndMnics { value1: 2, value2: 1, offset1: 3, offset2: 4, extn_op_str: "fs" }, Typ3ExtndMnics { value1: 3, value2: 1, offset1: 3, offset2: 4, extn_op_str: "gs" } }
    let vec21_instr_extnd_mnics = ([Typ3ExtndMnics]) { Typ3ExtndMnics { value1: 0, value2: 0, offset1: 3, offset2: 4, extn_op_str: "b" }, Typ3ExtndMnics { value1: 1, value2: 0, offset1: 3, offset2: 4, extn_op_str: "h" }, Typ3ExtndMnics { value1: 2, value2: 0, offset1: 3, offset2: 4, extn_op_str: "f" }, Typ3ExtndMnics { value1: 0, value2: 1, offset1: 3, offset2: 4, extn_op_str: "bs" }, Typ3ExtndMnics { value1: 1, value2: 1, offset1: 3, offset2: 4, extn_op_str: "hs" }, Typ3ExtndMnics { value1: 2, value2: 1, offset1: 3, offset2: 4, extn_op_str: "fs" }, Typ3ExtndMnics { value1: 0, value2: 2, offset1: 3, offset2: 4, extn_op_str: "zb" }, Typ3ExtndMnics { value1: 1, value2: 2, offset1: 3, offset2: 4, extn_op_str: "zh" }, Typ3ExtndMnics { value1: 2, value2: 2, offset1: 3, offset2: 4, extn_op_str: "zf" }, Typ3ExtndMnics { value1: 0, value2: 3, offset1: 3, offset2: 4, extn_op_str: "zbs" }, Typ3ExtndMnics { value1: 1, value2: 3, offset1: 3, offset2: 4, extn_op_str: "zhs" }, Typ3ExtndMnics { value1: 2, value2: 3, offset1: 3, offset2: 4, extn_op_str: "zfs" } }
    let vec3_instr_extnd_mnics = ([Typ3ExtndMnics]) { Typ3ExtndMnics { value1: 2, value2: 0, offset1: 2, offset2: 3, extn_op_str: "sb" }, Typ3ExtndMnics { value1: 3, value2: 0, offset1: 2, offset2: 3, extn_op_str: "db" }, Typ3ExtndMnics { value1: 4, value2: 0, offset1: 2, offset2: 3, extn_op_str: "xb" } }
    let vec4_instr_extnd_mnics = ([Typ4ExtndMnics]) { Typ4ExtndMnics { base_op_str: "vfa", value1: 2, value2: 0, offset1: 3, offset2: 4, extn_op_str: "vfasb" }, Typ4ExtndMnics { base_op_str: "vfa", value1: 3, value2: 0, offset1: 3, offset2: 4, extn_op_str: "vfadb" }, Typ4ExtndMnics { base_op_str: "vfa", value1: 2, value2: 8, offset1: 3, offset2: 4, extn_op_str: "wfasb" }, Typ4ExtndMnics { base_op_str: "vfa", value1: 3, value2: 8, offset1: 3, offset2: 4, extn_op_str: "wfadb" }, Typ4ExtndMnics { base_op_str: "vfa", value1: 4, value2: 8, offset1: 3, offset2: 4, extn_op_str: "wfaxb" }, Typ4ExtndMnics { base_op_str: "vfd", value1: 2, value2: 0, offset1: 3, offset2: 4, extn_op_str: "vfdsb" }, Typ4ExtndMnics { base_op_str: "vfd", value1: 3, value2: 0, offset1: 3, offset2: 4, extn_op_str: "vfddb" }, Typ4ExtndMnics { base_op_str: "vfd", value1: 2, value2: 8, offset1: 3, offset2: 4, extn_op_str: "wfdsb" }, Typ4ExtndMnics { base_op_str: "vfd", value1: 3, value2: 8, offset1: 3, offset2: 4, extn_op_str: "wfddb" }, Typ4ExtndMnics { base_op_str: "vfd", value1: 4, value2: 8, offset1: 3, offset2: 4, extn_op_str: "wfdxb" }, Typ4ExtndMnics { base_op_str: "vfll", value1: 2, value2: 0, offset1: 2, offset2: 3, extn_op_str: "vflfs" }, Typ4ExtndMnics { base_op_str: "vfll", value1: 2, value2: 8, offset1: 2, offset2: 3, extn_op_str: "wflls" }, Typ4ExtndMnics { base_op_str: "vfll", value1: 3, value2: 8, offset1: 2, offset2: 3, extn_op_str: "wflld" }, Typ4ExtndMnics { base_op_str: "vfmax", value1: 2, value2: 0, offset1: 3, offset2: 4, extn_op_str: "vfmaxsb" }, Typ4ExtndMnics { base_op_str: "vfmax", value1: 3, value2: 0, offset1: 3, offset2: 4, extn_op_str: "vfmaxdb" }, Typ4ExtndMnics { base_op_str: "vfmax", value1: 2, value2: 8, offset1: 3, offset2: 4, extn_op_str: "wfmaxsb" }, Typ4ExtndMnics { base_op_str: "vfmax", value1: 3, value2: 8, offset1: 3, offset2: 4, extn_op_str: "wfmaxdb" }, Typ4ExtndMnics { base_op_str: "vfmax", value1: 4, value2: 8, offset1: 3, offset2: 4, extn_op_str: "wfmaxxb" }, Typ4ExtndMnics { base_op_str: "vfmin", value1: 2, value2: 0, offset1: 3, offset2: 4, extn_op_str: "vfminsb" }, Typ4ExtndMnics { base_op_str: "vfmin", value1: 3, value2: 0, offset1: 3, offset2: 4, extn_op_str: "vfmindb" }, Typ4ExtndMnics { base_op_str: "vfmin", value1: 2, value2: 8, offset1: 3, offset2: 4, extn_op_str: "wfminsb" }, Typ4ExtndMnics { base_op_str: "vfmin", value1: 3, value2: 8, offset1: 3, offset2: 4, extn_op_str: "wfmindb" }, Typ4ExtndMnics { base_op_str: "vfmin", value1: 4, value2: 8, offset1: 3, offset2: 4, extn_op_str: "wfminxb" }, Typ4ExtndMnics { base_op_str: "vfm", value1: 2, value2: 0, offset1: 3, offset2: 4, extn_op_str: "vfmsb" }, Typ4ExtndMnics { base_op_str: "vfm", value1: 3, value2: 0, offset1: 3, offset2: 4, extn_op_str: "vfmdb" }, Typ4ExtndMnics { base_op_str: "vfm", value1: 2, value2: 8, offset1: 3, offset2: 4, extn_op_str: "wfmsb" }, Typ4ExtndMnics { base_op_str: "vfm", value1: 3, value2: 8, offset1: 3, offset2: 4, extn_op_str: "wfmdb" }, Typ4ExtndMnics { base_op_str: "vfm", value1: 4, value2: 8, offset1: 3, offset2: 4, extn_op_str: "wfmxb" }, Typ4ExtndMnics { base_op_str: "vfsq", value1: 2, value2: 0, offset1: 3, offset2: 4, extn_op_str: "vfsqsb" }, Typ4ExtndMnics { base_op_str: "vfsq", value1: 3, value2: 0, offset1: 3, offset2: 4, extn_op_str: "vfsqdb" }, Typ4ExtndMnics { base_op_str: "vfsq", value1: 2, value2: 8, offset1: 3, offset2: 4, extn_op_str: "wfsqsb" }, Typ4ExtndMnics { base_op_str: "vfsq", value1: 3, value2: 8, offset1: 3, offset2: 4, extn_op_str: "wfsqdb" }, Typ4ExtndMnics { base_op_str: "vfsq", value1: 4, value2: 8, offset1: 3, offset2: 4, extn_op_str: "wfsqxb" }, Typ4ExtndMnics { base_op_str: "vfs", value1: 2, value2: 0, offset1: 3, offset2: 4, extn_op_str: "vfssb" }, Typ4ExtndMnics { base_op_str: "vfs", value1: 3, value2: 0, offset1: 3, offset2: 4, extn_op_str: "vfsdb" }, Typ4ExtndMnics { base_op_str: "vfs", value1: 2, value2: 8, offset1: 3, offset2: 4, extn_op_str: "wfssb" }, Typ4ExtndMnics { base_op_str: "vfs", value1: 3, value2: 8, offset1: 3, offset2: 4, extn_op_str: "wfsdb" }, Typ4ExtndMnics { base_op_str: "vfs", value1: 4, value2: 8, offset1: 3, offset2: 4, extn_op_str: "wfsxb" }, Typ4ExtndMnics { base_op_str: "vftci", value1: 2, value2: 0, offset1: 3, offset2: 4, extn_op_str: "vftcisb" }, Typ4ExtndMnics { base_op_str: "vftci", value1: 3, value2: 0, offset1: 3, offset2: 4, extn_op_str: "vftcidb" }, Typ4ExtndMnics { base_op_str: "vftci", value1: 2, value2: 8, offset1: 3, offset2: 4, extn_op_str: "wftcisb" }, Typ4ExtndMnics { base_op_str: "vftci", value1: 3, value2: 8, offset1: 3, offset2: 4, extn_op_str: "wftcidb" }, Typ4ExtndMnics { base_op_str: "vftci", value1: 4, value2: 8, offset1: 3, offset2: 4, extn_op_str: "wftcixb" } }
    let vec6_instr_extnd_mnics = ([Typ5ExtndMnics]) { Typ5ExtndMnics { base_op_str: "vfce", value1: 2, value2: 0, value3: 0, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "vfcesb" }, Typ5ExtndMnics { base_op_str: "vfce", value1: 2, value2: 0, value3: 1, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "vfcesbs" }, Typ5ExtndMnics { base_op_str: "vfce", value1: 3, value2: 0, value3: 0, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "vfcedb" }, Typ5ExtndMnics { base_op_str: "vfce", value1: 3, value2: 0, value3: 1, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "vfcedbs" }, Typ5ExtndMnics { base_op_str: "vfce", value1: 2, value2: 8, value3: 0, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfcesb" }, Typ5ExtndMnics { base_op_str: "vfce", value1: 2, value2: 8, value3: 1, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfcesbs" }, Typ5ExtndMnics { base_op_str: "vfce", value1: 3, value2: 8, value3: 0, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfcedb" }, Typ5ExtndMnics { base_op_str: "vfce", value1: 3, value2: 8, value3: 1, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfcedbs" }, Typ5ExtndMnics { base_op_str: "vfce", value1: 4, value2: 8, value3: 0, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfcexb" }, Typ5ExtndMnics { base_op_str: "vfce", value1: 4, value2: 8, value3: 1, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfcexbs" }, Typ5ExtndMnics { base_op_str: "vfce", value1: 2, value2: 4, value3: 0, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "vfkesb" }, Typ5ExtndMnics { base_op_str: "vfce", value1: 2, value2: 4, value3: 1, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "vfkesbs" }, Typ5ExtndMnics { base_op_str: "vfce", value1: 3, value2: 4, value3: 0, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "vfkedb" }, Typ5ExtndMnics { base_op_str: "vfce", value1: 3, value2: 4, value3: 1, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "vfkedbs" }, Typ5ExtndMnics { base_op_str: "vfce", value1: 2, value2: 12, value3: 0, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfkesb" }, Typ5ExtndMnics { base_op_str: "vfce", value1: 2, value2: 12, value3: 1, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfkesbs" }, Typ5ExtndMnics { base_op_str: "vfce", value1: 3, value2: 12, value3: 0, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfkedb" }, Typ5ExtndMnics { base_op_str: "vfce", value1: 3, value2: 12, value3: 1, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfkedbs" }, Typ5ExtndMnics { base_op_str: "vfce", value1: 4, value2: 12, value3: 0, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfkexb" }, Typ5ExtndMnics { base_op_str: "vfce", value1: 4, value2: 12, value3: 1, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfkexbs" }, Typ5ExtndMnics { base_op_str: "vfch", value1: 2, value2: 0, value3: 0, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "vfchsb" }, Typ5ExtndMnics { base_op_str: "vfch", value1: 2, value2: 0, value3: 1, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "vfchsbs" }, Typ5ExtndMnics { base_op_str: "vfch", value1: 3, value2: 0, value3: 0, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "vfchdb" }, Typ5ExtndMnics { base_op_str: "vfch", value1: 3, value2: 0, value3: 1, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "vfchdbs" }, Typ5ExtndMnics { base_op_str: "vfch", value1: 2, value2: 8, value3: 0, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfchsb" }, Typ5ExtndMnics { base_op_str: "vfch", value1: 2, value2: 8, value3: 1, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfchsbs" }, Typ5ExtndMnics { base_op_str: "vfch", value1: 3, value2: 8, value3: 0, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfchdb" }, Typ5ExtndMnics { base_op_str: "vfch", value1: 3, value2: 8, value3: 1, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfchdbs" }, Typ5ExtndMnics { base_op_str: "vfch", value1: 4, value2: 8, value3: 0, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfchxb" }, Typ5ExtndMnics { base_op_str: "vfch", value1: 4, value2: 8, value3: 1, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfchxbs" }, Typ5ExtndMnics { base_op_str: "vfch", value1: 2, value2: 4, value3: 0, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "vfkhsb" }, Typ5ExtndMnics { base_op_str: "vfch", value1: 2, value2: 4, value3: 1, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "vfkhsbs" }, Typ5ExtndMnics { base_op_str: "vfch", value1: 3, value2: 4, value3: 0, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "vfkhdb" }, Typ5ExtndMnics { base_op_str: "vfch", value1: 3, value2: 4, value3: 1, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "vfkhdbs" }, Typ5ExtndMnics { base_op_str: "vfch", value1: 2, value2: 12, value3: 0, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfkhsb" }, Typ5ExtndMnics { base_op_str: "vfch", value1: 2, value2: 12, value3: 1, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfkhsbs" }, Typ5ExtndMnics { base_op_str: "vfch", value1: 3, value2: 12, value3: 0, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfkhdb" }, Typ5ExtndMnics { base_op_str: "vfch", value1: 3, value2: 12, value3: 1, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfkhdbs" }, Typ5ExtndMnics { base_op_str: "vfch", value1: 4, value2: 12, value3: 0, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfkhxb" }, Typ5ExtndMnics { base_op_str: "vfch", value1: 4, value2: 12, value3: 1, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfkhxbs" }, Typ5ExtndMnics { base_op_str: "vfche", value1: 2, value2: 0, value3: 0, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "vfchesb" }, Typ5ExtndMnics { base_op_str: "vfche", value1: 2, value2: 0, value3: 1, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "vfchesbs" }, Typ5ExtndMnics { base_op_str: "vfche", value1: 3, value2: 0, value3: 0, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "vfchedb" }, Typ5ExtndMnics { base_op_str: "vfche", value1: 3, value2: 0, value3: 1, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "vfchedbs" }, Typ5ExtndMnics { base_op_str: "vfche", value1: 2, value2: 8, value3: 0, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfchesb" }, Typ5ExtndMnics { base_op_str: "vfche", value1: 2, value2: 8, value3: 1, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfchesbs" }, Typ5ExtndMnics { base_op_str: "vfche", value1: 3, value2: 8, value3: 0, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfchedb" }, Typ5ExtndMnics { base_op_str: "vfche", value1: 3, value2: 8, value3: 1, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfchedbs" }, Typ5ExtndMnics { base_op_str: "vfche", value1: 4, value2: 8, value3: 0, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfchexb" }, Typ5ExtndMnics { base_op_str: "vfche", value1: 4, value2: 8, value3: 1, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfchexbs" }, Typ5ExtndMnics { base_op_str: "vfche", value1: 2, value2: 4, value3: 0, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "vfkhesb" }, Typ5ExtndMnics { base_op_str: "vfche", value1: 2, value2: 4, value3: 1, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "vfkhesbs" }, Typ5ExtndMnics { base_op_str: "vfche", value1: 3, value2: 4, value3: 0, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "vfkhedb" }, Typ5ExtndMnics { base_op_str: "vfche", value1: 3, value2: 4, value3: 1, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "vfkhedbs" }, Typ5ExtndMnics { base_op_str: "vfche", value1: 2, value2: 12, value3: 0, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfkhesb" }, Typ5ExtndMnics { base_op_str: "vfche", value1: 2, value2: 12, value3: 1, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfkhesbs" }, Typ5ExtndMnics { base_op_str: "vfche", value1: 3, value2: 12, value3: 0, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfkhedb" }, Typ5ExtndMnics { base_op_str: "vfche", value1: 3, value2: 12, value3: 1, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfkhedbs" }, Typ5ExtndMnics { base_op_str: "vfche", value1: 4, value2: 12, value3: 0, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfkhexb" }, Typ5ExtndMnics { base_op_str: "vfche", value1: 4, value2: 12, value3: 1, offset1: 3, offset2: 4, offset3: 5, extn_op_str: "wfkhexbs" }, Typ5ExtndMnics { base_op_str: "vfpso", value1: 2, value2: 0, value3: 0, offset1: 2, offset2: 3, offset3: 4, extn_op_str: "vflcsb" }, Typ5ExtndMnics { base_op_str: "vfpso", value1: 2, value2: 8, value3: 0, offset1: 2, offset2: 3, offset3: 4, extn_op_str: "wflcsb" }, Typ5ExtndMnics { base_op_str: "vfpso", value1: 2, value2: 0, value3: 1, offset1: 2, offset2: 3, offset3: 4, extn_op_str: "vflnsb" }, Typ5ExtndMnics { base_op_str: "vfpso", value1: 2, value2: 8, value3: 1, offset1: 2, offset2: 3, offset3: 4, extn_op_str: "wflnsb" }, Typ5ExtndMnics { base_op_str: "vfpso", value1: 2, value2: 0, value3: 2, offset1: 2, offset2: 3, offset3: 4, extn_op_str: "vflpsb" }, Typ5ExtndMnics { base_op_str: "vfpso", value1: 2, value2: 8, value3: 2, offset1: 2, offset2: 3, offset3: 4, extn_op_str: "wflpsb" }, Typ5ExtndMnics { base_op_str: "vfpso", value1: 3, value2: 0, value3: 0, offset1: 2, offset2: 3, offset3: 4, extn_op_str: "vflcdb" }, Typ5ExtndMnics { base_op_str: "vfpso", value1: 3, value2: 8, value3: 0, offset1: 2, offset2: 3, offset3: 4, extn_op_str: "wflcdb" }, Typ5ExtndMnics { base_op_str: "vfpso", value1: 3, value2: 0, value3: 1, offset1: 2, offset2: 3, offset3: 4, extn_op_str: "vflndb" }, Typ5ExtndMnics { base_op_str: "vfpso", value1: 3, value2: 8, value3: 1, offset1: 2, offset2: 3, offset3: 4, extn_op_str: "wflndb" }, Typ5ExtndMnics { base_op_str: "vfpso", value1: 3, value2: 0, value3: 2, offset1: 2, offset2: 3, offset3: 4, extn_op_str: "vflpdb" }, Typ5ExtndMnics { base_op_str: "vfpso", value1: 3, value2: 8, value3: 2, offset1: 2, offset2: 3, offset3: 4, extn_op_str: "wflpdb" }, Typ5ExtndMnics { base_op_str: "vfpso", value1: 4, value2: 8, value3: 0, offset1: 2, offset2: 3, offset3: 4, extn_op_str: "wflcxb" }, Typ5ExtndMnics { base_op_str: "vfpso", value1: 4, value2: 8, value3: 1, offset1: 2, offset2: 3, offset3: 4, extn_op_str: "wflnxb" }, Typ5ExtndMnics { base_op_str: "vfpso", value1: 4, value2: 8, value3: 2, offset1: 2, offset2: 3, offset3: 4, extn_op_str: "wflpxb" } }
    let vec7_instr_extnd_mnics = ([Typ4ExtndMnics]) { Typ4ExtndMnics { base_op_str: "vfma", value1: 0, value2: 2, offset1: 4, offset2: 5, extn_op_str: "vfmasb" }, Typ4ExtndMnics { base_op_str: "vfma", value1: 0, value2: 3, offset1: 4, offset2: 5, extn_op_str: "vfmadb" }, Typ4ExtndMnics { base_op_str: "vfma", value1: 8, value2: 2, offset1: 4, offset2: 5, extn_op_str: "wfmasb" }, Typ4ExtndMnics { base_op_str: "vfma", value1: 8, value2: 3, offset1: 4, offset2: 5, extn_op_str: "wfmadb" }, Typ4ExtndMnics { base_op_str: "vfma", value1: 8, value2: 4, offset1: 4, offset2: 5, extn_op_str: "wfmaxb" }, Typ4ExtndMnics { base_op_str: "vfms", value1: 0, value2: 2, offset1: 4, offset2: 5, extn_op_str: "vfmssb" }, Typ4ExtndMnics { base_op_str: "vfms", value1: 0, value2: 3, offset1: 4, offset2: 5, extn_op_str: "vfmsdb" }, Typ4ExtndMnics { base_op_str: "vfms", value1: 8, value2: 2, offset1: 4, offset2: 5, extn_op_str: "wfmssb" }, Typ4ExtndMnics { base_op_str: "vfms", value1: 8, value2: 3, offset1: 4, offset2: 5, extn_op_str: "wfmsdb" }, Typ4ExtndMnics { base_op_str: "vfms", value1: 8, value2: 4, offset1: 4, offset2: 5, extn_op_str: "wfmsxb" }, Typ4ExtndMnics { base_op_str: "vfnma", value1: 0, value2: 2, offset1: 4, offset2: 5, extn_op_str: "vfnmasb" }, Typ4ExtndMnics { base_op_str: "vfnma", value1: 0, value2: 3, offset1: 4, offset2: 5, extn_op_str: "vfnmadb" }, Typ4ExtndMnics { base_op_str: "vfnma", value1: 8, value2: 2, offset1: 4, offset2: 5, extn_op_str: "wfnmasb" }, Typ4ExtndMnics { base_op_str: "vfnma", value1: 8, value2: 3, offset1: 4, offset2: 5, extn_op_str: "wfnmadb" }, Typ4ExtndMnics { base_op_str: "vfnma", value1: 8, value2: 4, offset1: 4, offset2: 5, extn_op_str: "wfnmaxb" }, Typ4ExtndMnics { base_op_str: "vfnms", value1: 0, value2: 2, offset1: 4, offset2: 5, extn_op_str: "vfnmssb" }, Typ4ExtndMnics { base_op_str: "vfnms", value1: 0, value2: 3, offset1: 4, offset2: 5, extn_op_str: "vfnmsdb" }, Typ4ExtndMnics { base_op_str: "vfnms", value1: 8, value2: 2, offset1: 4, offset2: 5, extn_op_str: "wfnmssb" }, Typ4ExtndMnics { base_op_str: "vfnms", value1: 8, value2: 3, offset1: 4, offset2: 5, extn_op_str: "wfnmsdb" }, Typ4ExtndMnics { base_op_str: "vfnms", value1: 8, value2: 4, offset1: 4, offset2: 5, extn_op_str: "wfnmsxb" } }
    let op_string = inst.op.string()
    let mutable new_op_str = op_string
    if inst.enc == 0 {
        return ".long 0x0"
    } else if inst.op == 0 {
        return "error: unknown instruction"
    }
    when op_string is {
        "bic" | "bcr" | "bc" | "brc" | "brcl" => {
            {
                let mutable i = 0
                while i < brnch_instr_extnd_mnics.length() {
                    if (op_string == brnch_instr_extnd_mnics[i].base_op_str) and ((assert_as<Mask>(inst.args[brnch_instr_extnd_mnics[i].offset]) as uint8) == brnch_instr_extnd_mnics[i].value) {
                        new_op_str = brnch_instr_extnd_mnics[i].extn_op_str
                        remove_arg(inst, (brnch_instr_extnd_mnics[i].offset as int8))
                        break
                    }
                    i += 1
                }
            }
        }
        "crb" | "cgrb" | "crj" | "cgrj" | "crt" | "cgrt" | "cib" | "cgib" | "cij" | "cgij" | "cit" | "cgit" | "clrb" | "clgrb" | "clrj" | "clgrj" | "clrt" | "clgrt" | "clt" | "clgt" | "clib" | "clgib" | "clij" | "clgij" | "clfit" | "clgit" => {
            {
                let mutable i_1 = 0
                while i_1 < cmp_instr_extnd_mnics.length() {
                    if (op_string == "clt") or (op_string == "clgt") {
                        cmp_instr_extnd_mnics[i_1].offset = 1
                    }
                    if (assert_as<Mask>(inst.args[cmp_instr_extnd_mnics[i_1].offset]) as uint8) == cmp_instr_extnd_mnics[i_1].value {
                        new_op_str = op_string + cmp_instr_extnd_mnics[i_1].extn_op_str
                        remove_arg(inst, (cmp_instr_extnd_mnics[i_1].offset as int8))
                        break
                    }
                    i_1 += 1
                }
            }
        }
        "lochhi" | "lochi" | "locghi" | "locfhr" | "locfh" | "locr" | "locgr" | "loc" | "locg" | "selr" | "selgr" | "selfhr" | "stocfh" | "stoc" | "stocg" => {
            {
                let mutable i_2 = 0
                while i_2 < ld_st_instr_extnd_mnics.length() {
                    if (op_string == "locfh") or (op_string == "loc") or (op_string == "locg") or (op_string == "selr") or (op_string == "selgr") or (op_string == "selfhr") or (op_string == "stocfh") or (op_string == "stoc") or (op_string == "stocg") {
                        ld_st_instr_extnd_mnics[i_2].offset = 3
                    }
                    if (assert_as<Mask>(inst.args[ld_st_instr_extnd_mnics[i_2].offset]) as uint8) == ld_st_instr_extnd_mnics[i_2].value {
                        new_op_str = op_string + ld_st_instr_extnd_mnics[i_2].extn_op_str
                        remove_arg(inst, (ld_st_instr_extnd_mnics[i_2].offset as int8))
                        break
                    }
                    i_2 += 1
                }
            }
        }
        "vavg" | "vavgl" | "verllv" | "veslv" | "vesrav" | "vesrlv" | "vgfm" | "vgm" | "vmx" | "vmxl" | "vmrh" | "vmrl" | "vmn" | "vmnl" | "vrep" | "vclz" | "vctz" | "vec" | "vecl" | "vlc" | "vlp" | "vpopct" | "vrepi" | "verim" | "verll" | "vesl" | "vesra" | "vesrl" | "vgfma" | "vlrep" | "vlgv" | "vlvg" | "vlbrrep" | "vler" | "vlbr" | "vstbr" | "vster" | "vpk" | "vme" | "vmh" | "vmle" | "vmlh" | "vmlo" | "vml" | "vmo" | "vmae" | "vmale" | "vmalo" | "vmal" | "vmah" | "vmalh" | "vmao" | "vmph" | "vmplh" | "vupl" | "vupll" | "vscbi" | "vs" | "vsum" | "vsumg" | "vsumq" | "va" | "vacc" => {
            when op_string is {
                "vavg" | "vavgl" | "verllv" | "veslv" | "vesrav" | "vesrlv" | "vgfm" | "vgm" | "vmx" | "vmxl" | "vmrh" | "vmrl" | "vmn" | "vmnl" | "vrep" => {
                    {
                        let mutable i_3 = 0
                        while i_3 < (vec_instr_extnd_mnics.length() - 2) {
                            if (assert_as<Mask>(inst.args[vec_instr_extnd_mnics[i_3].offset]) as uint8) == vec_instr_extnd_mnics[i_3].value {
                                new_op_str = op_string + vec_instr_extnd_mnics[i_3].extn_op_str
                                remove_arg(inst, (vec_instr_extnd_mnics[i_3].offset as int8))
                                break
                            }
                            i_3 += 1
                        }
                    }
                }
                "vclz" | "vctz" | "vec" | "vecl" | "vlc" | "vlp" | "vpopct" | "vrepi" => {
                    {
                        let mutable i_4 = 0
                        while i_4 < (vec_instr_extnd_mnics.length() - 2) {
                            if (assert_as<Mask>(inst.args[vec_instr_extnd_mnics[i_4].offset - 1]) as uint8) == vec_instr_extnd_mnics[i_4].value {
                                new_op_str = op_string + vec_instr_extnd_mnics[i_4].extn_op_str
                                remove_arg(inst, ((vec_instr_extnd_mnics[i_4].offset - 1) as int8))
                                break
                            }
                            i_4 += 1
                        }
                    }
                }
                "verim" | "verll" | "vesl" | "vesra" | "vesrl" | "vgfma" | "vlrep" => {
                    {
                        let mutable i_5 = 0
                        while i_5 < (vec_instr_extnd_mnics.length() - 2) {
                            if (assert_as<Mask>(inst.args[vec_instr_extnd_mnics[i_5].offset + 1]) as uint8) == vec_instr_extnd_mnics[i_5].value {
                                new_op_str = op_string + vec_instr_extnd_mnics[i_5].extn_op_str
                                remove_arg(inst, ((vec_instr_extnd_mnics[i_5].offset + 1) as int8))
                                break
                            }
                            i_5 += 1
                        }
                    }
                }
                "vlgv" | "vlvg" => {
                    {
                        let mutable i_6 = 0
                        while i_6 < (vec_instr_extnd_mnics.length() - 2) {
                            if (assert_as<Mask>(inst.args[vec_instr_extnd_mnics[i_6].offset + 1]) as uint8) == vec_instr_extnd_mnics[i_6].value {
                                new_op_str = op_string + vec_instr_extnd_mnics[i_6].extn_op_str
                                remove_arg(inst, ((vec_instr_extnd_mnics[i_6].offset + 1) as int8))
                                break
                            }
                            i_6 += 1
                        }
                    }
                }
                "vlbrrep" | "vler" | "vster" => {
                    {
                        let mutable i_7 = 1
                        while i_7 < (vec_instr_extnd_mnics.length() - 2) {
                            if (assert_as<Mask>(inst.args[vec_instr_extnd_mnics[i_7].offset + 1]) as uint8) == vec_instr_extnd_mnics[i_7].value {
                                new_op_str = op_string + vec_instr_extnd_mnics[i_7].extn_op_str
                                remove_arg(inst, ((vec_instr_extnd_mnics[i_7].offset + 1) as int8))
                                break
                            }
                            i_7 += 1
                        }
                    }
                }
                "vpk" => {
                    {
                        let mutable i_8 = 1
                        while i_8 < (vec_instr_extnd_mnics.length() - 2) {
                            if (assert_as<Mask>(inst.args[vec_instr_extnd_mnics[i_8].offset]) as uint8) == vec_instr_extnd_mnics[i_8].value {
                                new_op_str = op_string + vec_instr_extnd_mnics[i_8].extn_op_str
                                remove_arg(inst, (vec_instr_extnd_mnics[i_8].offset as int8))
                                break
                            }
                            i_8 += 1
                        }
                    }
                }
                "vlbr" | "vstbr" => {
                    {
                        let mutable i_9 = 1
                        while i_9 < (vec_instr_extnd_mnics.length() - 1) {
                            if (assert_as<Mask>(inst.args[vec_instr_extnd_mnics[i_9].offset + 1]) as uint8) == vec_instr_extnd_mnics[i_9].value {
                                new_op_str = op_string + vec_instr_extnd_mnics[i_9].extn_op_str
                                remove_arg(inst, ((vec_instr_extnd_mnics[i_9].offset + 1) as int8))
                                break
                            }
                            i_9 += 1
                        }
                    }
                }
                "vme" | "vmh" | "vmle" | "vmlh" | "vmlo" | "vmo" => {
                    {
                        let mutable i_10 = 0
                        while i_10 < (vec_instr_extnd_mnics.length() - 3) {
                            if (assert_as<Mask>(inst.args[vec_instr_extnd_mnics[i_10].offset]) as uint8) == vec_instr_extnd_mnics[i_10].value {
                                new_op_str = op_string + vec_instr_extnd_mnics[i_10].extn_op_str
                                remove_arg(inst, (vec_instr_extnd_mnics[i_10].offset as int8))
                                break
                            }
                            i_10 += 1
                        }
                    }
                }
                "vml" => {
                    {
                        let mutable i_11 = 0
                        while i_11 < (vec_instr_extnd_mnics.length() - 3) {
                            if (assert_as<Mask>(inst.args[vec_instr_extnd_mnics[i_11].offset]) as uint8) == vec_instr_extnd_mnics[i_11].value {
                                if (assert_as<Mask>(inst.args[vec_instr_extnd_mnics[i_11].offset]) as uint8) == 1 {
                                    new_op_str = op_string + ("hw" as string)
                                } else {
                                    new_op_str = op_string + vec_instr_extnd_mnics[i_11].extn_op_str
                                }
                                remove_arg(inst, (vec_instr_extnd_mnics[i_11].offset as int8))
                                break
                            }
                            i_11 += 1
                        }
                    }
                }
                "vmae" | "vmale" | "vmalo" | "vmal" | "vmah" | "vmalh" | "vmao" => {
                    {
                        let mutable i_12 = 0
                        while i_12 < (vec_instr_extnd_mnics.length() - 3) {
                            if (assert_as<Mask>(inst.args[vec_instr_extnd_mnics[i_12].offset + 1]) as uint8) == vec_instr_extnd_mnics[i_12].value {
                                new_op_str = op_string + vec_instr_extnd_mnics[i_12].extn_op_str
                                remove_arg(inst, ((vec_instr_extnd_mnics[i_12].offset + 1) as int8))
                                break
                            }
                            i_12 += 1
                        }
                    }
                }
                "vmph" | "vmplh" | "vupl" | "vupll" => {
                    {
                        let mutable i_13 = 0
                        while i_13 < (vec_instr_extnd_mnics.length() - 3) {
                            if (assert_as<Mask>(inst.args[vec_instr_extnd_mnics[i_13].offset - 1]) as uint8) == vec_instr_extnd_mnics[i_13].value {
                                new_op_str = op_string + vec_instr_extnd_mnics[i_13].extn_op_str
                                remove_arg(inst, ((vec_instr_extnd_mnics[i_13].offset - 1) as int8))
                                break
                            }
                            i_13 += 1
                        }
                    }
                }
                "vscbi" | "vs" | "va" | "vacc" => {
                    {
                        let mutable i_14 = 0
                        while i_14 < (vec_instr_extnd_mnics.length() - 1) {
                            if (assert_as<Mask>(inst.args[vec_instr_extnd_mnics[i_14].offset]) as uint8) == vec_instr_extnd_mnics[i_14].value {
                                new_op_str = op_string + vec_instr_extnd_mnics[i_14].extn_op_str
                                remove_arg(inst, (vec_instr_extnd_mnics[i_14].offset as int8))
                                break
                            }
                            i_14 += 1
                        }
                    }
                }
                "vsum" | "vsumg" | "vsumq" => {
                    let mutable off: integer = 0
                    when op_string is {
                        "vsum" => {
                            off = 0
                        }
                        "vsumg" => {
                            off = 1
                        }
                        "vsumq" => {
                            off = 2
                        }
                    }
                    {
                        let mutable i_15 = off
                        while i_15 < ((vec_instr_extnd_mnics.length() - 4) + off) {
                            if (assert_as<Mask>(inst.args[vec_instr_extnd_mnics[i_15].offset]) as uint8) == vec_instr_extnd_mnics[i_15].value {
                                new_op_str = op_string + vec_instr_extnd_mnics[i_15].extn_op_str
                                remove_arg(inst, (vec_instr_extnd_mnics[i_15].offset as int8))
                                break
                            }
                            i_15 += 1
                        }
                    }
                }
            }
        }
        "vllez" => {
            {
                let mutable i_16 = 0
                while i_16 < vec_instr_extnd_mnics.length() {
                    if i_16 == 4 {
                        i_16 += 1
                        continue
                    }
                    if (assert_as<Mask>(inst.args[vec_instr_extnd_mnics[i_16].offset + 1]) as uint8) == vec_instr_extnd_mnics[i_16].value {
                        new_op_str = op_string + vec_instr_extnd_mnics[i_16].extn_op_str
                        remove_arg(inst, ((vec_instr_extnd_mnics[i_16].offset + 1) as int8))
                        break
                    }
                    i_16 += 1
                }
            }
        }
        "vgbm" => {
            if (assert_as<Imm>(inst.args[1]) as uint16) == (0 as uint16) {
                new_op_str = "vzeo"
                remove_arg(inst, (1 as int8))
            } else if (assert_as<Imm>(inst.args[1]) as uint16) == (0xFFFF as uint16) {
                new_op_str = "vone"
                remove_arg(inst, (1 as int8))
            }
        }
        "vno" => {
            if (assert_as<VReg>(inst.args[1]) as uint8) == (assert_as<VReg>(inst.args[2]) as uint8) {
                new_op_str = op_string + "t"
                remove_arg(inst, (2 as int8))
            }
        }
        "vmsl" => {
            if (assert_as<Mask>(inst.args[4]) as uint8) == (3 as uint8) {
                new_op_str = op_string + "g"
                remove_arg(inst, (4 as int8))
            }
        }
        "vflr" => {
            if ((assert_as<Mask>(inst.args[2]) as uint8) == (3 as uint8)) and (((assert_as<Mask>(inst.args[3]) >> 3) & 0x1) == 0x1) {
                inst.args[3] = (assert_as<Mask>(inst.args[3]) ^ 0x8)
                new_op_str = "wflrd"
                remove_arg(inst, (2 as int8))
            } else if ((assert_as<Mask>(inst.args[2]) as uint8) == (4 as uint8)) and (((assert_as<Mask>(inst.args[3]) >> 3) & 0x1) == 0x1) {
                inst.args[3] = (assert_as<Mask>(inst.args[3]) ^ 0x8)
                new_op_str = "wflrx"
                remove_arg(inst, (2 as int8))
            } else if (assert_as<Mask>(inst.args[2]) as uint8) == (3 as uint8) {
                new_op_str = "vflrd"
                remove_arg(inst, (2 as int8))
            }
        }
        "vllebrz" => {
            if (assert_as<Mask>(inst.args[4]) as uint8) == (1 as uint8) {
                new_op_str = op_string + "h"
                remove_arg(inst, (4 as int8))
            } else if (assert_as<Mask>(inst.args[4]) as uint8) == (2 as uint8) {
                new_op_str = op_string + "f"
                remove_arg(inst, (4 as int8))
            } else if (assert_as<Mask>(inst.args[4]) as uint8) == (3 as uint8) {
                new_op_str = "ldrv"
                remove_arg(inst, (4 as int8))
            } else if (assert_as<Mask>(inst.args[4]) as uint8) == (6 as uint8) {
                new_op_str = "lerv"
                remove_arg(inst, (4 as int8))
            }
        }
        "vschp" => {
            if (assert_as<Mask>(inst.args[3]) as uint8) == (2 as uint8) {
                new_op_str = "vschsp"
                remove_arg(inst, (3 as int8))
            } else if (assert_as<Mask>(inst.args[3]) as uint8) == (3 as uint8) {
                new_op_str = "vschdp"
                remove_arg(inst, (3 as int8))
            } else if (assert_as<Mask>(inst.args[3]) as uint8) == (4 as uint8) {
                new_op_str = "vschxp"
                remove_arg(inst, (3 as int8))
            }
        }
        "vsbcbi" | "vsbi" => {
            if (assert_as<Mask>(inst.args[4]) as uint8) == (4 as uint8) {
                new_op_str = op_string + vec_instr_extnd_mnics[4].extn_op_str
                remove_arg(inst, (4 as int8))
            }
        }
        "vac" | "vaccc" => {
            if (assert_as<Mask>(inst.args[4]) as uint8) == (4 as uint8) {
                new_op_str = op_string + vec_instr_extnd_mnics[4].extn_op_str
                remove_arg(inst, (4 as int8))
            }
        }
        "vceq" | "vch" | "vchl" => {
            {
                let mutable i_17 = 0
                while i_17 < (vec2_instr_extnd_mnics.length() - 6) {
                    if ((assert_as<Mask>(inst.args[vec2_instr_extnd_mnics[i_17].offset1]) as uint8) == vec2_instr_extnd_mnics[i_17].value1) and ((assert_as<Mask>(inst.args[vec2_instr_extnd_mnics[i_17].offset2]) as uint8) == vec2_instr_extnd_mnics[i_17].value2) {
                        new_op_str = op_string + vec2_instr_extnd_mnics[i_17].extn_op_str
                        remove_arg(inst, (vec2_instr_extnd_mnics[i_17].offset1 as int8))
                        remove_arg(inst, ((vec2_instr_extnd_mnics[i_17].offset2 - 1) as int8))
                        break
                    }
                    i_17 += 1
                }
            }
        }
        "vpks" | "vpkls" => {
            {
                let mutable i_18 = 1
                while i_18 < (vec2_instr_extnd_mnics.length() - 6) {
                    if i_18 == 4 {
                        i_18 += 1
                        continue
                    }
                    if ((assert_as<Mask>(inst.args[vec2_instr_extnd_mnics[i_18].offset1]) as uint8) == vec2_instr_extnd_mnics[i_18].value1) and ((assert_as<Mask>(inst.args[vec2_instr_extnd_mnics[i_18].offset2]) as uint8) == vec2_instr_extnd_mnics[i_18].value2) {
                        new_op_str = op_string + vec2_instr_extnd_mnics[i_18].extn_op_str
                        remove_arg(inst, (vec2_instr_extnd_mnics[i_18].offset1 as int8))
                        remove_arg(inst, ((vec2_instr_extnd_mnics[i_18].offset2 - 1) as int8))
                        break
                    }
                    i_18 += 1
                }
            }
        }
        "vfee" | "vfene" => {
            let mutable check: boolean = false
            {
                let mutable i_19 = 0
                while i_19 < vec21_instr_extnd_mnics.length() {
                    if ((assert_as<Mask>(inst.args[vec21_instr_extnd_mnics[i_19].offset1]) as uint8) == vec21_instr_extnd_mnics[i_19].value1) and ((assert_as<Mask>(inst.args[vec21_instr_extnd_mnics[i_19].offset2]) as uint8) == vec21_instr_extnd_mnics[i_19].value2) {
                        new_op_str = op_string + vec21_instr_extnd_mnics[i_19].extn_op_str
                        remove_arg(inst, (vec21_instr_extnd_mnics[i_19].offset1 as int8))
                        remove_arg(inst, ((vec21_instr_extnd_mnics[i_19].offset2 - 1) as int8))
                        check = true
                        break
                    }
                    i_19 += 1
                }
            }
            if not check {
                if ((assert_as<Mask>(inst.args[3]) as uint8) == 0) and ((assert_as<Mask>(inst.args[4]) as uint8) != (0 as uint8)) {
                    new_op_str = op_string + vec21_instr_extnd_mnics[0].extn_op_str
                    remove_arg(inst, (vec21_instr_extnd_mnics[0].offset1 as int8))
                } else if ((assert_as<Mask>(inst.args[3]) as uint8) == 1) and ((assert_as<Mask>(inst.args[4]) as uint8) != (0 as uint8)) {
                    new_op_str = op_string + vec21_instr_extnd_mnics[1].extn_op_str
                    remove_arg(inst, (vec21_instr_extnd_mnics[1].offset1 as int8))
                } else if ((assert_as<Mask>(inst.args[3]) as uint8) == 2) and ((assert_as<Mask>(inst.args[4]) as uint8) != (0 as uint8)) {
                    new_op_str = op_string + vec21_instr_extnd_mnics[2].extn_op_str
                    remove_arg(inst, (vec21_instr_extnd_mnics[2].offset1 as int8))
                } else if (assert_as<Mask>(inst.args[4]) as uint8) == 0 {
                    remove_arg(inst, (vec21_instr_extnd_mnics[2].offset2 as int8))
                }
            }
        }
        "vfae" | "vstrc" => {
            let mutable off_1 = (0 as uint8)
            let mutable check_1: boolean = false
            if op_string == "vstrc" {
                off_1 = (1 as uint8)
            }
            {
                let mutable i_20 = 0
                while i_20 < (vec21_instr_extnd_mnics.length() - 9) {
                    if ((assert_as<Mask>(inst.args[vec21_instr_extnd_mnics[i_20].offset1 + off_1]) as uint8) == vec21_instr_extnd_mnics[i_20].value1) and ((assert_as<Mask>(inst.args[vec21_instr_extnd_mnics[i_20].offset2 + off_1]) as uint8) == vec21_instr_extnd_mnics[i_20].value2) {
                        new_op_str = op_string + vec21_instr_extnd_mnics[i_20].extn_op_str
                        remove_arg(inst, ((vec21_instr_extnd_mnics[i_20].offset1 + off_1) as int8))
                        remove_arg(inst, (((vec21_instr_extnd_mnics[i_20].offset2 + off_1) - 1) as int8))
                        check_1 = true
                        break
                    }
                    i_20 += 1
                }
            }
            {
                let mutable i_21 = 0
                while not (check_1) and (i_21 < (vec21_instr_extnd_mnics.length() - 9)) {
                    if ((assert_as<Mask>(inst.args[vec21_instr_extnd_mnics[i_21].offset1 + off_1]) as uint8) == vec21_instr_extnd_mnics[i_21].value1) and ((assert_as<Mask>(inst.args[vec21_instr_extnd_mnics[i_21].offset2 + off_1]) as uint8) == vec21_instr_extnd_mnics[i_21].value2) {
                        new_op_str = op_string + vec21_instr_extnd_mnics[i_21].extn_op_str
                        remove_arg(inst, ((vec21_instr_extnd_mnics[i_21].offset1 + off_1) as int8))
                        remove_arg(inst, (((vec21_instr_extnd_mnics[i_21].offset2 + off_1) - 1) as int8))
                        check_1 = true
                        break
                    }
                    i_21 += 1
                }
            }
            {
                let mutable i_22 = vec21_instr_extnd_mnics.length() - 1
                while not (check_1) and (i_22 > 2) {
                    if ((assert_as<Mask>(inst.args[vec21_instr_extnd_mnics[i_22].offset1 + off_1]) as uint8) == vec21_instr_extnd_mnics[i_22].value1) and (((assert_as<Mask>(inst.args[vec21_instr_extnd_mnics[i_22].offset2 + off_1]) as uint8) & (vec21_instr_extnd_mnics[i_22].value2)) == vec21_instr_extnd_mnics[i_22].value2) {
                        let x = (assert_as<Mask>(inst.args[vec21_instr_extnd_mnics[i_22].offset2 + off_1]) as uint8) ^ (vec21_instr_extnd_mnics[i_22].value2)
                        new_op_str = op_string + vec21_instr_extnd_mnics[i_22].extn_op_str
                        if x != 0 {
                            inst.args[vec21_instr_extnd_mnics[i_22].offset2 + off_1] = (x as Mask)
                            remove_arg(inst, ((vec21_instr_extnd_mnics[i_22].offset1 + off_1) as int8))
                            check_1 = true
                            break
                        } else {
                            remove_arg(inst, ((vec21_instr_extnd_mnics[i_22].offset1 + off_1) as int8))
                            remove_arg(inst, (((vec21_instr_extnd_mnics[i_22].offset2 + off_1) - 1) as int8))
                            check_1 = true
                            break
                        }
                    }
                    i_22 -= 1
                }
            }
            if not check_1 and (assert_as<Mask>(inst.args[4 + off_1]) == (0 as Mask)) {
                remove_arg(inst, ((4 + off_1) as int8))
                break
            }
        }
        "vstrs" => {
            let mutable check_2: boolean = false
            {
                let mutable i_23 = 0
                while i_23 < (vec21_instr_extnd_mnics.length() - 3) {
                    if ((assert_as<Mask>(inst.args[vec21_instr_extnd_mnics[i_23].offset1 + 1]) as uint8) == vec21_instr_extnd_mnics[i_23].value1) and ((assert_as<Mask>(inst.args[vec21_instr_extnd_mnics[i_23].offset2 + 1]) as uint8) == vec21_instr_extnd_mnics[i_23].value2) {
                        new_op_str = op_string + vec21_instr_extnd_mnics[i_23].extn_op_str
                        remove_arg(inst, ((vec21_instr_extnd_mnics[i_23].offset1 + 1) as int8))
                        remove_arg(inst, (vec21_instr_extnd_mnics[i_23].offset2 as int8))
                        check_2 = true
                        break
                    }
                    if i_23 == 2 {
                        i_23 = i_23 + 3
                    }
                    i_23 += 1
                }
            }
            {
                let mutable i_24 = 0
                while not (check_2) and (i_24 < (vec21_instr_extnd_mnics.length() - 9)) {
                    if ((assert_as<Mask>(inst.args[vec21_instr_extnd_mnics[i_24].offset1 + 1]) as uint8) == vec21_instr_extnd_mnics[i_24].value1) and ((assert_as<Mask>(inst.args[vec21_instr_extnd_mnics[i_24].offset2 + 1]) as uint8) != 0) {
                        new_op_str = op_string + vec21_instr_extnd_mnics[i_24].extn_op_str
                        remove_arg(inst, ((vec21_instr_extnd_mnics[i_24].offset1 + 1) as int8))
                        break
                    }
                    i_24 += 1
                }
            }
        }
        "vistr" => {
            let mutable check_3: boolean = false
            {
                let mutable i_25 = 0
                while i_25 < (vec21_instr_extnd_mnics.length() - 6) {
                    if ((assert_as<Mask>(inst.args[vec21_instr_extnd_mnics[i_25].offset1 - 1]) as uint8) == vec21_instr_extnd_mnics[i_25].value1) and ((assert_as<Mask>(inst.args[vec21_instr_extnd_mnics[i_25].offset2 - 1]) as uint8) == vec21_instr_extnd_mnics[i_25].value2) {
                        new_op_str = op_string + vec21_instr_extnd_mnics[i_25].extn_op_str
                        remove_arg(inst, ((vec21_instr_extnd_mnics[i_25].offset1 - 1) as int8))
                        remove_arg(inst, ((vec21_instr_extnd_mnics[i_25].offset2 - 2) as int8))
                        check_3 = true
                        break
                    }
                    i_25 += 1
                }
            }
            {
                let mutable i_26 = 0
                while not (check_3) and (i_26 < (vec21_instr_extnd_mnics.length() - 9)) {
                    if ((assert_as<Mask>(inst.args[vec21_instr_extnd_mnics[i_26].offset1 - 1]) as uint8) == vec21_instr_extnd_mnics[i_26].value1) and ((assert_as<Mask>(inst.args[vec21_instr_extnd_mnics[i_26].offset2 - 1]) as uint8) != 0) {
                        new_op_str = op_string + vec21_instr_extnd_mnics[i_26].extn_op_str
                        remove_arg(inst, ((vec21_instr_extnd_mnics[i_26].offset1 - 1) as int8))
                        break
                    }
                    i_26 += 1
                }
            }
            if (assert_as<Mask>(inst.args[3]) as uint8) == 0 {
                remove_arg(inst, (3 as int8))
                break
            }
        }
        "vcfps" => {
            if (assert_as<Mask>(inst.args[2]) == (2 as Mask)) and (((assert_as<Mask>(inst.args[3]) >> 3) & (0x1)) == 1) {
                inst.args[3] = (((assert_as<Mask>(inst.args[3])) ^ (0x8)) as Mask)
                new_op_str = "wcefb"
                remove_arg(inst, (2 as int8))
                break
            } else if (assert_as<Mask>(inst.args[2]) == (3 as Mask)) and (((assert_as<Mask>(inst.args[3]) >> 3) & (0x1)) == 1) {
                inst.args[3] = (((assert_as<Mask>(inst.args[3])) ^ (0x8)) as Mask)
                new_op_str = "wcdgb"
                remove_arg(inst, (2 as int8))
                break
            } else if (assert_as<Mask>(inst.args[2]) as uint8) == (2 as uint8) {
                new_op_str = "vcefb"
                remove_arg(inst, (2 as int8))
                break
            } else if (assert_as<Mask>(inst.args[2]) as uint8) == (3 as uint8) {
                new_op_str = "vcdgb"
                remove_arg(inst, (2 as int8))
                break
            }
        }
        "vcfpl" => {
            if (assert_as<Mask>(inst.args[2]) == (2 as Mask)) and (((assert_as<Mask>(inst.args[3]) >> 3) & (0x1)) == 1) {
                inst.args[3] = (((assert_as<Mask>(inst.args[3])) ^ (0x8)) as Mask)
                new_op_str = "wcelfb"
                remove_arg(inst, (2 as int8))
                break
            } else if (assert_as<Mask>(inst.args[2]) == (3 as Mask)) and (((assert_as<Mask>(inst.args[3]) >> 3) & (0x1)) == 1) {
                inst.args[3] = (((assert_as<Mask>(inst.args[3])) ^ (0x8)) as Mask)
                new_op_str = "wcdlgb"
                remove_arg(inst, (2 as int8))
                break
            } else if assert_as<Mask>(inst.args[2]) == (2 as Mask) {
                new_op_str = "vcelfb"
                remove_arg(inst, (2 as int8))
                break
            } else if assert_as<Mask>(inst.args[2]) == (3 as Mask) {
                new_op_str = "vcdlgb"
                remove_arg(inst, (2 as int8))
                break
            }
        }
        "vcsfp" => {
            if (assert_as<Mask>(inst.args[2]) == (2 as Mask)) and (((assert_as<Mask>(inst.args[3]) >> 3) & (0x1)) == 1) {
                inst.args[3] = (((assert_as<Mask>(inst.args[3])) ^ (0x8)) as Mask)
                new_op_str = "wcfeb"
                remove_arg(inst, (2 as int8))
                break
            } else if (assert_as<Mask>(inst.args[2]) == (3 as Mask)) and (((assert_as<Mask>(inst.args[3]) >> 3) & (0x1)) == 1) {
                inst.args[3] = (((assert_as<Mask>(inst.args[3])) ^ (0x8)) as Mask)
                new_op_str = "wcgdb"
                remove_arg(inst, (2 as int8))
                break
            } else if assert_as<Mask>(inst.args[2]) == (2 as Mask) {
                new_op_str = "vcfeb"
                remove_arg(inst, (2 as int8))
                break
            } else if assert_as<Mask>(inst.args[2]) == (3 as Mask) {
                new_op_str = "vcgdb"
                remove_arg(inst, (2 as int8))
                break
            }
        }
        "vclfp" => {
            if (assert_as<Mask>(inst.args[2]) == (2 as Mask)) and (((assert_as<Mask>(inst.args[3]) >> 3) & (0x1)) == 1) {
                inst.args[3] = (((assert_as<Mask>(inst.args[3])) ^ (0x8)) as Mask)
                new_op_str = "wclfeb"
                remove_arg(inst, (2 as int8))
                break
            } else if (assert_as<Mask>(inst.args[2]) == (3 as Mask)) and (((assert_as<Mask>(inst.args[3]) >> 3) & (0x1)) == 1) {
                inst.args[3] = (((assert_as<Mask>(inst.args[3])) ^ (0x8)) as Mask)
                new_op_str = "wclgdb"
                remove_arg(inst, (2 as int8))
                break
            } else if assert_as<Mask>(inst.args[2]) == (2 as Mask) {
                new_op_str = "vclfeb"
                remove_arg(inst, (2 as int8))
                break
            } else if assert_as<Mask>(inst.args[2]) == (3 as Mask) {
                new_op_str = "vclgdb"
                remove_arg(inst, (2 as int8))
                break
            }
        }
        "vfi" => {
            if (assert_as<Mask>(inst.args[2]) == (2 as Mask)) and (((assert_as<Mask>(inst.args[3]) >> 3) & (0x1)) == 1) {
                new_op_str = "wfisb"
                remove_arg(inst, (2 as int8))
                inst.args[2] = (((assert_as<Mask>(inst.args[2])) ^ (0x8)) as Mask)
                break
            } else if (assert_as<Mask>(inst.args[2]) == (3 as Mask)) and (((assert_as<Mask>(inst.args[3]) >> 3) & (0x3)) == 1) {
                new_op_str = "wfidb"
                remove_arg(inst, (2 as int8))
                inst.args[2] = (((assert_as<Mask>(inst.args[2])) ^ (0x8)) as Mask)
                break
            } else if (assert_as<Mask>(inst.args[2]) == (4 as Mask)) and (((assert_as<Mask>(inst.args[3]) >> 3) & (0x1)) == 1) {
                new_op_str = "wfixb"
                remove_arg(inst, (2 as int8))
                inst.args[2] = (((assert_as<Mask>(inst.args[2])) ^ (0x8)) as Mask)
                break
            } else if assert_as<Mask>(inst.args[2]) == (2 as Mask) {
                new_op_str = "vfisb"
                remove_arg(inst, (2 as int8))
                break
            } else if assert_as<Mask>(inst.args[2]) == (3 as Mask) {
                new_op_str = "vfidb"
                remove_arg(inst, (2 as int8))
                break
            }
        }
        "vfa" | "vfd" | "vfll" | "vfmax" | "vfmin" | "vfm" => {
            {
                let mutable i_27 = 0
                while i_27 < vec4_instr_extnd_mnics.length() {
                    if (op_string == vec4_instr_extnd_mnics[i_27].base_op_str) and ((assert_as<Mask>(inst.args[vec4_instr_extnd_mnics[i_27].offset1]) as uint8) == vec4_instr_extnd_mnics[i_27].value1) and ((assert_as<Mask>(inst.args[vec4_instr_extnd_mnics[i_27].offset2]) as uint8) == vec4_instr_extnd_mnics[i_27].value2) {
                        new_op_str = vec4_instr_extnd_mnics[i_27].extn_op_str
                        remove_arg(inst, (vec4_instr_extnd_mnics[i_27].offset1 as int8))
                        remove_arg(inst, ((vec4_instr_extnd_mnics[i_27].offset2 - 1) as int8))
                        break
                    }
                    i_27 += 1
                }
            }
        }
        "wfc" | "wfk" => {
            {
                let mutable i_28 = 0
                while i_28 < vec3_instr_extnd_mnics.length() {
                    if ((assert_as<Mask>(inst.args[vec3_instr_extnd_mnics[i_28].offset1]) as uint8) == vec3_instr_extnd_mnics[i_28].value1) and ((assert_as<Mask>(inst.args[vec3_instr_extnd_mnics[i_28].offset2]) as uint8) == vec3_instr_extnd_mnics[i_28].value2) {
                        new_op_str = op_string + vec3_instr_extnd_mnics[i_28].extn_op_str
                        remove_arg(inst, (vec3_instr_extnd_mnics[i_28].offset1 as int8))
                        remove_arg(inst, ((vec3_instr_extnd_mnics[i_28].offset2 - 1) as int8))
                        break
                    }
                    i_28 += 1
                }
            }
        }
        "vfma" | "vfms" | "vfnma" | "vfnms" => {
            {
                let mutable i_29 = 0
                while i_29 < vec7_instr_extnd_mnics.length() {
                    if (op_string == vec7_instr_extnd_mnics[i_29].base_op_str) and ((assert_as<Mask>(inst.args[vec7_instr_extnd_mnics[i_29].offset1]) as uint8) == vec7_instr_extnd_mnics[i_29].value1) and ((assert_as<Mask>(inst.args[vec7_instr_extnd_mnics[i_29].offset2]) as uint8) == vec7_instr_extnd_mnics[i_29].value2) {
                        new_op_str = vec7_instr_extnd_mnics[i_29].extn_op_str
                        remove_arg(inst, (vec7_instr_extnd_mnics[i_29].offset1 as int8))
                        remove_arg(inst, ((vec7_instr_extnd_mnics[i_29].offset2 - 1) as int8))
                        break
                    }
                    i_29 += 1
                }
            }
        }
        "vfce" | "vfch" | "vfche" | "vfpso" => {
            {
                let mutable i_30 = 0
                while i_30 < vec6_instr_extnd_mnics.length() {
                    if (op_string == vec6_instr_extnd_mnics[i_30].base_op_str) and ((assert_as<Mask>(inst.args[vec6_instr_extnd_mnics[i_30].offset1]) as uint8) == vec6_instr_extnd_mnics[i_30].value1) and ((assert_as<Mask>(inst.args[vec6_instr_extnd_mnics[i_30].offset2]) as uint8) == vec6_instr_extnd_mnics[i_30].value2) and ((assert_as<Mask>(inst.args[vec6_instr_extnd_mnics[i_30].offset3]) as uint8) == vec6_instr_extnd_mnics[i_30].value3) {
                        new_op_str = vec6_instr_extnd_mnics[i_30].extn_op_str
                        remove_arg(inst, (vec6_instr_extnd_mnics[i_30].offset1 as int8))
                        remove_arg(inst, ((vec6_instr_extnd_mnics[i_30].offset2 - 1) as int8))
                        remove_arg(inst, ((vec6_instr_extnd_mnics[i_30].offset3 - 2) as int8))
                        break
                    }
                    i_30 += 1
                }
            }
        }
        _ => {
            return op_string
        }
    }
    return new_op_str
}

// This is the function that is called to print the disassembled instruction
// in the GNU (AT&T) syntax form.
export function gnu_syntax(inst: Inst, pc: uint64) -> string {
    if inst.enc == 0 {
        return ".long 0x0"
    } else if inst.op == 0 {
        return "error: unknown instruction"
    }
    return inst.string(pc)
}

// removeArg removes the arg in inst.Args[index].
function remove_arg(mutable inst: &Inst, index: int8) {
    {
        let mutable i = (index as integer)
        while i < inst.args.length() {
            if (i + 1) < inst.args.length() {
                inst.args[i] = inst.args[i + 1]
            } else {
                inst.args[i] = nil
            }
            i += 1
        }
    }
}
