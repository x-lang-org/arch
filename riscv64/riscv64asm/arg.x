// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module riscv64asm

type ArgType = uint16

const _: ArgType = 0
const ARG_RD: ArgType = 1
const ARG_RS1: ArgType = 2
const ARG_RS2: ArgType = 3
const ARG_RS3: ArgType = 4
const ARG_FD: ArgType = 5
const ARG_FS1: ArgType = 6
const ARG_FS2: ArgType = 7
const ARG_FS3: ArgType = 8
const ARG_VD: ArgType = 9
const ARG_VM: ArgType = 10
const ARG_VS1: ArgType = 11
const ARG_VS2: ArgType = 12
const ARG_VS3: ArgType = 13
const ARG_CSR: ArgType = 14
const ARG_RS1_PTR: ArgType = 15
const ARG_RS1_MEM: ArgType = 16
const ARG_RS1_STORE: ArgType = 17
const ARG_PRED: ArgType = 18
const ARG_SUCC: ArgType = 19
const ARG_ZIMM: ArgType = 20
const ARG_IMM12: ArgType = 21
const ARG_SIMM12: ArgType = 22
const ARG_SIMM5: ArgType = 23
const ARG_ZIMM5: ArgType = 24
const ARG_VTYPE_ZIMM10: ArgType = 25
const ARG_VTYPE_ZIMM11: ArgType = 26
const ARG_BIMM12: ArgType = 27
const ARG_IMM20: ArgType = 28
const ARG_JIMM20: ArgType = 29
const ARG_SHAMT5: ArgType = 30
const ARG_SHAMT6: ArgType = 31
// RISC-V Compressed Extension Args
const ARG_RD_P: ArgType = 32
const ARG_FD_P: ArgType = 33
const ARG_RS1_P: ArgType = 34
const ARG_RD_RS1_P: ArgType = 35
const ARG_FS2_P: ArgType = 36
const ARG_RS2_P: ArgType = 37
const ARG_RD_N0: ArgType = 38
const ARG_RS1_N0: ArgType = 39
const ARG_RD_RS1_N0: ArgType = 40
const ARG_C_RS1_N0: ArgType = 41
const ARG_C_RS2_N0: ArgType = 42
const ARG_C_FS2: ArgType = 43
const ARG_C_RS2: ArgType = 44
const ARG_RD_N2: ArgType = 45
const ARG_C_IMM6: ArgType = 46
const ARG_C_NZIMM6: ArgType = 47
const ARG_C_NZUIMM6: ArgType = 48
const ARG_C_UIMM7: ArgType = 49
const ARG_C_UIMM8: ArgType = 50
const ARG_C_UIMM8SP_S: ArgType = 51
const ARG_C_UIMM8SP: ArgType = 52
const ARG_C_UIMM9SP_S: ArgType = 53
const ARG_C_UIMM9SP: ArgType = 54
const ARG_C_BIMM9: ArgType = 55
const ARG_C_NZIMM10: ArgType = 56
const ARG_C_NZUIMM10: ArgType = 57
const ARG_C_IMM12: ArgType = 58
const ARG_C_NZIMM18: ArgType = 59
