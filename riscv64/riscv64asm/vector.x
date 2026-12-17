// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module riscv64asm

function implicit_mask(inst_op: Op) -> boolean {
    when inst_op is {
        VADC_VIM | VADC_VVM | VADC_VXM | VFMERGE_VFM | VMADC_VIM | VMADC_VVM | VMADC_VXM | VMERGE_VIM | VMERGE_VVM | VMERGE_VXM | VMSBC_VVM | VMSBC_VXM | VSBC_VVM | VSBC_VXM => {
            return true
        }
        _ => {
            return false
        }
    }
}

function ima_or_fma(inst_op: Op) -> boolean {
    when inst_op is {
        VFMACC_VF | VFMACC_VV | VFMADD_VF | VFMADD_VV | VFMSAC_VF | VFMSAC_VV | VFMSUB_VF | VFMSUB_VV | VFNMACC_VF | VFNMACC_VV | VFNMADD_VF | VFNMADD_VV | VFNMSAC_VF | VFNMSAC_VV | VFNMSUB_VF | VFNMSUB_VV | VFWMACC_VF | VFWMACC_VV | VFWMSAC_VF | VFWMSAC_VV | VFWNMACC_VF | VFWNMACC_VV | VFWNMSAC_VF | VFWNMSAC_VV | VMACC_VV | VMACC_VX | VMADD_VV | VMADD_VX | VNMSAC_VV | VNMSAC_VX | VNMSUB_VV | VNMSUB_VX | VWMACCSU_VV | VWMACCSU_VX | VWMACCUS_VX | VWMACCU_VV | VWMACCU_VX | VWMACC_VV | VWMACC_VX => {
            return true
        }
        _ => {
            return false
        }
    }
}

function pseudo_rvv_load(inst_op: Op) -> string {
    when inst_op is {
        VL1_RE8_V => {
            return "VL1R.V"
        }
        VL2_RE8_V => {
            return "VL2R.V"
        }
        VL4_RE8_V => {
            return "VL4R.V"
        }
        VL8_RE8_V => {
            return "VL8R.V"
        }
    }
    return ""
}

function pseudo_rvv_arith(inst_op: Op, raw_args: [Arg], mutable args: [string]) -> (string, [string]) {
    let mutable op: string = ""
    when inst_op is {
        VRSUB_VX => {
            {
                let (v, ok) = try_as<Reg>(raw_args[1])
                if ok and (v == X0) {
                    op = "VNEG.V"
                    args = args[..<1].extend(args[2..])
                }
            }
        }
        VWADD_VX => {
            {
                let (v_1, ok_1) = try_as<Reg>(raw_args[1])
                if ok_1 and (v_1 == X0) {
                    op = "VWCVT.X.X.V"
                    args = args[..<1].extend(args[2..])
                }
            }
        }
        VWADDU_VX => {
            {
                let (v_2, ok_2) = try_as<Reg>(raw_args[1])
                if ok_2 and (v_2 == X0) {
                    op = "VWCVTU.X.X.V"
                    args = args[..<1].extend(args[2..])
                }
            }
        }
        VXOR_VI => {
            {
                let (v_3, ok_3) = try_as<Simm>(raw_args[1])
                if ok_3 and (v_3.imm == -1) {
                    op = "VNOT.V"
                    args = args[..<1].extend(args[2..])
                }
            }
        }
        VNSRL_WX => {
            {
                let (v_4, ok_4) = try_as<Reg>(raw_args[1])
                if ok_4 and (v_4 == X0) {
                    op = "VNCVT.X.X.W"
                    args = args[..<1].extend(args[2..])
                }
            }
        }
        VFSGNJN_VV => {
            let (vs2, ok1) = try_as<Reg>(raw_args[0])
            let (vs1, ok2) = try_as<Reg>(raw_args[1])
            if ok1 and ok2 and (vs1 == vs2) {
                op = "VFNEG.V"
                args = args[1..]
            }
        }
        VFSGNJX_VV => {
            let (vs2_1, ok1_1) = try_as<Reg>(raw_args[0])
            let (vs1_1, ok2_1) = try_as<Reg>(raw_args[1])
            if ok1_1 and ok2_1 and (vs1_1 == vs2_1) {
                op = "VFABS.V"
                args = args[1..]
            }
        }
        VMAND_MM => {
            let (vs2_2, ok1_2) = try_as<Reg>(raw_args[0])
            let (vs1_2, ok2_2) = try_as<Reg>(raw_args[1])
            if ok1_2 and ok2_2 and (vs1_2 == vs2_2) {
                op = "VMMV.M"
                args = args[1..]
            }
        }
        VMXOR_MM => {
            let (vs2_3, ok1_3) = try_as<Reg>(raw_args[0])
            let (vs1_3, ok2_3) = try_as<Reg>(raw_args[1])
            let (vd, ok3) = try_as<Reg>(raw_args[2])
            if ok1_3 and ok2_3 and ok3 and (vs1_3 == vs2_3) and (vd == vs1_3) {
                op = "VMCLR.M"
                args = args[2..]
            }
        }
        VMXNOR_MM => {
            let (vs2_4, ok1_4) = try_as<Reg>(raw_args[0])
            let (vs1_4, ok2_4) = try_as<Reg>(raw_args[1])
            let (vd_1, ok3_1) = try_as<Reg>(raw_args[2])
            if ok1_4 and ok2_4 and ok3_1 and (vs1_4 == vs2_4) and (vd_1 == vs1_4) {
                op = "VMSET.M"
                args = args[2..]
            }
        }
        VMNAND_MM => {
            let (vs2_5, ok1_5) = try_as<Reg>(raw_args[0])
            let (vs1_5, ok2_5) = try_as<Reg>(raw_args[1])
            if ok1_5 and ok2_5 and (vs1_5 == vs2_5) {
                op = "VMNOT.M"
                args = args[1..]
            }
        }
    }
    return (op, args)
}
