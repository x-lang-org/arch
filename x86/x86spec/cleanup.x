// Copyright 2016 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import fmt
import os
import sort
import strings

// encodeReplace maps (argument, encoding) pairs to the corrected argument.
// We use a suffix 1 for the register and 2 for the r/m in the modrm byte.
// We use a suffix V for a register number specified in the VEX.vvvv bits.
let encode_replace = ({[string; 2]: string}) { ([string; 2]) { "mm", "ModRM:reg" }: "mm1", ([string; 2]) { "mm", "ModRM:r/m" }: "mm2", ([string; 2]) { "mm1", "ModRM:r/m" }: "mm2", ([string; 2]) { "mm2", "ModRM:reg" }: "mm1", ([string; 2]) { "mm/m32", "ModRM:r/m" }: "mm2/m32", ([string; 2]) { "mm/m64", "ModRM:r/m" }: "mm2/m64", ([string; 2]) { "xmm", "ModRM:reg" }: "xmm1", ([string; 2]) { "xmm", "ModRM:r/m" }: "xmm2", ([string; 2]) { "xmm/m64", "ModRM:r/m" }: "xmm2/m64", ([string; 2]) { "xmm0", "ModRM:reg" }: "xmm1", ([string; 2]) { "xmm1", "ModRM:r/m" }: "xmm2", ([string; 2]) { "xmm1/m16", "ModRM:r/m" }: "xmm2/m16", ([string; 2]) { "xmm1/m32", "ModRM:r/m" }: "xmm2/m32", ([string; 2]) { "xmm1/m64", "ModRM:r/m" }: "xmm2/m64", ([string; 2]) { "xmm1/m128", "ModRM:r/m" }: "xmm2/m128", ([string; 2]) { "xmm1/m256", "ModRM:r/m" }: "xmm2/m256", ([string; 2]) { "xmm/m16", "ModRM:r/m" }: "xmm2/m16", ([string; 2]) { "xmm/m32", "ModRM:r/m" }: "xmm2/m32", ([string; 2]) { "xmm/m64", "ModRM:r/m" }: "xmm2/m64", ([string; 2]) { "xmm/m128", "ModRM:r/m" }: "xmm2/m128", ([string; 2]) { "xmm/m256", "ModRM:r/m" }: "xmm2/m256", ([string; 2]) { "xmm3", "ModRM:reg" }: "xmm1", ([string; 2]) { "xmm3", "ModRM:r/m" }: "xmm2", ([string; 2]) { "xmm3/m16", "ModRM:r/m" }: "xmm2/m16", ([string; 2]) { "xmm3/m32", "ModRM:r/m" }: "xmm2/m32", ([string; 2]) { "xmm3/m64", "ModRM:r/m" }: "xmm2/m64", ([string; 2]) { "xmm3/m128", "ModRM:r/m" }: "xmm2/m128", ([string; 2]) { "xmm3/m256", "ModRM:r/m" }: "xmm2/m256", ([string; 2]) { "xmm2", "ModRM:reg" }: "xmm1", ([string; 2]) { "xmm2/m16", "ModRM:reg" }: "xmm1/m16", ([string; 2]) { "xmm2/m32", "ModRM:reg" }: "xmm1/m32", ([string; 2]) { "xmm2/m64", "ModRM:reg" }: "xmm1/m64", ([string; 2]) { "xmm2/m128", "ModRM:reg" }: "xmm1/m128", ([string; 2]) { "xmm2/m256", "ModRM:reg" }: "xmm1/m256", ([string; 2]) { "ymm", "ModRM:reg" }: "ymm1", ([string; 2]) { "ymm", "ModRM:r/m" }: "ymm2", ([string; 2]) { "ymm0", "ModRM:reg" }: "ymm1", ([string; 2]) { "ymm1", "ModRM:r/m" }: "ymm2", ([string; 2]) { "ymm1/m16", "ModRM:r/m" }: "ymm2/m16", ([string; 2]) { "ymm1/m32", "ModRM:r/m" }: "ymm2/m32", ([string; 2]) { "ymm1/m64", "ModRM:r/m" }: "ymm2/m64", ([string; 2]) { "ymm1/m128", "ModRM:r/m" }: "ymm2/m128", ([string; 2]) { "ymm1/m256", "ModRM:r/m" }: "ymm2/m256", ([string; 2]) { "ymm3", "ModRM:reg" }: "ymm1", ([string; 2]) { "ymm3", "ModRM:r/m" }: "ymm2", ([string; 2]) { "ymm3/m16", "ModRM:r/m" }: "ymm2/m16", ([string; 2]) { "ymm3/m32", "ModRM:r/m" }: "ymm2/m32", ([string; 2]) { "ymm3/m64", "ModRM:r/m" }: "ymm2/m64", ([string; 2]) { "ymm3/m128", "ModRM:r/m" }: "ymm2/m128", ([string; 2]) { "ymm3/m256", "ModRM:r/m" }: "ymm2/m256", ([string; 2]) { "ymm2", "ModRM:reg" }: "ymm1", ([string; 2]) { "ymm2/m16", "ModRM:reg" }: "ymm1/m16", ([string; 2]) { "ymm2/m32", "ModRM:reg" }: "ymm1/m32", ([string; 2]) { "ymm2/m64", "ModRM:reg" }: "ymm1/m64", ([string; 2]) { "ymm2/m128", "ModRM:reg" }: "ymm1/m128", ([string; 2]) { "ymm2/m256", "ModRM:reg" }: "ymm1/m256", ([string; 2]) { "xmm1", "VEX.vvvv" }: "xmmV", ([string; 2]) { "xmm2", "VEX.vvvv" }: "xmmV", ([string; 2]) { "ymm1", "VEX.vvvv" }: "ymmV", ([string; 2]) { "ymm2", "VEX.vvvv" }: "ymmV", ([string; 2]) { "xmm4", "imm8[7:4]" }: "xmmIH", ([string; 2]) { "ymm4", "imm8[7:4]" }: "ymmIH", ([string; 2]) { "r8", "opcode + rd" }: "r8op", ([string; 2]) { "r16", "opcode + rd" }: "r16op", ([string; 2]) { "r32", "opcode + rd" }: "r32op", ([string; 2]) { "r64", "opcode + rd" }: "r64op", ([string; 2]) { "reg/m32", "ModRM:r/m" }: "r/m32", ([string; 2]) { "reg/m16", "ModRM:r/m" }: "r32/m16", ([string; 2]) { "bnd", "ModRM:reg" }: "bnd1", ([string; 2]) { "bnd2", "ModRM:reg" }: "bnd1", ([string; 2]) { "bnd1/m64", "ModRM:r/m" }: "bnd2/m64", ([string; 2]) { "bnd1/m128", "ModRM:r/m" }: "bnd2/m128", ([string; 2]) { "r32a", "ModRM:reg" }: "r32", ([string; 2]) { "r64a", "ModRM:reg" }: "r64", ([string; 2]) { "r32", "VEX.vvvv" }: "r32V", ([string; 2]) { "r64", "VEX.vvvv" }: "r64V", ([string; 2]) { "r32b", "VEX.vvvv" }: "r32V", ([string; 2]) { "r64b", "VEX.vvvv" }: "r64V", ([string; 2]) { "r64", "VEX.vvvv" }: "r64V", ([string; 2]) { "ST", "ST(0)" }: "ST(0)" }

// A few instructions do not have the usual encoding descriptions.
// Supply them.
let encodings = ({string: [string]}) { "FADD m32fp": ([string]) { "ModRM:r/m (r)" }, "FADD m64fp": ([string]) { "ModRM:r/m (r)" }, "FADD ST(0), ST(i)": ([string]) { "ST(0) (r, w)", "ST(i) (r)" }, "FADD ST(i), ST(0)": ([string]) { "ST(i) (r, w)", "ST(0) (r)" }, "FADDP ST(i), ST(0)": ([string]) { "ST(i) (r, w)", "ST(0) (r)" }, "FIADD m32int": ([string]) { "ModRM:r/m (r)" }, "FIADD m16int": ([string]) { "ModRM:r/m (r)" }, "FBLD m80dec": ([string]) { "ModRM:r/m (r)" }, "FBSTP m80bcd": ([string]) { "ModRM:r/m (w)" }, "FCMOVB ST(0), ST(i)": ([string]) { "ST(0) (r, w)", "ST(i) (r)" }, "FCMOVE ST(0), ST(i)": ([string]) { "ST(0) (r, w)", "ST(i) (r)" }, "FCMOVBE ST(0), ST(i)": ([string]) { "ST(0) (r, w)", "ST(i) (r)" }, "FCMOVU ST(0), ST(i)": ([string]) { "ST(0) (r, w)", "ST(i) (r)" }, "FCMOVNB ST(0), ST(i)": ([string]) { "ST(0) (r, w)", "ST(i) (r)" }, "FCMOVNE ST(0), ST(i)": ([string]) { "ST(0) (r, w)", "ST(i) (r)" }, "FCMOVNBE ST(0), ST(i)": ([string]) { "ST(0) (r, w)", "ST(i) (r)" }, "FCMOVNU ST(0), ST(i)": ([string]) { "ST(0) (r, w)", "ST(i) (r)" }, "FCOM m32fp": ([string]) { "ModRM:r/m (r)" }, "FCOM m64fp": ([string]) { "ModRM:r/m (r)" }, "FCOM ST(i)": ([string]) { "ST(i) (r)" }, "FCOMP m32fp": ([string]) { "ModRM:r/m (r)" }, "FCOMP m64fp": ([string]) { "ModRM:r/m (r)" }, "FCOMP ST(i)": ([string]) { "ST(i) (r)" }, "FCOMI ST, ST(i)": ([string]) { "ST(0) (r)", "ST(i) (r)" }, "FCOMIP ST, ST(i)": ([string]) { "ST(0) (r)", "ST(i) (r)" }, "FUCOMI ST, ST(i)": ([string]) { "ST(0) (r)", "ST(i) (r)" }, "FUCOMIP ST, ST(i)": ([string]) { "ST(0) (r)", "ST(i) (r)" }, "FDIV m32fp": ([string]) { "ModRM:r/m (r)" }, "FDIV m64fp": ([string]) { "ModRM:r/m (r)" }, "FDIV ST(0), ST(i)": ([string]) { "ST(0) (r, w)", "ST(i) (r)" }, "FDIV ST(i), ST(0)": ([string]) { "ST(i) (r, w)", "ST(0) (r)" }, "FDIVP ST(i), ST(0)": ([string]) { "ST(i) (r, w)", "ST(0) (r)" }, "FIDIV m16int": ([string]) { "ModRM:r/m (r)" }, "FIDIV m32int": ([string]) { "ModRM:r/m (r)" }, "FIDIV m64int": ([string]) { "ModRM:r/m (r)" }, "FDIVR m32fp": ([string]) { "ModRM:r/m (r)" }, "FDIVR m64fp": ([string]) { "ModRM:r/m (r)" }, "FDIVR ST(0), ST(i)": ([string]) { "ST(0) (r, w)", "ST(i) (r)" }, "FDIVR ST(i), ST(0)": ([string]) { "ST(i) (r, w)", "ST(0) (r)" }, "FDIVRP ST(i), ST(0)": ([string]) { "ST(i) (r, w)", "ST(0) (r)" }, "FIDIVR m16int": ([string]) { "ModRM:r/m (r)" }, "FIDIVR m32int": ([string]) { "ModRM:r/m (r)" }, "FIDIVR m64int": ([string]) { "ModRM:r/m (r)" }, "FFREE ST(i)": ([string]) { "ST(i) (w)" }, "FICOM m16int": ([string]) { "ModRM:r/m (r)" }, "FICOM m32int": ([string]) { "ModRM:r/m (r)" }, "FICOMP m16int": ([string]) { "ModRM:r/m (r)" }, "FICOMP m32int": ([string]) { "ModRM:r/m (r)" }, "FILD m16int": ([string]) { "ModRM:r/m (r)" }, "FILD m32int": ([string]) { "ModRM:r/m (r)" }, "FILD m64int": ([string]) { "ModRM:r/m (r)" }, "FIST m16int": ([string]) { "ModRM:r/m (w)" }, "FIST m32int": ([string]) { "ModRM:r/m (w)" }, "FISTP m16int": ([string]) { "ModRM:r/m (w)" }, "FISTP m32int": ([string]) { "ModRM:r/m (w)" }, "FISTP m64int": ([string]) { "ModRM:r/m (w)" }, "FISTTP m16int": ([string]) { "ModRM:r/m (w)" }, "FISTTP m32int": ([string]) { "ModRM:r/m (w)" }, "FISTTP m64int": ([string]) { "ModRM:r/m (w)" }, "FLD m32fp": ([string]) { "ModRM:r/m (r)" }, "FLD m64fp": ([string]) { "ModRM:r/m (r)" }, "FLD m80fp": ([string]) { "ModRM:r/m (r)" }, "FLD ST(i)": ([string]) { "ST(i) (r)" }, "FLDCW m2byte": ([string]) { "ModRM:r/m (r)" }, "FLDENV m14/28byte": ([string]) { "ModRM:r/m (r)" }, "FMUL m32fp": ([string]) { "ModRM:r/m (r)" }, "FMUL m64fp": ([string]) { "ModRM:r/m (r)" }, "FMUL ST(0), ST(i)": ([string]) { "ST(0) (r, w)", "ST(i) (r)" }, "FMUL ST(i), ST(0)": ([string]) { "ST(i) (r, w)", "ST(0) (r)" }, "FMULP ST(i), ST(0)": ([string]) { "ST(i) (r, w)", "ST(0) (r)" }, "FIMUL m16int": ([string]) { "ModRM:r/m (r)" }, "FIMUL m32int": ([string]) { "ModRM:r/m (r)" }, "FRSTOR m94/108byte": ([string]) { "ModRM:r/m (r)" }, "FSAVE m94/108byte": ([string]) { "ModRM:r/m (w)" }, "FNSAVE m94/108byte": ([string]) { "ModRM:r/m (w)" }, "FST m32fp": ([string]) { "ModRM:r/m (w)" }, "FST m64fp": ([string]) { "ModRM:r/m (w)" }, "FST m80fp": ([string]) { "ModRM:r/m (w)" }, "FST ST(i)": ([string]) { "ST(i) (w)" }, "FSTP m32fp": ([string]) { "ModRM:r/m (w)" }, "FSTP m64fp": ([string]) { "ModRM:r/m (w)" }, "FSTP m80fp": ([string]) { "ModRM:r/m (w)" }, "FSTP ST(i)": ([string]) { "ST(i) (w)" }, "FSTCW m2byte": ([string]) { "ModRM:r/m (w)" }, "FNSTCW m2byte": ([string]) { "ModRM:r/m (w)" }, "FSTENV m14/28byte": ([string]) { "ModRM:r/m (w)" }, "FNSTENV m14/28byte": ([string]) { "ModRM:r/m (w)" }, "FSTSW m2byte": ([string]) { "ModRM:r/m (w)" }, "FSTSW AX": ([string]) { "AX (w)" }, "FNSTSW m2byte": ([string]) { "ModRM:r/m (w)" }, "FNSTSW AX": ([string]) { "AX (w)" }, "FSUB m32fp": ([string]) { "ModRM:r/m (r)" }, "FSUB m64fp": ([string]) { "ModRM:r/m (r)" }, "FSUB ST(0), ST(i)": ([string]) { "ST(0) (r, w)", "ST(i) (r)" }, "FSUB ST(i), ST(0)": ([string]) { "ST(i) (r, w)", "ST(0) (r)" }, "FSUBP ST(i), ST(0)": ([string]) { "ST(i) (r, w)", "ST(0) (r)" }, "FISUB m16int": ([string]) { "ModRM:r/m (r)" }, "FISUB m32int": ([string]) { "ModRM:r/m (r)" }, "FSUBR m32fp": ([string]) { "ModRM:r/m (r)" }, "FSUBR m64fp": ([string]) { "ModRM:r/m (r)" }, "FSUBR ST(0), ST(i)": ([string]) { "ST(0) (r, w)", "ST(i) (r)" }, "FSUBR ST(i), ST(0)": ([string]) { "ST(i) (r, w)", "ST(0) (r)" }, "FSUBRP ST(i), ST(0)": ([string]) { "ST(i) (r, w)", "ST(0) (r)" }, "FISUBR m16int": ([string]) { "ModRM:r/m (r)" }, "FISUBR m32int": ([string]) { "ModRM:r/m (r)" }, "FISUBR m64int": ([string]) { "ModRM:r/m (r)" }, "FUCOM ST(i)": ([string]) { "ST(i) (r)" }, "FUCOMP ST(i)": ([string]) { "ST(i) (r)" }, "FXCH ST(i)": ([string]) { "ST(i) (r, w)" }, "POP DS": ([string]) { "DS (w)" }, "POP ES": ([string]) { "ES (w)" }, "POP FS": ([string]) { "FS (w)" }, "POP GS": ([string]) { "GS (w)" }, "POP SS": ([string]) { "SS (w)" }, "POP CS": ([string]) { "CS (w)" }, "PUSH CS": ([string]) { "CS (r)" }, "PUSH DS": ([string]) { "DS (r)" }, "PUSH ES": ([string]) { "ES (r)" }, "PUSH FS": ([string]) { "FS (r)" }, "PUSH GS": ([string]) { "GS (r)" }, "PUSH SS": ([string]) { "SS (r)" }, "INT 3": ([string]) { "3 (r)" }, "BNDLDX bnd, mib": ([string]) { "ModRM:reg (w)", "ModRM:r/m (r)" }, "BNDSTX mib, bnd": ([string]) { "ModRM:r/m (r)", "ModRM:reg (r)" }, "CALL rel16": ([string]) { "Offset" }, "CALL rel32": ([string]) { "Offset" }, "IN AL, imm8": ([string]) { "AL (w)", "imm8 (r)" }, "IN AX, imm8": ([string]) { "AX (w)", "imm8 (r)" }, "IN EAX, imm8": ([string]) { "EAX (w)", "imm8 (r)" }, "IN AL, DX": ([string]) { "AL (w)", "DX (r)" }, "IN AX, DX": ([string]) { "AX (w)", "DX (r)" }, "IN EAX, DX": ([string]) { "EAX (w)", "DX (r)" }, "OUT DX, AL": ([string]) { "DX (r)", "AL (r)" }, "OUT DX, AX": ([string]) { "DX (r)", "AX (r)" }, "OUT DX, EAX": ([string]) { "DX (r)", "EAX (r)" }, "OUT imm8, AL": ([string]) { "imm8 (r)", "AL (r)" }, "OUT imm8, AX": ([string]) { "imm8 (r)", "AX (r)" }, "OUT imm8, EAX": ([string]) { "imm8 (r)", "EAX (r)" }, "XCHG AX, r16": ([string]) { "AX (r, w)", "opcode + rd (r, w)" }, "XCHG EAX, r32": ([string]) { "EAX (r, w)", "opcode + rd (r, w)" }, "XCHG RAX, r64": ([string]) { "RAX (r, w)", "opcode + rd (r, w)" }, "INVEPT r32, m128": ([string]) { "ModRM:reg (r)", "ModRM:r/m (r)" }, "INVEPT r64, m128": ([string]) { "ModRM:reg (r)", "ModRM:r/m (r)" }, "INVVPID r32, m128": ([string]) { "ModRM:reg (r)", "ModRM:r/m (r)" }, "INVVPID r64, m128": ([string]) { "ModRM:reg (r)", "ModRM:r/m (r)" }, "VMREAD r/m32, r32": ([string]) { "ModRM:r/m (w)", "ModRM:reg (r)" }, "VMREAD r/m64, r64": ([string]) { "ModRM:r/m (w)", "ModRM:reg (r)" }, "VMWRITE r32, r/m32": ([string]) { "ModRM:reg (r)", "ModRM:r/m (r)" }, "VMWRITE r64, r/m64": ([string]) { "ModRM:reg (r)", "ModRM:r/m (r)" }, "VMCLEAR m64": ([string]) { "ModRM:r/m (w)" }, "VMPTRLD m64": ([string]) { "ModRM:r/m (r)" }, "VMPTRST m64": ([string]) { "ModRM:r/m (w)" }, "VMXON m64": ([string]) { "ModRM:r/m (r)" } }

// opAction lists the read/write actions for individual opcodes,
// where the manual does not.
let op_action = ({string: [string]}) { "ADC": ([string]) { "rw", "r" }, "ADD": ([string]) { "rw", "r" }, "AND": ([string]) { "rw", "r" }, "BLENDVPD": ([string]) { "rw", "r", "r" }, "BLENDVPS": ([string]) { "rw", "r", "r" }, "IN": ([string]) { "w", "r" }, "MOV": ([string]) { "w", "r" }, "OR": ([string]) { "rw", "r" }, "OUT": ([string]) { "r", "r" }, "PBLENDVB": ([string]) { "rw", "r", "r" }, "RCL": ([string]) { "rw", "r" }, "RCR": ([string]) { "rw", "r" }, "ROL": ([string]) { "rw", "r" }, "ROR": ([string]) { "rw", "r" }, "SAL": ([string]) { "rw", "r" }, "SAR": ([string]) { "rw", "r" }, "SBB": ([string]) { "rw", "r" }, "SHL": ([string]) { "rw", "r" }, "SHLD": ([string]) { "rw", "r", "r" }, "SHR": ([string]) { "rw", "r" }, "SHRD": ([string]) { "rw", "r", "r" }, "SUB": ([string]) { "rw", "r", "r" }, "TEST": ([string]) { "r", "r" }, "VBLENDVPD": ([string]) { "rw", "r", "r" }, "VBLENDVPS": ([string]) { "rw", "r", "r" }, "VPBLENDVB": ([string]) { "rw", "r", "r" }, "VPMASKMOVD": ([string]) { "w", "r", "r" }, "VPMASKMOVQ": ([string]) { "w", "r", "r" }, "VPSLLVD": ([string]) { "w", "r", "r" }, "VPSRAVD": ([string]) { "w", "r", "r" }, "VPSRLVD": ([string]) { "w", "r", "r" }, "VPSRLVQ": ([string]) { "w", "r", "r" }, "VINSERTI128": ([string]) { "w", "r", "r" }, "VPBLENDD": ([string]) { "w", "r", "r" }, "VPERMD": ([string]) { "w", "r", "r" }, "VPERMPS": ([string]) { "w", "r", "r" }, "VPERM2I128": ([string]) { "w", "r", "r" }, "VPSLLVQ": ([string]) { "w", "r", "r" }, "XCHG": ([string]) { "rw", "rw" }, "XOR": ([string]) { "rw", "r" } }

// encodeOK lists valid arg, encoding pairs.
// Any pair not listed gets a warning.
let encode_ok = ({[string; 2]: boolean}) { ([string; 2]) { "0", "imm8" }: true, ([string; 2]) { "1", "1" }: true, ([string; 2]) { "1", "imm8" }: true, ([string; 2]) { "<XMM0>", "<XMM0>" }: true, ([string; 2]) { "<XMM0>", "implicit XMM0" }: true, ([string; 2]) { "AL", "AL" }: true, ([string; 2]) { "AL", "AL/AX/EAX/RAX" }: true, ([string; 2]) { "AX", "AL/AX/EAX/RAX" }: true, ([string; 2]) { "AX", "AX" }: true, ([string; 2]) { "AX", "AX/EAX/RAX" }: true, ([string; 2]) { "CL", "CL" }: true, ([string; 2]) { "CR0-CR7", "ModRM:reg" }: true, ([string; 2]) { "CR8", "" }: true, ([string; 2]) { "CS", "CS" }: true, ([string; 2]) { "DR0-DR7", "ModRM:reg" }: true, ([string; 2]) { "DS", "DS" }: true, ([string; 2]) { "DX", "DX" }: true, ([string; 2]) { "EAX", "AL/AX/EAX/RAX" }: true, ([string; 2]) { "EAX", "AX/EAX/RAX" }: true, ([string; 2]) { "EAX", "EAX" }: true, ([string; 2]) { "ES", "ES" }: true, ([string; 2]) { "FS", "FS" }: true, ([string; 2]) { "GS", "GS" }: true, ([string; 2]) { "RAX", "AL/AX/EAX/RAX" }: true, ([string; 2]) { "RAX", "AX/EAX/RAX" }: true, ([string; 2]) { "RAX", "RAX" }: true, ([string; 2]) { "ST", "ST(0)" }: true, ([string; 2]) { "ST(0)", "ST(0)" }: true, ([string; 2]) { "ST(i)", "ST(i)" }: true, ([string; 2]) { "Sreg", "ModRM:reg" }: true, ([string; 2]) { "bnd1", "ModRM:reg" }: true, ([string; 2]) { "bnd2/m128", "ModRM:r/m" }: true, ([string; 2]) { "bnd2/m64", "ModRM:r/m" }: true, ([string; 2]) { "imm16", "imm16" }: true, ([string; 2]) { "imm16", "imm8" }: true, ([string; 2]) { "imm16", "imm8/16/32" }: true, ([string; 2]) { "imm16", "imm8/16/32" }: true, ([string; 2]) { "imm16", "imm8/16/32/64" }: true, ([string; 2]) { "imm16", "iw" }: true, ([string; 2]) { "imm32", "imm8" }: true, ([string; 2]) { "imm32", "imm8/16/32" }: true, ([string; 2]) { "imm32", "imm8/16/32" }: true, ([string; 2]) { "imm32", "imm8/16/32/64" }: true, ([string; 2]) { "imm64", "imm8/16/32/64" }: true, ([string; 2]) { "imm8", "imm8" }: true, ([string; 2]) { "imm8", "imm8/16/32" }: true, ([string; 2]) { "imm8", "imm8/16/32" }: true, ([string; 2]) { "imm8", "imm8/16/32/64" }: true, ([string; 2]) { "imm8", "imm8[3:0]" }: true, ([string; 2]) { "m", "ModRM:r/m" }: true, ([string; 2]) { "m128", "ModRM:r/m" }: true, ([string; 2]) { "m14/28byte", "ModRM:r/m" }: true, ([string; 2]) { "m16", "ModRM:r/m" }: true, ([string; 2]) { "m16&16", "ModRM:r/m" }: true, ([string; 2]) { "m16&32", "ModRM:r/m" }: true, ([string; 2]) { "m16&64", "ModRM:r/m" }: true, ([string; 2]) { "m16:16", "ModRM:r/m" }: true, ([string; 2]) { "m16:16", "Offset" }: true, ([string; 2]) { "m16:32", "ModRM:r/m" }: true, ([string; 2]) { "m16:32", "Offset" }: true, ([string; 2]) { "m16:64", "ModRM:r/m" }: true, ([string; 2]) { "m16:64", "Offset" }: true, ([string; 2]) { "m16int", "ModRM:r/m" }: true, ([string; 2]) { "m256", "ModRM:r/m" }: true, ([string; 2]) { "m2byte", "ModRM:r/m" }: true, ([string; 2]) { "m32", "ModRM:r/m" }: true, ([string; 2]) { "m32&32", "ModRM:r/m" }: true, ([string; 2]) { "m32fp", "ModRM:r/m" }: true, ([string; 2]) { "m32int", "ModRM:r/m" }: true, ([string; 2]) { "m512byte", "ModRM:r/m" }: true, ([string; 2]) { "m64", "ModRM:r/m" }: true, ([string; 2]) { "m64fp", "ModRM:r/m" }: true, ([string; 2]) { "m64int", "ModRM:r/m" }: true, ([string; 2]) { "m8", "ModRM:r/m" }: true, ([string; 2]) { "m80bcd", "ModRM:r/m" }: true, ([string; 2]) { "m80dec", "ModRM:r/m" }: true, ([string; 2]) { "m80fp", "ModRM:r/m" }: true, ([string; 2]) { "m94/108byte", "ModRM:r/m" }: true, ([string; 2]) { "mem", "ModRM:r/m" }: true, ([string; 2]) { "mib", "ModRM:r/m" }: true, ([string; 2]) { "mm/m32", "ModRM:r/m" }: true, ([string; 2]) { "mm1", "ModRM:reg" }: true, ([string; 2]) { "mm2", "ModRM:r/m" }: true, ([string; 2]) { "mm2/m32", "ModRM:r/m" }: true, ([string; 2]) { "mm2/m64", "ModRM:r/m" }: true, ([string; 2]) { "moffs16", "Moffs" }: true, ([string; 2]) { "moffs32", "Moffs" }: true, ([string; 2]) { "moffs64", "Moffs" }: true, ([string; 2]) { "moffs8", "Moffs" }: true, ([string; 2]) { "ptr16:16", "Offset" }: true, ([string; 2]) { "ptr16:32", "Offset" }: true, ([string; 2]) { "r/m16", "ModRM:r/m" }: true, ([string; 2]) { "r/m32", "ModRM:r/m" }: true, ([string; 2]) { "r/m64", "ModRM:r/m" }: true, ([string; 2]) { "r/m8", "ModRM:r/m" }: true, ([string; 2]) { "r16", "ModRM:reg" }: true, ([string; 2]) { "r16op", "opcode + rd" }: true, ([string; 2]) { "r32", "ModRM:reg" }: true, ([string; 2]) { "r32", "VEX.vvvv" }: true, ([string; 2]) { "r32/m16", "ModRM:r/m" }: true, ([string; 2]) { "r32/m8", "ModRM:r/m" }: true, ([string; 2]) { "r32V", "VEX.vvvv" }: true, ([string; 2]) { "r32op", "opcode + rd" }: true, ([string; 2]) { "r64", "ModRM:reg" }: true, ([string; 2]) { "r64/m16", "ModRM:r/m" }: true, ([string; 2]) { "r64V", "VEX.vvvv" }: true, ([string; 2]) { "r64op", "opcode + rd" }: true, ([string; 2]) { "r8", "ModRM:reg" }: true, ([string; 2]) { "r8op", "opcode + rd" }: true, ([string; 2]) { "rel16", "Offset" }: true, ([string; 2]) { "rel32", "Offset" }: true, ([string; 2]) { "rel8", "Offset" }: true, ([string; 2]) { "rmr16", "ModRM:r/m" }: true, ([string; 2]) { "rmr32", "ModRM:r/m" }: true, ([string; 2]) { "rmr64", "ModRM:r/m" }: true, ([string; 2]) { "xmm/m128", "ModRM:r/m" }: true, ([string; 2]) { "xmm/m32", "ModRM:r/m" }: true, ([string; 2]) { "xmm1", "ModRM:reg" }: true, ([string; 2]) { "xmm2", "ModRM:r/m" }: true, ([string; 2]) { "xmm2/m128", "ModRM:r/m" }: true, ([string; 2]) { "xmm2/m16", "ModRM:r/m" }: true, ([string; 2]) { "xmm2/m32", "ModRM:r/m" }: true, ([string; 2]) { "xmm2/m64", "ModRM:r/m" }: true, ([string; 2]) { "xmm2/m8", "ModRM:r/m" }: true, ([string; 2]) { "xmmIH", "imm8[7:4]" }: true, ([string; 2]) { "xmmV", "VEX.vvvv" }: true, ([string; 2]) { "ymm1", "ModRM:reg" }: true, ([string; 2]) { "ymm2", "ModRM:r/m" }: true, ([string; 2]) { "ymm2/m256", "ModRM:r/m" }: true, ([string; 2]) { "ymmIH", "imm8[7:4]" }: true, ([string; 2]) { "ymmV", "VEX.vvvv" }: true, ([string; 2]) { "vm32x", "vsib" }: true, ([string; 2]) { "vm64x", "vsib" }: true, ([string; 2]) { "vm32y", "vsib" }: true, ([string; 2]) { "vm64y", "vsib" }: true, ([string; 2]) { "SS", "SS" }: true, ([string; 2]) { "3", "3" }: true }

// instBlacklist lists the instruction syntaxes to ignore when parsing.
// We exclude Intel's general forms for these not-actually-general instructions.
// The syntax makes it look like arbitrary memory operands can be used when in fact
// the exact address is fixed in all cases - [DI] or [SI], for example
let inst_blacklist = ({string: boolean}) { "CMPS m16, m16": true, "CMPS m32, m32": true, "CMPS m64, m64": true, "CMPS m8, m8": true, "INS m16, DX": true, "INS m32, DX": true, "INS m8, DX": true, "LODS m16": true, "LODS m32": true, "LODS m64": true, "LODS m8": true, "MOVS m16, m16": true, "MOVS m32, m32": true, "MOVS m64, m64": true, "MOVS m8, m8": true, "OUTS DX, m16": true, "OUTS DX, m32": true, "OUTS DX, m8": true, "REP INS m16, DX": true, "REP INS m32, DX": true, "REP INS m8, DX": true, "REP INS r/m32, DX": true, "REP LODS AL": true, "REP LODS AX": true, "REP LODS EAX": true, "REP LODS RAX": true, "REP MOVS m16, m16": true, "REP MOVS m32, m32": true, "REP MOVS m64, m64": true, "REP MOVS m8, m8": true, "REP OUTS DX, m16": true, "REP OUTS DX, m32": true, "REP OUTS DX, m8": true, "REP OUTS DX, r/m16": true, "REP OUTS DX, r/m32": true, "REP OUTS DX, r/m8": true, "REP STOS m16": true, "REP STOS m32": true, "REP STOS m64": true, "REP STOS m8": true, "REPE CMPS m16, m16": true, "REPE CMPS m32, m32": true, "REPE CMPS m64, m64": true, "REPE CMPS m8, m8": true, "REPE SCAS m16": true, "REPE SCAS m32": true, "REPE SCAS m64": true, "REPE SCAS m8": true, "REPNE CMPS m16, m16": true, "REPNE CMPS m32, m32": true, "REPNE CMPS m64, m64": true, "REPNE CMPS m8, m8": true, "REPNE SCAS m16": true, "REPNE SCAS m32": true, "REPNE SCAS m64": true, "REPNE SCAS m8": true, "SCAS m16": true, "SCAS m32": true, "SCAS m64": true, "SCAS m8": true, "STOS m16": true, "STOS m32": true, "STOS m64": true, "STOS m8": true, "XLAT m8": true }

// condPrefs lists preferences for condition code suffixes.
// The first suffix in each pair takes priority over the second.
let cond_prefs = ([[string; 2]]) { ([string; 2]) { "B", "C" }, ([string; 2]) { "B", "NAE" }, ([string; 2]) { "AE", "NB" }, ([string; 2]) { "AE", "NC" }, ([string; 2]) { "E", "Z" }, ([string; 2]) { "NE", "NZ" }, ([string; 2]) { "BE", "NA" }, ([string; 2]) { "A", "NBE" }, ([string; 2]) { "P", "PE" }, ([string; 2]) { "NP", "PO" }, ([string; 2]) { "L", "NGE" }, ([string; 2]) { "GE", "NL" }, ([string; 2]) { "LE", "NG" }, ([string; 2]) { "G", "NLE" } }

// conv16 specifies replacements to turn a 16-bit syntax into a 32-bit syntax.
// If the conv16 can be applied to one form to create a new form with the same
// fixed instruction prefix, the pair is tagged as operand16 and operand32
// respectively.
let conv16 = strings::new_replacer("16:16", "16:32", "16", "32", "AX", "EAX", "CBW", "CWDE", "CMPSW", "CMPSD", "CWD", "CDQ", "INSW", "INSD", "IRET", "IRETD", "LODSW", "LODSD", "MOVSW", "MOVSD", "OUTSW", "OUTSD", "POPA", "POPAD", "POPF", "POPFD", "PUSHA", "PUSHAD", "PUSHF", "PUSHFD", "SCASW", "SCASD", "STOSW", "STOSD")

// fixup records additional modifications needed that are not derived
// from the instructions in the manual. It is keyed by the syntax and opcode.
let fixup = ({[string; 2]: [Fixer]}) { ([string; 2]) { "NOP", "90" }: ([Fixer]) { fix_add_tag("pseudo") }, ([string; 2]) { "PAUSE", "F3 90" }: ([Fixer]) { fix_add_tag("pseudo") }, ([string; 2]) { "CALL m16:16", "FF /3" }: ([Fixer]) { fix_rename("CALL_FAR") }, ([string; 2]) { "CALL m16:32", "FF /3" }: ([Fixer]) { fix_rename("CALL_FAR") }, ([string; 2]) { "CALL m16:64", "REX.W FF /3" }: ([Fixer]) { fix_rename("CALL_FAR") }, ([string; 2]) { "CALL ptr16:16", "9A cd" }: ([Fixer]) { fix_rename("CALL_FAR") }, ([string; 2]) { "CALL ptr16:32", "9A cp" }: ([Fixer]) { fix_rename("CALL_FAR") }, ([string; 2]) { "JMP m16:16", "FF /5" }: ([Fixer]) { fix_rename("JMP_FAR") }, ([string; 2]) { "JMP m16:32", "FF /5" }: ([Fixer]) { fix_rename("JMP_FAR") }, ([string; 2]) { "JMP m16:64", "REX.W FF /5" }: ([Fixer]) { fix_rename("JMP_FAR") }, ([string; 2]) { "JMP ptr16:16", "EA cd" }: ([Fixer]) { fix_rename("JMP_FAR") }, ([string; 2]) { "JMP ptr16:32", "EA cp" }: ([Fixer]) { fix_rename("JMP_FAR") }, ([string; 2]) { "RET imm16", "CA iw" }: ([Fixer]) { fix_rename("RET_FAR"), fix_arg(0, "imm16u") }, ([string; 2]) { "RET", "CB" }: ([Fixer]) { fix_rename("RET_FAR") }, ([string; 2]) { "ENTER imm16, imm8", "C8 iw ib" }: ([Fixer]) { fix_arg(1, "imm8b") }, ([string; 2]) { "RET imm16", "C2 iw" }: ([Fixer]) { fix_arg(0, "imm16u") }, ([string; 2]) { "IN AL, imm8", "E4 ib" }: ([Fixer]) { fix_arg(1, "imm8u") }, ([string; 2]) { "IN AX, imm8", "E5 ib" }: ([Fixer]) { fix_arg(1, "imm8u") }, ([string; 2]) { "IN EAX, imm8", "E5 ib" }: ([Fixer]) { fix_arg(1, "imm8u"), fix_add_tag("operand64") }, ([string; 2]) { "OUT imm8, AL", "E6 ib" }: ([Fixer]) { fix_arg(0, "imm8u") }, ([string; 2]) { "OUT imm8, AX", "E7 ib" }: ([Fixer]) { fix_arg(0, "imm8u") }, ([string; 2]) { "OUT imm8, EAX", "E7 ib" }: ([Fixer]) { fix_arg(0, "imm8u"), fix_add_tag("operand64") }, ([string; 2]) { "MOV r8op, imm8", "B0+rb ib" }: ([Fixer]) { fix_arg(1, "imm8u") }, ([string; 2]) { "MOV r8op, imm8", "REX B0+rb ib" }: ([Fixer]) { fix_arg(1, "imm8u"), fix_add_tag("pseudo64") }, ([string; 2]) { "MOV r/m8, imm8", "C6 /0 ib" }: ([Fixer]) { fix_arg(1, "imm8u") }, ([string; 2]) { "MOV r/m8, imm8", "REX C6 /0 ib" }: ([Fixer]) { fix_arg(1, "imm8u"), fix_add_tag("pseudo64") }, ([string; 2]) { "MOVSX r32, r/m16", "0F BF /r" }: ([Fixer]) { fix_remove_tag("operand16"), fix_add_tag("operand32") }, ([string; 2]) { "MOVZX r32, r/m16", "0F B7 /r" }: ([Fixer]) { fix_remove_tag("operand16") }, ([string; 2]) { "SLDT r/m16", "0F 00 /0" }: ([Fixer]) { fix_remove_tag("operand32") }, ([string; 2]) { "STR r/m16", "0F 00 /1" }: ([Fixer]) { fix_add_tag("operand16") }, ([string; 2]) { "BSWAP r32op", "0F C8+rd" }: ([Fixer]) { fix_remove_tag("operand16") }, ([string; 2]) { "MOV Sreg, r/m16", "8E /r" }: ([Fixer]) { fix_remove_tag("operand32") }, ([string; 2]) { "MOV Sreg, r/m64", "REX.W 8E /r" }: ([Fixer]) { fix_arg(1, "r/m16") }, ([string; 2]) { "MOV r/m64, Sreg", "REX.W 8C /r" }: ([Fixer]) { fix_arg(0, "r/m16") }, ([string; 2]) { "MOV r/m16, Sreg", "8C /r" }: ([Fixer]) { fix_remove_tag("operand32") }, ([string; 2]) { "MOV r/m64, imm32", "REX.W C7 /0 io" }: ([Fixer]) { fix_opcode("REX.W C7 /0 id") }, ([string; 2]) { "POP FS", "0F A1" }: ([Fixer]) { fix_if_valid("N.E.", "V", fix_add_tag("operand64")) }, ([string; 2]) { "POP GS", "0F A9" }: ([Fixer]) { fix_if_valid("N.E.", "V", fix_add_tag("operand64")) }, ([string; 2]) { "LEAVE", "C9" }: ([Fixer]) { fix_if_valid("N.E.", "V", fix_add_tag("operand64")) }, ([string; 2]) { "IN EAX, DX", "ED" }: ([Fixer]) { fix_add_tag("operand64") }, ([string; 2]) { "INSD", "6D" }: ([Fixer]) { fix_add_tag("operand64") }, ([string; 2]) { "OUT DX, EAX", "EF" }: ([Fixer]) { fix_add_tag("operand64") }, ([string; 2]) { "OUTSD", "6F" }: ([Fixer]) { fix_add_tag("operand64") }, ([string; 2]) { "XBEGIN rel32", "C7 F8 cd" }: ([Fixer]) { fix_add_tag("operand64") }, ([string; 2]) { "FWAIT", "9B" }: ([Fixer]) { fix_remove_tag("pseudo") }, ([string; 2]) { "WAIT", "9B" }: ([Fixer]) { fix_add_tag("pseudo") }, ([string; 2]) { "LAHF", "9F" }: ([Fixer]) { fix_valid("V", "V") }, ([string; 2]) { "SAHF", "9E" }: ([Fixer]) { fix_valid("V", "V") }, ([string; 2]) { "JZ rel16", "0F 84 cw" }: ([Fixer]) { fix_add_tag("operand16"), fix_remove_tag("operand32") }, ([string; 2]) { "JZ rel32", "0F 84 cd" }: ([Fixer]) { fix_add_tag("operand32"), fix_remove_tag("operand16") }, ([string; 2]) { "XCHG r/m16, r16", "87 /r" }: ([Fixer]) { fix_remove_tag("pseudo") }, ([string; 2]) { "MOV rmr64, CR8", "REX.R + 0F 20 /0" }: ([Fixer]) { fix_add_tag("pseudo") }, ([string; 2]) { "MOV CR8, rmr64", "REX.R + 0F 22 /0" }: ([Fixer]) { fix_add_tag("pseudo") }, ([string; 2]) { "ADCX r32, r/m32", "66 0F 38 F6 /r" }: ([Fixer]) { fix_add_tag("operand16"), fix_add_tag("operand32") }, ([string; 2]) { "ADOX r32, r/m32", "F3 0F 38 F6 /r" }: ([Fixer]) { fix_add_tag("operand16"), fix_add_tag("operand32") }, ([string; 2]) { "POPFQ", "9D" }: ([Fixer]) { fix_add_tag("operand32"), fix_add_tag("operand64") }, ([string; 2]) { "PUSHFQ", "9C" }: ([Fixer]) { fix_add_tag("operand32"), fix_add_tag("operand64") }, ([string; 2]) { "JCXZ rel8", "E3 cb" }: ([Fixer]) { fix_add_tag("address16") }, ([string; 2]) { "JECXZ rel8", "E3 cb" }: ([Fixer]) { fix_add_tag("address32") }, ([string; 2]) { "JRCXZ rel8", "E3 cb" }: ([Fixer]) { fix_add_tag("address64") }, ([string; 2]) { "PUSH r64op", "50+rd" }: ([Fixer]) { fix_add_tag("operand32"), fix_add_tag("operand64") }, ([string; 2]) { "PUSH r/m64", "FF /6" }: ([Fixer]) { fix_add_tag("operand32"), fix_add_tag("operand64") }, ([string; 2]) { "POP r64op", "58+rd" }: ([Fixer]) { fix_add_tag("operand32"), fix_add_tag("operand64") }, ([string; 2]) { "POP r/m64", "8F /0" }: ([Fixer]) { fix_add_tag("operand32"), fix_add_tag("operand64") }, ([string; 2]) { "SMSW r/m16", "0F 01 /4" }: ([Fixer]) { fix_add_tag("operand16") }, ([string; 2]) { "SMSW r32/m16", "0F 01 /4" }: ([Fixer]) { fix_remove_tag("operand16"), fix_add_tag("operand32") }, ([string; 2]) { "JA rel16", "0F 87 cw" }: ([Fixer]) { fix_add_tag("operand16") }, ([string; 2]) { "JAE rel16", "0F 83 cw" }: ([Fixer]) { fix_add_tag("operand16") }, ([string; 2]) { "JB rel16", "0F 82 cw" }: ([Fixer]) { fix_add_tag("operand16") }, ([string; 2]) { "JBE rel16", "0F 86 cw" }: ([Fixer]) { fix_add_tag("operand16") }, ([string; 2]) { "JE rel16", "0F 84 cw" }: ([Fixer]) { fix_add_tag("operand16") }, ([string; 2]) { "JG rel16", "0F 8F cw" }: ([Fixer]) { fix_add_tag("operand16") }, ([string; 2]) { "JGE rel16", "0F 8D cw" }: ([Fixer]) { fix_add_tag("operand16") }, ([string; 2]) { "JL rel16", "0F 8C cw" }: ([Fixer]) { fix_add_tag("operand16") }, ([string; 2]) { "JLE rel16", "0F 8E cw" }: ([Fixer]) { fix_add_tag("operand16") }, ([string; 2]) { "JNE rel16", "0F 85 cw" }: ([Fixer]) { fix_add_tag("operand16") }, ([string; 2]) { "JNO rel16", "0F 81 cw" }: ([Fixer]) { fix_add_tag("operand16") }, ([string; 2]) { "JNP rel16", "0F 8B cw" }: ([Fixer]) { fix_add_tag("operand16") }, ([string; 2]) { "JNS rel16", "0F 89 cw" }: ([Fixer]) { fix_add_tag("operand16") }, ([string; 2]) { "JO rel16", "0F 80 cw" }: ([Fixer]) { fix_add_tag("operand16") }, ([string; 2]) { "JP rel16", "0F 8A cw" }: ([Fixer]) { fix_add_tag("operand16") }, ([string; 2]) { "JS rel16", "0F 88 cw" }: ([Fixer]) { fix_add_tag("operand16") }, ([string; 2]) { "JA rel32", "0F 87 cd" }: ([Fixer]) { fix_add_tag("operand32") }, ([string; 2]) { "JAE rel32", "0F 83 cd" }: ([Fixer]) { fix_add_tag("operand32") }, ([string; 2]) { "JB rel32", "0F 82 cd" }: ([Fixer]) { fix_add_tag("operand32") }, ([string; 2]) { "JBE rel32", "0F 86 cd" }: ([Fixer]) { fix_add_tag("operand32") }, ([string; 2]) { "JE rel32", "0F 84 cd" }: ([Fixer]) { fix_add_tag("operand32") }, ([string; 2]) { "JG rel32", "0F 8F cd" }: ([Fixer]) { fix_add_tag("operand32") }, ([string; 2]) { "JGE rel32", "0F 8D cd" }: ([Fixer]) { fix_add_tag("operand32") }, ([string; 2]) { "JL rel32", "0F 8C cd" }: ([Fixer]) { fix_add_tag("operand32") }, ([string; 2]) { "JLE rel32", "0F 8E cd" }: ([Fixer]) { fix_add_tag("operand32") }, ([string; 2]) { "JNE rel32", "0F 85 cd" }: ([Fixer]) { fix_add_tag("operand32") }, ([string; 2]) { "JNO rel32", "0F 81 cd" }: ([Fixer]) { fix_add_tag("operand32") }, ([string; 2]) { "JNP rel32", "0F 8B cd" }: ([Fixer]) { fix_add_tag("operand32") }, ([string; 2]) { "JNS rel32", "0F 89 cd" }: ([Fixer]) { fix_add_tag("operand32") }, ([string; 2]) { "JO rel32", "0F 80 cd" }: ([Fixer]) { fix_add_tag("operand32") }, ([string; 2]) { "JP rel32", "0F 8A cd" }: ([Fixer]) { fix_add_tag("operand32") }, ([string; 2]) { "JS rel32", "0F 88 cd" }: ([Fixer]) { fix_add_tag("operand32") }, ([string; 2]) { "LSL r16, r/m16", "0F 03 /r" }: ([Fixer]) { fix_add_tag("operand16") } }

let extra_insts = ([&Instruction]) { &Instruction { syntax: "ICEBP", opcode: "F1", valid32: "V", valid64: "V" }, &Instruction { syntax: "UD1", opcode: "0F B9", valid32: "V", valid64: "V" }, &Instruction { syntax: "FFREEP ST(i)", opcode: "DF C0+i", valid32: "V", valid64: "V", action: "w" }, &Instruction { syntax: "MOVNTSD m64, xmm1", opcode: "F2 0F 2B /r", valid32: "V", valid64: "V", cpuid: "SSE", action: "w,r" }, &Instruction { syntax: "MOVNTSS m32, xmm1", opcode: "F3 0F 2B /r", valid32: "V", valid64: "V", cpuid: "SSE", action: "w,r" }, &Instruction { syntax: "CALL rel32", opcode: "E8 cd", valid32: "N.S.", valid64: "V", tags: ([string]) { "operand16", "operand64" }, action: "r" }, &Instruction { syntax: "JMP rel32", opcode: "E9 cd", valid32: "N.S.", valid64: "V", tags: ([string]) { "operand16", "operand64" }, action: "r" }, &Instruction { syntax: "JA rel32", opcode: "0F 87 cd", valid32: "N.S.", valid64: "V", tags: ([string]) { "operand16", "operand64" }, action: "r" }, &Instruction { syntax: "JAE rel32", opcode: "0F 83 cd", valid32: "N.S.", valid64: "V", tags: ([string]) { "operand16", "operand64" }, action: "r" }, &Instruction { syntax: "JB rel32", opcode: "0F 82 cd", valid32: "N.S.", valid64: "V", tags: ([string]) { "operand16", "operand64" }, action: "r" }, &Instruction { syntax: "JBE rel32", opcode: "0F 86 cd", valid32: "N.S.", valid64: "V", tags: ([string]) { "operand16", "operand64" }, action: "r" }, &Instruction { syntax: "JE rel32", opcode: "0F 84 cd", valid32: "N.S.", valid64: "V", tags: ([string]) { "operand16", "operand64" }, action: "r" }, &Instruction { syntax: "JG rel32", opcode: "0F 8F cd", valid32: "N.S.", valid64: "V", tags: ([string]) { "operand16", "operand64" }, action: "r" }, &Instruction { syntax: "JGE rel32", opcode: "0F 8D cd", valid32: "N.S.", valid64: "V", tags: ([string]) { "operand16", "operand64" }, action: "r" }, &Instruction { syntax: "JL rel32", opcode: "0F 8C cd", valid32: "N.S.", valid64: "V", tags: ([string]) { "operand16", "operand64" }, action: "r" }, &Instruction { syntax: "JLE rel32", opcode: "0F 8E cd", valid32: "N.S.", valid64: "V", tags: ([string]) { "operand16", "operand64" }, action: "r" }, &Instruction { syntax: "JNE rel32", opcode: "0F 85 cd", valid32: "N.S.", valid64: "V", tags: ([string]) { "operand16", "operand64" }, action: "r" }, &Instruction { syntax: "JNO rel32", opcode: "0F 81 cd", valid32: "N.S.", valid64: "V", tags: ([string]) { "operand16", "operand64" }, action: "r" }, &Instruction { syntax: "JNP rel32", opcode: "0F 8B cd", valid32: "N.S.", valid64: "V", tags: ([string]) { "operand16", "operand64" }, action: "r" }, &Instruction { syntax: "JNS rel32", opcode: "0F 89 cd", valid32: "N.S.", valid64: "V", tags: ([string]) { "operand16", "operand64" }, action: "r" }, &Instruction { syntax: "JO rel32", opcode: "0F 80 cd", valid32: "N.S.", valid64: "V", tags: ([string]) { "operand16", "operand64" }, action: "r" }, &Instruction { syntax: "JP rel32", opcode: "0F 8A cd", valid32: "N.S.", valid64: "V", tags: ([string]) { "operand16", "operand64" }, action: "r" }, &Instruction { syntax: "JS rel32", opcode: "0F 88 cd", valid32: "N.S.", valid64: "V", tags: ([string]) { "operand16", "operand64" }, action: "r" }, &Instruction { syntax: "MOVSX r16, r/m16", opcode: "0F BF /r", valid32: "V", valid64: "V", tags: ([string]) { "operand16" }, action: "w,r" }, &Instruction { syntax: "MOVSXD r16, r/m32", opcode: "63 /r", valid32: "N.E.", valid64: "V", tags: ([string]) { "operand16" }, action: "w,r" }, &Instruction { syntax: "MOVSXD r32, r/m32", opcode: "63 /r", valid32: "N.E.", valid64: "V", tags: ([string]) { "operand32" }, action: "w,r" }, &Instruction { syntax: "MOVZX r16, r/m16", opcode: "0F B7 /r", valid32: "V", valid64: "V", tags: ([string]) { "operand16" }, action: "w,r" }, &Instruction { syntax: "LAR r64, r/m16", opcode: "REX.W 0F 02 /r", valid32: "N.E.", valid64: "V", action: "w,r" }, &Instruction { syntax: "SLDT r32/m16", opcode: "0F 00 /0", valid32: "V", valid64: "V", tags: ([string]) { "operand32" }, action: "w" }, &Instruction { syntax: "STR r32/m16", opcode: "0F 00 /1", valid32: "V", valid64: "V", tags: ([string]) { "operand32" }, action: "w" }, &Instruction { syntax: "STR r64/m16", opcode: "REX.W 0F 00 /1", valid32: "N.E.", valid64: "V", action: "w" }, &Instruction { syntax: "BSWAP r16op", opcode: "0F C8+rd", valid32: "V", valid64: "V", tags: ([string]) { "operand16" }, action: "rw" }, &Instruction { syntax: "MOV Sreg, r32/m16", opcode: "8E /r", valid32: "V", valid64: "V", tags: ([string]) { "operand32" }, action: "w,r" }, &Instruction { syntax: "MOV r/m32, Sreg", opcode: "8C /r", valid32: "V", valid64: "V", tags: ([string]) { "operand32" }, action: "w,r" } }

type Fixer = (&Instruction) -> unit

function fix_add_tag(tag: string) -> Fixer {
    return function(inst: &Instruction) {
        add_tag(inst, tag)
    }
}

function fix_remove_tag(tag: string) -> Fixer {
    return function(inst: &Instruction) {
        remove_tag(inst, tag)
    }
}

function fix_rename(op: string) -> Fixer {
    return function(mutable inst: &Instruction) {
        let (_, args) = split_syntax(inst.syntax)
        inst.syntax = join_syntax(op, args)
    }
}

function fix_arg(i: integer, arg: string) -> Fixer {
    return function(mutable inst: &Instruction) {
        let (op, mutable args) = split_syntax(inst.syntax)
        args[i] = arg
        inst.syntax = join_syntax(op, args)
    }
}

function fix_if_valid(valid32: string, valid64: string, fix: Fixer) -> Fixer {
    return function(inst: &Instruction) {
        if (inst.valid32 == valid32) and (inst.valid64 == valid64) {
            fix(inst)
        }
    }
}

function fix_valid(valid32: string, valid64: string) -> Fixer {
    return function(mutable inst: &Instruction) {
        inst.valid32 = valid32
        inst.valid64 = valid64
    }
}

function fix_opcode(opcode: string) -> Fixer {
    return function(mutable inst: &Instruction) {
        inst.opcode = opcode
    }
}

function cleanup(mutable insts: [&Instruction]) -> [&Instruction] {
    let mutable have_op: {string: boolean} = nil
    if only_some_pages {
        have_op = ({string: boolean})::new()
    }
    let mutable saw_jz = ({string: boolean})::new()
    let mutable out = insts[..<0]
    for (seq, inst) in insts {
        inst.seq = seq
        if strings::has_prefix(inst.syntax, "JZ rel") {
            if saw_jz[inst.syntax] {
                continue
            }
            saw_jz[inst.syntax] = true
        }
        out = out.appending(inst)
        let surprises = ([string]) { " m64", " m128" }
        for s in surprises {
            if strings::has_suffix(inst.syntax, s) and strings::has_suffix(inst.opcode, s) {
                inst.opcode = strings::trim_suffix(inst.opcode, s)
            }
        }
        let (mutable op, mutable args) = split_syntax(inst.syntax)
        op = strings::trim_right(op, "*")
        inst.syntax = join_syntax(op, args)
        {
            let (mutable enc, ok) = encodings[inst.syntax]
            if ok {
                inst.args = enc
            }
        }
        if (args.length() == (inst.args.length() + 1)) and (args[args.length() - 1] == "imm8") {
            let mutable fixed = ([string])::with_length(args.length())
            fixed.copy_from(inst.args)
            fixed[args.length() - 1] = "imm8"
            inst.args = fixed
        } else if (args.length() == 0) and (inst.args.length() == 1) and (inst.args[0] == "NA") {
            inst.args = ([string])::with_length(0)
        } else if args.length() != inst.args.length() {
            fmt::fprintf(os::stderr, "p.%d: %s has %d args but %d encoding details:\n\t%s\n", inst.page, inst.syntax, args.length(), inst.args.length(), strings::join(inst.args, "; "))
            inst.syntax = join_syntax(op, args)
            continue
        }
        let mutable action: [string] = nil
        for (i, arg) in args {
            arg = strings::trim_space(arg)
            arg = strings::trim_right(arg, "*")
            if ((arg == "reg") or strings::has_prefix(arg, "reg/")) and contains_all(inst.desc, "upper bits", "r64", "zero") {
                arg = "r32" + strings::trim_prefix(arg, "reg")
            }
            let mutable enc_1 = inst.args[i]
            enc_1 = strings::trim_space(enc_1)
            when {
                strings::has_suffix(enc_1, " (r))") => {
                    enc_1 = strings::trim_suffix(enc_1, ")")
                }
                strings::has_suffix(enc_1, " (R)") => {
                    enc_1 = strings::trim_suffix(enc_1, " (R)") + " (r)"
                }
                strings::has_suffix(enc_1, " (W)") => {
                    enc_1 = strings::trim_suffix(enc_1, " (W)") + " (w)"
                }
                strings::has_suffix(enc_1, " (r,w)") => {
                    enc_1 = strings::trim_suffix(enc_1, " (r,w)") + " (r, w)"
                }
                (enc_1 == "Imm8") => {
                    enc_1 = "imm8"
                }
                (enc_1 == "imm8/26/32") => {
                    enc_1 = "imm8/16/32"
                }
                (enc_1 == "BaseReg (R): VSIB:base, VectorReg(R): VSIB:index") => {
                    enc_1 = "vsib (r)"
                }
            }
            inst.args[i] = enc_1
            when {
                strings::has_suffix(enc_1, " (r)") => {
                    action = action.appending("r")
                    enc_1 = strings::trim_suffix(enc_1, " (r)")
                }
                strings::has_suffix(enc_1, " (w)") => {
                    action = action.appending("w")
                    enc_1 = strings::trim_suffix(enc_1, " (w)")
                }
                strings::has_suffix(enc_1, " (r, w)") => {
                    action = action.appending("rw")
                    enc_1 = strings::trim_suffix(enc_1, " (r, w)")
                }
                strings::has_prefix(enc_1, "imm") | (enc_1 == "Offset") | (enc_1 == "iw") | (arg == "1") | (arg == "0") | (arg == "3") => {
                    action = action.appending("r")
                }
                (i < op_action[op].length()) => {
                    action = action.appending(op_action[op][i])
                }
                _ => {
                    fmt::fprintf(os::stderr, "p.%d: %s has encoding %s for %s but no r/w annotations\n", inst.page, inst.syntax, enc_1, arg)
                    action = action.appending("?")
                }
            }
            if (arg == "mem") and (op == "LDDQU") {
                arg = "m128"
            }
            if (arg == "reg") and (op == "LAR") {
                arg = "r32"
            }
            {
                let actual = encode_replace[([string; 2]) { arg, enc_1 }]
                if actual != "" {
                    arg = actual
                }
            }
            if ((arg == "r8") or (arg == "r16") or (arg == "r32") or (arg == "r64")) and (enc_1 == "ModRM:r/m") {
                add_tag(inst, "modrm_regonly")
                arg = "rmr" + arg[1..]
            }
            if ((arg == "xmm2") or (arg == "ymm2")) and (enc_1 == "ModRM:r/m") {
                add_tag(inst, "modrm_regonly")
            }
            if ((arg == "m8") or (arg == "m16") or (arg == "m32") or (arg == "m64") or (arg == "m128") or (arg == "m256")) and (enc_1 == "ModRM:r/m") {
                add_tag(inst, "modrm_memonly")
            }
            if (arg == "r64") and ((inst.syntax == "MOV r64, CR8") or (inst.syntax == "MOV CR8, r64")) {
                arg = "rmr64"
                add_tag(inst, "modrm_regonly")
            }
            if arg == "CR8" {
                enc_1 = ""
            }
            if not encode_ok[([string; 2]) { arg, enc_1 }] {
                fmt::fprintf(os::stderr, "p.%d: %s has invalid encoding %s for %s\n\t{%q, %q}: true,\n", inst.page, inst.syntax, enc_1, arg, arg, enc_1)
            }
            args[i] = arg
            if strings::has_prefix(enc_1, "ModRM") and not strings::contains(inst.opcode, " /") and (op != "CALL") {
                inst.opcode += " /r"
            }
            if strings::has_prefix(enc_1, "ModRM:reg") and not strings::contains(inst.opcode, "/r") {
                fmt::fprintf(os::stderr, "p.%d: %s has invalid encoding %s: no reg field in %s\n", inst.page, inst.syntax, arg, inst.opcode)
            }
            if (enc_1 == "Offset") and (arg == "rel16") and not strings::contains(inst.opcode, " cw") {
                inst.opcode += " cw"
            }
            if (enc_1 == "Offset") and (arg == "rel32") and not strings::contains(inst.opcode, " cd") {
                inst.opcode += " cd"
            }
            if (enc_1 == "Moffs") and not strings::contains(inst.opcode, "cm") {
                inst.opcode += " cm"
            }
            inst.action = strings::join(action, ",")
        }
        inst.syntax = join_syntax(op, args)
        if (op == "XCHG") and not strings::has_prefix(args[0], "r/") and not strings::has_suffix(args[0], "op") {
            inst.opcode = "XX " + inst.opcode
        }
        if strings::contains(inst.opcode, "REX") and (inst.valid32 == "V") {
            inst.valid32 = "N.E."
        }
        if inst.valid32 == "V" {
            when {
                contains_all(inst.compat, "not supported", "earlier than the Intel486") => {
                    inst.cpuid = "486"
                }
                contains_all(inst.compat, "not supported", "earlier than the Pentium") | contains_all(inst.compat, "were introduced", "with the Pentium") => {
                    inst.cpuid = "Pentium"
                }
                contains_all(inst.compat, "were introduced", "in the Pentium II") => {
                    inst.cpuid = "PentiumII"
                }
                contains_all(inst.compat, "were introduced", "in the P6 family") | contains_all(inst.compat, "were introduced in P6 family") => {
                    add_tag(inst, "P6")
                }
            }
        }
        if only_some_pages {
            let (mutable op_1, _) = split_syntax(inst.syntax)
            have_op[op_1] = true
        }
    }
    insts = out
    sort::sort((insts as ByOpcode))
    let mutable last: &Instruction = nil
    for inst_1 in insts {
        if last != nil {
            let (f1, _) = split_opcode(last.opcode)
            let (f2, _) = split_opcode(inst_1.opcode)
            if f1 == f2 {
                if is16vs32pair(last, inst_1) {
                    add_tag(last, "operand16")
                    add_tag(inst_1, "operand32")
                    continue
                }
                if is16vs32pair(inst_1, last) {
                    add_tag(last, "operand32")
                    add_tag(inst_1, "operand16")
                    last = inst_1
                    continue
                }
            }
        }
        last = inst_1
    }
    let mutable seen = ({string: &Instruction})::new()
    for inst_2 in insts {
        if strings::has_prefix(inst_2.opcode, "9B ") {
            add_tag(inst_2, "pseudo")
            continue
        }
        if (inst_2.opcode == "F0") or (inst_2.opcode == "F2") or (inst_2.opcode == "F3") {
            add_tag(inst_2, "pseudo")
            continue
        }
        if strings::has_prefix(inst_2.syntax, "REP ") or strings::has_prefix(inst_2.syntax, "REPE ") or strings::has_prefix(inst_2.syntax, "REPNE ") {
            add_tag(inst_2, "pseudo")
            continue
        }
        if strings::has_prefix(inst_2.syntax, "SAL ") {
            add_tag(inst_2, "pseudo")
            continue
        }
        {
            let mutable old = seen[inst_2.opcode]
            if old != nil {
                if cond_less(old.syntax, inst_2.syntax) {
                    add_tag(inst_2, "pseudo")
                    continue
                }
                if xchg_less(inst_2.syntax, old.syntax) {
                    old.tags = old.tags.appending("pseudo")
                    seen[inst_2.opcode] = inst_2
                    continue
                }
            }
        }
        seen[inst_2.opcode] = inst_2
        if (last != nil) and can_generate(last.opcode, inst_2.opcode) {
            add_tag(inst_2, "pseudo")
            continue
        }
        last = inst_2
    }
    for inst_3 in insts {
        if strings::contains(inst_3.opcode, "REX ") {
            {
                let mutable old_1 = seen[strings::replace(inst_3.opcode, "REX ", "", 1)]
                if (old_1 != nil) and (old_1.syntax == inst_3.syntax) {
                    add_tag(inst_3, "pseudo64")
                    continue
                } else if (old_1 != nil) and has_tag(old_1, "pseudo") {
                    add_tag(inst_3, "pseudo")
                    continue
                }
            }
        }
        if strings::contains(inst_3.opcode, "REX.W ") {
            {
                let mutable old_2 = seen[strings::replace(inst_3.opcode, "REX.W ", "", -1)]
                if (old_2 != nil) and (old_2.syntax == inst_3.syntax) {
                    add_tag(old_2, "ignoreREXW")
                    add_tag(inst_3, "pseudo")
                    continue
                } else if (old_2 != nil) and has_tag(old_2, "pseudo") {
                    add_tag(inst_3, "pseudo")
                    continue
                } else if (old_2 != nil) and not has_tag(old_2, "operand16") and not has_tag(old_2, "operand32") {
                    add_tag(old_2, "operand16")
                    add_tag(old_2, "operand32")
                    continue
                }
            }
        }
    }
    for inst_4 in insts {
        if strings::has_prefix(inst_4.opcode, "XX ") {
            inst_4.opcode = strings::trim_prefix(inst_4.opcode, "XX ")
            add_tag(inst_4, "pseudo")
            remove_tag(inst_4, "pseudo64")
        }
    }
    for inst_5 in insts {
        for fix in fixup[([string; 2]) { inst_5.syntax, inst_5.opcode }] {
            fix(inst_5)
        }
        sort::strings(inst_5.tags)
    }
    sort::sort((insts as BySeq))
    if only_some_pages {
        for inst_6 in extra_insts {
            let (mutable op_2, _) = split_syntax(inst_6.syntax)
            if have_op[op_2] {
                insts = insts.appending(inst_6)
            }
        }
    } else {
        insts = insts.extend(extra_insts)
    }
    return insts
}

function has_tag(inst: &Instruction, tag: string) -> boolean {
    for t in inst.tags {
        if t == tag {
            return true
        }
    }
    return false
}

function remove_tag(mutable inst: &Instruction, tag: string) {
    if not has_tag(inst, tag) {
        return
    }
    let mutable out = inst.tags[..<0]
    for t in inst.tags {
        if t != tag {
            out = out.appending(t)
        }
    }
    inst.tags = out
}

function add_tag(mutable inst: &Instruction, tag: string) {
    if not has_tag(inst, tag) {
        inst.tags = inst.tags.appending(tag)
    }
}

type ByOpcode = [&Instruction]

export function (x: ByOpcode).len() -> integer {
    return x.length()
}

export function (mutable x: ByOpcode).swap(i: integer, j: integer) {
    (x[i], x[j]) = (x[j], x[i])
}

export function (x: ByOpcode).less(i: integer, j: integer) -> boolean {
    if x[i].opcode != x[j].opcode {
        return opcode_less(x[i].opcode, x[j].opcode)
    }
    if cond_less(x[i].syntax, x[j].syntax) {
        return true
    }
    if cond_less(x[j].syntax, x[i].syntax) {
        return false
    }
    if x[i].syntax != x[j].syntax {
        return x[i].syntax < x[j].syntax
    }
    return x[i].seq < x[j].seq
}

type BySeq = [&Instruction]

export function (x: BySeq).len() -> integer {
    return x.length()
}

export function (mutable x: BySeq).swap(i: integer, j: integer) {
    (x[i], x[j]) = (x[j], x[i])
}

export function (x: BySeq).less(i: integer, j: integer) -> boolean {
    return x[i].seq < x[j].seq
}

type BySyntax = [&Instruction]

export function (x: BySyntax).len() -> integer {
    return x.length()
}

export function (mutable x: BySyntax).swap(i: integer, j: integer) {
    (x[i], x[j]) = (x[j], x[i])
}

export function (x: BySyntax).less(i: integer, j: integer) -> boolean {
    if x[i].syntax != x[j].syntax {
        return x[i].syntax < x[j].syntax
    }
    return x[i].opcode < x[j].opcode
}

// condLess reports whether the conditional instruction syntax
// x should be considered less than y.
// We sort condition codes we prefer ahead of condition codes we don't,
// so that the latter are recorded as the pseudo-operations.
function cond_less(mutable x: string, mutable y: string) -> boolean {
    (x, _) = split_syntax(x)
    (y, _) = split_syntax(y)
    for pref in cond_prefs {
        if strings::has_suffix(x, pref[0]) and strings::has_suffix(y, pref[1]) and (strings::trim_suffix(x, pref[0]) == strings::trim_suffix(y, pref[1])) {
            return true
        }
    }
    return false
}

// xchgLess reports whether the xchg instruction x should be considered less than y.
function xchg_less(x: string, y: string) -> boolean {
    return strings::has_prefix(x, "XCHG ") and (x > y)
}

// opcodeLess reports whether opcode string x should be considered less than y.
// We sort wildcard fields like "ib" before literal bytes like "0A".
function opcode_less(x: string, y: string) -> boolean {
    {
        let mutable i = 0
        while (i < x.length()) or (i < y.length()) {
            if i >= x.length() {
                return true
            }
            if i >= y.length() {
                return false
            }
            if x[i] != y[i] {
                if (x[i] == 'w') and (y[i] == 'd') {
                    return true
                }
                if (x[i] == 'd') and (y[i] == 'w') {
                    return false
                }
                return (x[i] - 'a') < (y[i] - 'a')
            }
            i += 1
        }
    }
    return false
}

// splitOpcode splits an opcode into its fixed and variable portions.
// For example "05 iw" splits into "05" and "iw".
function split_opcode(x: string) -> (string, string) {
    let mutable i = 0
    while i < x.length() {
        let c = x[i]
        if (('0' <= c) and (c <= '9')) or (('A' <= c) and (c <= 'Z')) or (c == ' ') or (c == '.') or (c == '+') {
            i += 1
            continue
        }
        if ((i + 2) <= x.length()) and (c == '/') {
            i += 2
            continue
        }
        break
    }
    return (strings::trim_space(x[..<i]), x[i..])
}

// canGenerate reports whether opcode string x can generate opcode string y.
// For example "D5 ib" can generate "D5 0A".
// Any string x is not considered to generate itself.
function can_generate(x: string, y: string) -> boolean {
    let mutable i = 0
    while (i < x.length()) and (i < y.length()) and (x[i] == y[i]) {
        i += 1
    }
    if (i == x.length()) or (i == y.length()) {
        return false
    }
    when x[i..] is {
        "ib" => {
            return (y[i..].length() == 2) and all_hex(y[i..])
        }
        "0+i" => {
            return (y[i..].length() == 1) and ('0' <= y[i]) and (y[i] <= '7')
        }
        "8+i" => {
            return (y[i..].length() == 1) and ((y[i] == '8') or (y[i] == '9') or (('A' <= y[i]) and (y[i] <= 'F')))
        }
    }
    return false
}

// allHex reports whether s is entirely hex digits.
function all_hex(s: string) -> boolean {
    for c in s {
        if (('0' <= c) and (c <= '9')) or (('A' <= c) and (c <= 'F')) {
            continue
        }
        return false
    }
    return true
}

// is16vs32pair reports whether x and y are the 16- and 32-bit variants of the same instruction,
// based on analysis of the mnemonic syntax.
function is16vs32pair(x: &Instruction, y: &Instruction) -> boolean {
    return (conv16.replace(x.syntax) == y.syntax) or (strings::replace(x.syntax, "r16, r/", "r32, r32/", -1) == y.syntax) or (strings::replace(x.syntax, "r16", "r32", 1) == y.syntax)
}

function contains_all(mutable x: string, targ: [string]...) -> boolean {
    for y in targ {
        let i = strings::index(x, y)
        if i < 0 {
            return false
        }
        x = x[i + y.length()..]
    }
    return true
}
