// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module xeddata_test

import fmt
import log
import strings
import "golang.org/x/arch/x86/xeddata"

// This example shows how to print raw XED objects using Reader.
// Objects are called "raw" because some of their fields may
// require additional transformations like macro (states) expansion.
export function example_reader() {
    const XED_PATH = "testdata/xedpath"
    let input = strings::new_reader("\n{\nICLASS: VEXADD\nEXCEPTIONS: avx-type-zero\nCPL: 2000\nCATEGORY: AVX-Q\nEXTENSION: AVX-Q\nATTRIBUTES: A B C\nPATTERN: VV1 0x07 VL128 V66 V0F MOD[mm] MOD!=3 REG[rrr] RM[nnn] MODRM()\nOPERANDS: REG0=XMM_R():w:width_dq:fword64 REG1=XMM_N():r:width_dq:fword64 MEM0:r:width_dq:fword64\n}\n\n{\nICLASS: COND_MOV_Z\nCPL: 210\nCATEGORY: MOV_IF_COND_MET\nEXTENSION: BASE\nISA_SET: COND_MOV\nFLAGS: READONLY [ zf-tst ]\n\nPATTERN: 0x0F 0x4F MOD[mm] MOD!=3 REG[rrr] RM[nnn] MODRM()\nOPERANDS: REG0=GPRv_R():cw MEM0:r:width_v\nPATTERN: 0x0F 0x4F MOD[0b11] MOD=3 REG[rrr] RM[nnn]\nOPERANDS: REG0=GPRv_R():cw REG1=GPRv_B():r\n}")
    let (objects, err) = xeddata::new_reader(input).read_all()
    if err != nil {
        log::fatal(err)
    }
    for o in objects {
        fmt::printf("%s (%s):\n", o.opcode(), o.extension)
        for inst in o.insts {
            fmt::printf("\t[%d] %s\n", inst.index, inst.operands)
        }
    }
}

// This example shows how to use ExpandStates and its effects.
export function example_expand_states() {
    const XED_PATH = "testdata/xedpath"
    let input = strings::new_reader("\n{\nICLASS: VEXADD\nCPL: 3\nCATEGORY: ?\nEXTENSION: ?\nATTRIBUTES: AT_A AT_B\n\nPATTERN: _M_VV_TRUE 0x58  _M_VEX_P_66 _M_VLEN_128 _M_MAP_0F MOD[mm] MOD!=3 REG[rrr] RM[nnn] MODRM()\nOPERANDS: REG0=XMM_R():w:width_dq:fword64 REG1=XMM_N():r:width_dq:fword64 MEM0:r:width_dq:fword64\n\nPATTERN: _M_VV_TRUE 0x58  _M_VEX_P_66 _M_VLEN_128 _M_MAP_0F MOD[0b11] MOD=3 REG[rrr] RM[nnn]\nOPERANDS: REG0=XMM_R():w:width_dq:fword64 REG1=XMM_N():r:width_dq:fword64 REG2=XMM_B():r:width_dq:fword64\n\nPATTERN: _M_VV_TRUE 0x58  _M_VEX_P_66 _M_VLEN_256 _M_MAP_0F MOD[mm] MOD!=3 REG[rrr] RM[nnn] MODRM()\nOPERANDS: REG0=YMM_R():w:qq:fword64 REG1=YMM_N():r:qq:fword64 MEM0:r:qq:fword64\n\nPATTERN: _M_VV_TRUE 0x58  _M_VEX_P_66 _M_VLEN_256 _M_MAP_0F MOD[0b11] MOD=3 REG[rrr] RM[nnn]\nOPERANDS: REG0=YMM_R():w:qq:fword64 REG1=YMM_N():r:qq:fword64 REG2=YMM_B():r:qq:fword64\n}")
    let (objects, mutable err) = xeddata::new_reader(input).read_all()
    if err != nil {
        log::fatal(err)
    }
    let (db, _tmp) = xeddata::new_database(XED_PATH)
    err = _tmp
    if err != nil {
        log::fatal(err)
    }
    for o in objects {
        for inst in o.insts {
            fmt::printf("old: %q\n", inst.pattern)
            fmt::printf("new: %q\n", xeddata::expand_states(db, inst.pattern))
        }
    }
}

// This example shows how to handle Inst "OPERANDS" field.
export function example_operand() {
    const XED_PATH = "testdata/xedpath"
    let input = strings::new_reader("\n{\nICLASS: ADD_N_TIMES # Like IMUL\nCPL: 3\nCATEGORY: BINARY\nEXTENSION: BASE\nISA_SET: I86\nFLAGS: MUST [ of-mod sf-u zf-u af-u pf-u cf-mod ]\n\nPATTERN: 0xAA MOD[mm] MOD!=3 REG[0b101] RM[nnn] MODRM()\nOPERANDS: MEM0:r:width_v REG0=AX:rw:SUPP REG1=DX:w:SUPP\n}")
    let (objects, mutable err) = xeddata::new_reader(input).read_all()
    if err != nil {
        log::fatal(err)
    }
    let (db, _tmp) = xeddata::new_database(XED_PATH)
    err = _tmp
    if err != nil {
        log::fatal(err)
    }
    let inst = objects[0].insts[0]
    for (i, raw_operand) in strings::fields(inst.operands) {
        let (operand, mutable err_1) = xeddata::new_operand(db, raw_operand)
        if err_1 != nil {
            log::fatalf("parse operand #%d: %+v", i, err_1)
        }
        let mutable visibility = "implicit"
        if operand.is_visible() {
            visibility = "explicit"
        }
        fmt::printf("(%s) %s:\n", visibility, raw_operand)
        fmt::printf("\tname: %q\n", operand.name)
        if operand.is_visible() {
            fmt::printf("\t32/64bit width: %s/%s bytes\n", db.width_size(operand.width, xeddata::OP_SIZE32), db.width_size(operand.width, xeddata::OP_SIZE64))
        }
    }
}
