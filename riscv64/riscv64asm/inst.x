// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module riscv64asm

import fmt
import strings

// An Op is a RISC-V opcode.
export type Op = uint16

// NOTE: The actual Op values are defined in tables.go.
export function (op: Op).string() -> string {
    if (op >= (opstr.length() as Op)) or (opstr[op] == "") {
        return fmt::sprintf("Op(%d)", op)
    }
    return opstr[op]
}

// An Arg is a single instruction argument.
export interface Arg {
    function string() -> string
}

// An Args holds the instruction arguments.
// If an instruction has fewer than 6 arguments,
// the final elements in the array are nil.
export type Args = [Arg; 6]

// An Inst is a single instruction.
export struct Inst {
    export op: Op `json:"Op"`,
    export enc: uint32 `json:"Enc"`,
    export args: Args `json:"Args"`,
    export len: integer `json:"Len"`,
}

export function (i: Inst).string() -> string {
    let mutable args: [string] = nil
    for arg in i.args {
        if arg == nil {
            break
        }
        args = args.appending(arg.string())
    }
    if args.length() == 0 {
        return i.op.string()
    }
    return i.op.string() + " " + strings::join(args, ",")
}

// A Reg is a single register.
// The zero value denotes X0, not the absence of a register.
export type Reg = uint16

// General-purpose registers
export const X0: Reg = 0
export const X1: Reg = 1
export const X2: Reg = 2
export const X3: Reg = 3
export const X4: Reg = 4
export const X5: Reg = 5
export const X6: Reg = 6
export const X7: Reg = 7
export const X8: Reg = 8
export const X9: Reg = 9
export const X10: Reg = 10
export const X11: Reg = 11
export const X12: Reg = 12
export const X13: Reg = 13
export const X14: Reg = 14
export const X15: Reg = 15
export const X16: Reg = 16
export const X17: Reg = 17
export const X18: Reg = 18
export const X19: Reg = 19
export const X20: Reg = 20
export const X21: Reg = 21
export const X22: Reg = 22
export const X23: Reg = 23
export const X24: Reg = 24
export const X25: Reg = 25
export const X26: Reg = 26
export const X27: Reg = 27
export const X28: Reg = 28
export const X29: Reg = 29
export const X30: Reg = 30
export const X31: Reg = 31
// Floating point registers
export const F0: Reg = 32
export const F1: Reg = 33
export const F2: Reg = 34
export const F3: Reg = 35
export const F4: Reg = 36
export const F5: Reg = 37
export const F6: Reg = 38
export const F7: Reg = 39
export const F8: Reg = 40
export const F9: Reg = 41
export const F10: Reg = 42
export const F11: Reg = 43
export const F12: Reg = 44
export const F13: Reg = 45
export const F14: Reg = 46
export const F15: Reg = 47
export const F16: Reg = 48
export const F17: Reg = 49
export const F18: Reg = 50
export const F19: Reg = 51
export const F20: Reg = 52
export const F21: Reg = 53
export const F22: Reg = 54
export const F23: Reg = 55
export const F24: Reg = 56
export const F25: Reg = 57
export const F26: Reg = 58
export const F27: Reg = 59
export const F28: Reg = 60
export const F29: Reg = 61
export const F30: Reg = 62
export const F31: Reg = 63
// Vector registers
export const V0: Reg = 64
export const V1: Reg = 65
export const V2: Reg = 66
export const V3: Reg = 67
export const V4: Reg = 68
export const V5: Reg = 69
export const V6: Reg = 70
export const V7: Reg = 71
export const V8: Reg = 72
export const V9: Reg = 73
export const V10: Reg = 74
export const V11: Reg = 75
export const V12: Reg = 76
export const V13: Reg = 77
export const V14: Reg = 78
export const V15: Reg = 79
export const V16: Reg = 80
export const V17: Reg = 81
export const V18: Reg = 82
export const V19: Reg = 83
export const V20: Reg = 84
export const V21: Reg = 85
export const V22: Reg = 86
export const V23: Reg = 87
export const V24: Reg = 88
export const V25: Reg = 89
export const V26: Reg = 90
export const V27: Reg = 91
export const V28: Reg = 92
export const V29: Reg = 93
export const V30: Reg = 94
export const V31: Reg = 95

export function (r: Reg).string() -> string {
    when {
        ((r >= X0) and (r <= X31)) => {
            return fmt::sprintf("x%d", r)
        }
        ((r >= F0) and (r <= F31)) => {
            return fmt::sprintf("f%d", r - F0)
        }
        ((r >= V0) and (r <= V31)) => {
            return fmt::sprintf("v%d", r - V0)
        }
        _ => {
            return fmt::sprintf("Unknown(%d)", r)
        }
    }
}

// A CSR is a single control and status register.
// Use stringer to generate CSR match table.
//
//x:generate stringer -type=CSR
export type CSR = uint16

// Control status register
export const USTATUS: CSR = 0x0000
export const FFLAGS: CSR = 0x0001
export const FRM: CSR = 0x0002
export const FCSR: CSR = 0x0003
export const UIE: CSR = 0x0004
export const UTVEC: CSR = 0x0005
export const UTVT: CSR = 0x0007
export const VSTART: CSR = 0x0008
export const VXSAT: CSR = 0x0009
export const VXRM: CSR = 0x000a
export const VCSR: CSR = 0x000f
export const USCRATCH: CSR = 0x0040
export const UEPC: CSR = 0x0041
export const UCAUSE: CSR = 0x0042
export const UTVAL: CSR = 0x0043
export const UIP: CSR = 0x0044
export const UNXTI: CSR = 0x0045
export const UINTSTATUS: CSR = 0x0046
export const USCRATCHCSW: CSR = 0x0048
export const USCRATCHCSWL: CSR = 0x0049
export const SSTATUS: CSR = 0x0100
export const SEDELEG: CSR = 0x0102
export const SIDELEG: CSR = 0x0103
export const SIE: CSR = 0x0104
export const STVEC: CSR = 0x0105
export const SCOUNTEREN: CSR = 0x0106
export const STVT: CSR = 0x0107
export const SSCRATCH: CSR = 0x0140
export const SEPC: CSR = 0x0141
export const SCAUSE: CSR = 0x0142
export const STVAL: CSR = 0x0143
export const SIP: CSR = 0x0144
export const SNXTI: CSR = 0x0145
export const SINTSTATUS: CSR = 0x0146
export const SSCRATCHCSW: CSR = 0x0148
export const SSCRATCHCSWL: CSR = 0x0149
export const SATP: CSR = 0x0180
export const VSSTATUS: CSR = 0x0200
export const VSIE: CSR = 0x0204
export const VSTVEC: CSR = 0x0205
export const VSSCRATCH: CSR = 0x0240
export const VSEPC: CSR = 0x0241
export const VSCAUSE: CSR = 0x0242
export const VSTVAL: CSR = 0x0243
export const VSIP: CSR = 0x0244
export const VSATP: CSR = 0x0280
export const MSTATUS: CSR = 0x0300
export const MISA: CSR = 0x0301
export const MEDELEG: CSR = 0x0302
export const MIDELEG: CSR = 0x0303
export const MIE: CSR = 0x0304
export const MTVEC: CSR = 0x0305
export const MCOUNTEREN: CSR = 0x0306
export const MTVT: CSR = 0x0307
export const MSTATUSH: CSR = 0x0310
export const MCOUNTINHIBIT: CSR = 0x0320
export const MHPMEVENT3: CSR = 0x0323
export const MHPMEVENT4: CSR = 0x0324
export const MHPMEVENT5: CSR = 0x0325
export const MHPMEVENT6: CSR = 0x0326
export const MHPMEVENT7: CSR = 0x0327
export const MHPMEVENT8: CSR = 0x0328
export const MHPMEVENT9: CSR = 0x0329
export const MHPMEVENT10: CSR = 0x032a
export const MHPMEVENT11: CSR = 0x032b
export const MHPMEVENT12: CSR = 0x032c
export const MHPMEVENT13: CSR = 0x032d
export const MHPMEVENT14: CSR = 0x032e
export const MHPMEVENT15: CSR = 0x032f
export const MHPMEVENT16: CSR = 0x0330
export const MHPMEVENT17: CSR = 0x0331
export const MHPMEVENT18: CSR = 0x0332
export const MHPMEVENT19: CSR = 0x0333
export const MHPMEVENT20: CSR = 0x0334
export const MHPMEVENT21: CSR = 0x0335
export const MHPMEVENT22: CSR = 0x0336
export const MHPMEVENT23: CSR = 0x0337
export const MHPMEVENT24: CSR = 0x0338
export const MHPMEVENT25: CSR = 0x0339
export const MHPMEVENT26: CSR = 0x033a
export const MHPMEVENT27: CSR = 0x033b
export const MHPMEVENT28: CSR = 0x033c
export const MHPMEVENT29: CSR = 0x033d
export const MHPMEVENT30: CSR = 0x033e
export const MHPMEVENT31: CSR = 0x033f
export const MSCRATCH: CSR = 0x0340
export const MEPC: CSR = 0x0341
export const MCAUSE: CSR = 0x0342
export const MTVAL: CSR = 0x0343
export const MIP: CSR = 0x0344
export const MNXTI: CSR = 0x0345
export const MINTSTATUS: CSR = 0x0346
export const MSCRATCHCSW: CSR = 0x0348
export const MSCRATCHCSWL: CSR = 0x0349
export const MTINST: CSR = 0x034a
export const MTVAL2: CSR = 0x034b
export const PMPCFG0: CSR = 0x03a0
export const PMPCFG1: CSR = 0x03a1
export const PMPCFG2: CSR = 0x03a2
export const PMPCFG3: CSR = 0x03a3
export const PMPADDR0: CSR = 0x03b0
export const PMPADDR1: CSR = 0x03b1
export const PMPADDR2: CSR = 0x03b2
export const PMPADDR3: CSR = 0x03b3
export const PMPADDR4: CSR = 0x03b4
export const PMPADDR5: CSR = 0x03b5
export const PMPADDR6: CSR = 0x03b6
export const PMPADDR7: CSR = 0x03b7
export const PMPADDR8: CSR = 0x03b8
export const PMPADDR9: CSR = 0x03b9
export const PMPADDR10: CSR = 0x03ba
export const PMPADDR11: CSR = 0x03bb
export const PMPADDR12: CSR = 0x03bc
export const PMPADDR13: CSR = 0x03bd
export const PMPADDR14: CSR = 0x03be
export const PMPADDR15: CSR = 0x03bf
export const HSTATUS: CSR = 0x0600
export const HEDELEG: CSR = 0x0602
export const HIDELEG: CSR = 0x0603
export const HIE: CSR = 0x0604
export const HTIMEDELTA: CSR = 0x0605
export const HCOUNTEREN: CSR = 0x0606
export const HGEIE: CSR = 0x0607
export const HTIMEDELTAH: CSR = 0x0615
export const HTVAL: CSR = 0x0643
export const HIP: CSR = 0x0644
export const HVIP: CSR = 0x0645
export const HTINST: CSR = 0x064a
export const HGATP: CSR = 0x0680
export const TSELECT: CSR = 0x07a0
export const TDATA1: CSR = 0x07a1
export const TDATA2: CSR = 0x07a2
export const TDATA3: CSR = 0x07a3
export const TINFO: CSR = 0x07a4
export const TCONTROL: CSR = 0x07a5
export const MCONTEXT: CSR = 0x07a8
export const MNOISE: CSR = 0x07a9
export const SCONTEXT: CSR = 0x07aa
export const DCSR: CSR = 0x07b0
export const DPC: CSR = 0x07b1
export const DSCRATCH0: CSR = 0x07b2
export const DSCRATCH1: CSR = 0x07b3
export const MCYCLE: CSR = 0x0b00
export const MINSTRET: CSR = 0x0b02
export const MHPMCOUNTER3: CSR = 0x0b03
export const MHPMCOUNTER4: CSR = 0x0b04
export const MHPMCOUNTER5: CSR = 0x0b05
export const MHPMCOUNTER6: CSR = 0x0b06
export const MHPMCOUNTER7: CSR = 0x0b07
export const MHPMCOUNTER8: CSR = 0x0b08
export const MHPMCOUNTER9: CSR = 0x0b09
export const MHPMCOUNTER10: CSR = 0x0b0a
export const MHPMCOUNTER11: CSR = 0x0b0b
export const MHPMCOUNTER12: CSR = 0x0b0c
export const MHPMCOUNTER13: CSR = 0x0b0d
export const MHPMCOUNTER14: CSR = 0x0b0e
export const MHPMCOUNTER15: CSR = 0x0b0f
export const MHPMCOUNTER16: CSR = 0x0b10
export const MHPMCOUNTER17: CSR = 0x0b11
export const MHPMCOUNTER18: CSR = 0x0b12
export const MHPMCOUNTER19: CSR = 0x0b13
export const MHPMCOUNTER20: CSR = 0x0b14
export const MHPMCOUNTER21: CSR = 0x0b15
export const MHPMCOUNTER22: CSR = 0x0b16
export const MHPMCOUNTER23: CSR = 0x0b17
export const MHPMCOUNTER24: CSR = 0x0b18
export const MHPMCOUNTER25: CSR = 0x0b19
export const MHPMCOUNTER26: CSR = 0x0b1a
export const MHPMCOUNTER27: CSR = 0x0b1b
export const MHPMCOUNTER28: CSR = 0x0b1c
export const MHPMCOUNTER29: CSR = 0x0b1d
export const MHPMCOUNTER30: CSR = 0x0b1e
export const MHPMCOUNTER31: CSR = 0x0b1f
export const MCYCLEH: CSR = 0x0b80
export const MINSTRETH: CSR = 0x0b82
export const MHPMCOUNTER3_H: CSR = 0x0b83
export const MHPMCOUNTER4_H: CSR = 0x0b84
export const MHPMCOUNTER5_H: CSR = 0x0b85
export const MHPMCOUNTER6_H: CSR = 0x0b86
export const MHPMCOUNTER7_H: CSR = 0x0b87
export const MHPMCOUNTER8_H: CSR = 0x0b88
export const MHPMCOUNTER9_H: CSR = 0x0b89
export const MHPMCOUNTER10_H: CSR = 0x0b8a
export const MHPMCOUNTER11_H: CSR = 0x0b8b
export const MHPMCOUNTER12_H: CSR = 0x0b8c
export const MHPMCOUNTER13_H: CSR = 0x0b8d
export const MHPMCOUNTER14_H: CSR = 0x0b8e
export const MHPMCOUNTER15_H: CSR = 0x0b8f
export const MHPMCOUNTER16_H: CSR = 0x0b90
export const MHPMCOUNTER17_H: CSR = 0x0b91
export const MHPMCOUNTER18_H: CSR = 0x0b92
export const MHPMCOUNTER19_H: CSR = 0x0b93
export const MHPMCOUNTER20_H: CSR = 0x0b94
export const MHPMCOUNTER21_H: CSR = 0x0b95
export const MHPMCOUNTER22_H: CSR = 0x0b96
export const MHPMCOUNTER23_H: CSR = 0x0b97
export const MHPMCOUNTER24_H: CSR = 0x0b98
export const MHPMCOUNTER25_H: CSR = 0x0b99
export const MHPMCOUNTER26_H: CSR = 0x0b9a
export const MHPMCOUNTER27_H: CSR = 0x0b9b
export const MHPMCOUNTER28_H: CSR = 0x0b9c
export const MHPMCOUNTER29_H: CSR = 0x0b9d
export const MHPMCOUNTER30_H: CSR = 0x0b9e
export const MHPMCOUNTER31_H: CSR = 0x0b9f
export const CYCLE: CSR = 0x0c00
export const TIME: CSR = 0x0c01
export const INSTRET: CSR = 0x0c02
export const HPMCOUNTER3: CSR = 0x0c03
export const HPMCOUNTER4: CSR = 0x0c04
export const HPMCOUNTER5: CSR = 0x0c05
export const HPMCOUNTER6: CSR = 0x0c06
export const HPMCOUNTER7: CSR = 0x0c07
export const HPMCOUNTER8: CSR = 0x0c08
export const HPMCOUNTER9: CSR = 0x0c09
export const HPMCOUNTER10: CSR = 0x0c0a
export const HPMCOUNTER11: CSR = 0x0c0b
export const HPMCOUNTER12: CSR = 0x0c0c
export const HPMCOUNTER13: CSR = 0x0c0d
export const HPMCOUNTER14: CSR = 0x0c0e
export const HPMCOUNTER15: CSR = 0x0c0f
export const HPMCOUNTER16: CSR = 0x0c10
export const HPMCOUNTER17: CSR = 0x0c11
export const HPMCOUNTER18: CSR = 0x0c12
export const HPMCOUNTER19: CSR = 0x0c13
export const HPMCOUNTER20: CSR = 0x0c14
export const HPMCOUNTER21: CSR = 0x0c15
export const HPMCOUNTER22: CSR = 0x0c16
export const HPMCOUNTER23: CSR = 0x0c17
export const HPMCOUNTER24: CSR = 0x0c18
export const HPMCOUNTER25: CSR = 0x0c19
export const HPMCOUNTER26: CSR = 0x0c1a
export const HPMCOUNTER27: CSR = 0x0c1b
export const HPMCOUNTER28: CSR = 0x0c1c
export const HPMCOUNTER29: CSR = 0x0c1d
export const HPMCOUNTER30: CSR = 0x0c1e
export const HPMCOUNTER31: CSR = 0x0c1f
export const VL: CSR = 0x0c20
export const VTYPE: CSR = 0x0c21
export const VLENB: CSR = 0x0c22
export const CYCLEH: CSR = 0x0c80
export const TIMEH: CSR = 0x0c81
export const INSTRETH: CSR = 0x0c82
export const HPMCOUNTER3_H: CSR = 0x0c83
export const HPMCOUNTER4_H: CSR = 0x0c84
export const HPMCOUNTER5_H: CSR = 0x0c85
export const HPMCOUNTER6_H: CSR = 0x0c86
export const HPMCOUNTER7_H: CSR = 0x0c87
export const HPMCOUNTER8_H: CSR = 0x0c88
export const HPMCOUNTER9_H: CSR = 0x0c89
export const HPMCOUNTER10_H: CSR = 0x0c8a
export const HPMCOUNTER11_H: CSR = 0x0c8b
export const HPMCOUNTER12_H: CSR = 0x0c8c
export const HPMCOUNTER13_H: CSR = 0x0c8d
export const HPMCOUNTER14_H: CSR = 0x0c8e
export const HPMCOUNTER15_H: CSR = 0x0c8f
export const HPMCOUNTER16_H: CSR = 0x0c90
export const HPMCOUNTER17_H: CSR = 0x0c91
export const HPMCOUNTER18_H: CSR = 0x0c92
export const HPMCOUNTER19_H: CSR = 0x0c93
export const HPMCOUNTER20_H: CSR = 0x0c94
export const HPMCOUNTER21_H: CSR = 0x0c95
export const HPMCOUNTER22_H: CSR = 0x0c96
export const HPMCOUNTER23_H: CSR = 0x0c97
export const HPMCOUNTER24_H: CSR = 0x0c98
export const HPMCOUNTER25_H: CSR = 0x0c99
export const HPMCOUNTER26_H: CSR = 0x0c9a
export const HPMCOUNTER27_H: CSR = 0x0c9b
export const HPMCOUNTER28_H: CSR = 0x0c9c
export const HPMCOUNTER29_H: CSR = 0x0c9d
export const HPMCOUNTER30_H: CSR = 0x0c9e
export const HPMCOUNTER31_H: CSR = 0x0c9f
export const HGEIP: CSR = 0x0e12
export const MVENDORID: CSR = 0x0f11
export const MARCHID: CSR = 0x0f12
export const MIMPID: CSR = 0x0f13
export const MHARTID: CSR = 0x0f14
export const MENTROPY: CSR = 0x0f15

// An Uimm is an unsigned immediate number
export struct Uimm {
    export imm: uint32 `json:"Imm"`,
    export decimal: boolean `json:"Decimal"`,
}

export function (ui: Uimm).string() -> string {
    if ui.decimal {
        return fmt::sprintf("%d", ui.imm)
    }
    return fmt::sprintf("%#x", ui.imm)
}

// A Simm is a signed immediate number
export struct Simm {
    export imm: int32 `json:"Imm"`,
    export decimal: boolean `json:"Decimal"`,
    export width: uint8 `json:"Width"`,
}

export function (si: Simm).string() -> string {
    if si.decimal {
        return fmt::sprintf("%d", si.imm)
    }
    return fmt::sprintf("%#x", si.imm)
}

// A RegPtr is an address register with no offset
export struct RegPtr {
    reg: Reg,
}

export function (reg_ptr: RegPtr).string() -> string {
    return fmt::sprintf("(%s)", reg_ptr.reg)
}

// A RegOffset is a register with offset value
export struct RegOffset {
    export ofs_reg: Reg `json:"OfsReg"`,
    export ofs: Simm `json:"Ofs"`,
}

export function (regofs: RegOffset).string() -> string {
    return fmt::sprintf("%s(%s)", regofs.ofs, regofs.ofs_reg)
}

// A MemOrder is a memory order hint in fence instruction
export type MemOrder = uint8

export function (mem_order: MemOrder).string() -> string {
    let mutable str: string = ""
    if (mem_order & 0b1000) != 0 {
        str += "i"
    }
    if (mem_order & 0b0100) != 0 {
        str += "o"
    }
    if (mem_order & 0b0010) != 0 {
        str += "r"
    }
    if (mem_order & 0b0001) != 0 {
        str += "w"
    }
    return str
}

// A VType represents the vtype field of VSETIVLI and VSETVLI instructions
export type VType = uint32

let vlmul_name = ([string]) { "M1", "M2", "M4", "M8", "", "MF8", "MF4", "MF2" }

let vsew_name = ([string]) { "E8", "E16", "E32", "E64", "", "", "", "" }

let vta_name = ([string]) { "TU", "TA" }

let vma_name = ([string]) { "MU", "MA" }

export function (vtype: VType).string() -> string {
    let vlmul = vtype & 0x7
    let vsew = (vtype >> 3) & 0x7
    let vta = (vtype >> 6) & 0x1
    let vma = (vtype >> 7) & 0x1
    return fmt::sprintf("%s, %s, %s, %s", vsew_name[vsew], vlmul_name[vlmul], vta_name[vta], vma_name[vma])
}
