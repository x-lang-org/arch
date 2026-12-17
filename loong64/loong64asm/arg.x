// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module loong64asm

type InstArg = uint16

const _: InstArg = 0
const ARG_VA: InstArg = 1
const ARG_VK: InstArg = 2
const ARG_VJ: InstArg = 3
const ARG_VD: InstArg = 4
const ARG_XA: InstArg = 5
const ARG_XK: InstArg = 6
const ARG_XJ: InstArg = 7
const ARG_XD: InstArg = 8
const ARG_FD: InstArg = 9
const ARG_FJ: InstArg = 10
const ARG_FK: InstArg = 11
const ARG_FA: InstArg = 12
const ARG_RD: InstArg = 13
const ARG_RJ: InstArg = 14
const ARG_RK: InstArg = 15
const ARG_OP_4_0: InstArg = 16
const ARG_FCSR_4_0: InstArg = 17
const ARG_FCSR_9_5: InstArg = 18
const ARG_CSR_23_10: InstArg = 19
const ARG_CD: InstArg = 20
const ARG_CJ: InstArg = 21
const ARG_CA: InstArg = 22
const ARG_SA2_16_15: InstArg = 23
const ARG_SA3_17_15: InstArg = 24
const ARG_CODE_4_0: InstArg = 25
const ARG_CODE_14_0: InstArg = 26
const ARG_UI1_10_10: InstArg = 27
const ARG_UI2_11_10: InstArg = 28
const ARG_UI3_12_10: InstArg = 29
const ARG_UI4_13_10: InstArg = 30
const ARG_UI5_14_10: InstArg = 31
const ARG_UI6_15_10: InstArg = 32
const ARG_UI7_16_10: InstArg = 33
const ARG_UI8_17_10: InstArg = 34
const ARG_UI12_21_10: InstArg = 35
const ARG_LSBW: InstArg = 36
const ARG_MSBW: InstArg = 37
const ARG_LSBD: InstArg = 38
const ARG_MSBD: InstArg = 39
const ARG_HINT_4_0: InstArg = 40
const ARG_HINT_14_0: InstArg = 41
const ARG_LEVEL_14_0: InstArg = 42
const ARG_LEVEL_17_10: InstArg = 43
const ARG_SEQ_17_10: InstArg = 44
const ARG_SI5_14_10: InstArg = 45
const ARG_SI8_17_10: InstArg = 46
const ARG_SI9_18_10: InstArg = 47
const ARG_SI10_19_10: InstArg = 48
const ARG_SI11_20_10: InstArg = 49
const ARG_SI12_21_10: InstArg = 50
const ARG_SI14_23_10: InstArg = 51
const ARG_SI16_25_10: InstArg = 52
const ARG_SI20_24_5: InstArg = 53
const ARG_OFFSET_20_0: InstArg = 54
const ARG_OFFSET_25_0: InstArg = 55
const ARG_OFFSET_15_0: InstArg = 56
const ARG_IDX1_18_18: InstArg = 57
const ARG_IDX2_19_18: InstArg = 58
const ARG_IDX3_20_18: InstArg = 59
const ARG_IDX4_21_18: InstArg = 60
const ARG_IDX5_22_18: InstArg = 61
const ARG_I13_17_5: InstArg = 62
