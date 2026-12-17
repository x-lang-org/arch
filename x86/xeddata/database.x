// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module xeddata

import bytes
import errors
import fmt
import io
import io.ioutil
import os
import path.filepath
import regexp
import strings

// Types for XED enum-like constants.
export type OperandSizeMode = integer
// AddressSizeMode describes address size mode (67H prefix).
export type AddressSizeMode = integer
// CPUMode describes availability in certain CPU mode.
export type CPUMode = integer

// Possible operand size modes. XED calls it OSZ.
export const OP_SIZE16: OperandSizeMode = 0
export const OP_SIZE32: OperandSizeMode = 1
export const OP_SIZE64: OperandSizeMode = 2

// Possible address size modes. XED calls it ASZ.
export const ADDR_SIZE16: AddressSizeMode = 0
export const ADDR_SIZE32: AddressSizeMode = 1
export const ADDR_SIZE64: AddressSizeMode = 2

// Possible CPU modes. XED calls it MODE.
export const MODE16: CPUMode = 0
export const MODE32: CPUMode = 1
export const MODE64: CPUMode = 2

let size_strings = ([string; 3]) { "16", "32", "64" }

// sizeString maps size enumeration value to it's string representation.
function size_string(size: integer) -> string {
    if size >= size_strings.length() {
        panic(fmt::sprintf("illegal size value: %d", size))
    }
    return size_strings[size]
}

// String returns osz bit size string. Panics on illegal enumerations.
export function (osz: OperandSizeMode).string() -> string {
    return size_string((osz as integer))
}

// String returns asz bit size string. Panics on illegal enumerations.
export function (asz: AddressSizeMode).string() -> string {
    return size_string((asz as integer))
}

// Database holds information that is required to
// properly handle XED datafiles.
export struct Database {
    widths: {string: &Width},
    states: {string: string},
    xtypes: {string: &Xtype},
    extra_widths: {string: string},
}

// width is a "all-widths.txt" record.
struct Width {
    xtype: string,
    sizes: [string; 3],
}

// xtype is a "all-element-type.txt" record.
struct Xtype {
    name: string,
    base_type: string,
    size: string,
}

// NewDatabase returns Database that loads everything
// it can find in xedPath.
// Missing lookup file is not an error, but error during
// parsing of found file is.
//
// Lookup:
//
//	"$xedPath/all-state.txt" => db.LoadStates()
//	"$xedPath/all-widths.txt" => db.LoadWidths()
//	"$xedPath/all-element-types.txt" => db.LoadXtypes()
//
// $xedPath is the interpolated value of function argument.
//
// The call NewDatabase("") is valid and returns empty database.
// Load methods can be used to read lookup files one-by-one.
export function new_database(xed_path: string) -> (&Database, Error) {
    let mutable db: Database = Database {}
    let (stat, mutable err) = os::stat(xed_path)
    if err != nil {
        return (nil, err)
    }
    if not stat.is_dir() {
        return (nil, errors::new("xedPath is not directory"))
    }
    let (states, _tmp) = os::open(filepath::join(xed_path, "all-state.txt"))
    err = _tmp
    if err == nil {
        err = db.load_states(states)
        if err != nil {
            return (&db, err)
        }
    }
    let (widths, _tmp_1) = os::open(filepath::join(xed_path, "all-widths.txt"))
    err = _tmp_1
    if err == nil {
        err = db.load_widths(widths)
        if err != nil {
            return (&db, err)
        }
    }
    let (extra_widths, _tmp_2) = os::open(filepath::join(xed_path, "all-extra-widths.txt"))
    err = _tmp_2
    if err == nil {
        (db.extra_widths, err) = parse_extra_widths(extra_widths)
        if err != nil {
            return (&db, err)
        }
    }
    let (xtypes, _tmp_3) = os::open(filepath::join(xed_path, "all-element-types.txt"))
    err = _tmp_3
    if err == nil {
        err = db.load_xtypes(xtypes)
        if err != nil {
            return (&db, err)
        }
    }
    return (&db, nil)
}

// LoadWidths reads XED widths definitions from r and updates db.
// "widths" are 16/32/64 bit mode type sizes.
// See "$XED/obj/dgen/all-widths.txt".
export function (mutable db: &Database).load_widths(r: io::Reader) -> Error {
    let mutable err: Error = nil
    (db.widths, err) = parse_widths(r)
    return err
}

// LoadStates reads XED states definitions from r and updates db.
// "states" are simple macro substitutions without parameters.
// See "$XED/obj/dgen/all-state.txt".
export function (mutable db: &Database).load_states(r: io::Reader) -> Error {
    let mutable err: Error = nil
    (db.states, err) = parse_states(r)
    return err
}

// LoadXtypes reads XED xtypes definitions from r and updates db.
// "xtypes" are low-level XED type names.
// See "$XED/obj/dgen/all-element-types.txt".
// See "$XED/obj/dgen/all-element-type-base.txt".
export function (mutable db: &Database).load_xtypes(r: io::Reader) -> Error {
    let mutable err: Error = nil
    (db.xtypes, err) = parse_xtypes(r)
    return err
}

// WidthSize translates width string to size string using desired
// SizeMode m. For some widths output is the same for any valid value of m.
//
// The size string may be a decimal number of bytes, like "8". It may of the
// form "%dbits" to indicate a bit width. Or in some cases it's "0" for
// "unusual" registers.
export function (db: &Database).width_size(width: string, m: OperandSizeMode) -> string {
    let info = db.widths[width]
    if info == nil {
        return ""
    }
    return info.sizes[m]
}

function parse_widths(r: io::Reader) -> ({string: &Width}, Error) {
    let (data, err) = ioutil::read_all(r)
    if err != nil {
        return (nil, fmt::errorf("parse widths: %v", err))
    }
    let re_line = regexp::must_compile("(^\\s*\\w+\\s+\\w+\\s+\\w+\\s+\\w+\\s+\\w+)|(^\\s*\\w+\\s+\\w+\\s+\\w+)")
    let mutable widths = ({string: &Width})::new()
    for l in bytes::split(data, ("\n" as [byte])) {
        let mutable name: string = ""
        let mutable xtype: string = ""
        let mutable size16: string = ""
        let mutable size32: string = ""
        let mutable size64: string = ""
        {
            let m = re_line.find_submatch(l)
            if m != nil {
                let mutable f: [[byte]] = nil
                if m[1] != nil {
                    f = bytes::fields(m[1])
                } else {
                    f = bytes::fields(m[2])
                }
                name = (f[0] as string)
                xtype = (f[1] as string)
                if f.length() > 3 {
                    size16 = (f[2] as string)
                    size32 = (f[3] as string)
                    size64 = (f[4] as string)
                } else {
                    size16 = (f[2] as string)
                    size32 = size16
                    size64 = size16
                }
            }
        }
        if name != "" {
            widths[name] = &Width { xtype: xtype, sizes: ([string; 3]) { size16, size32, size64 } }
        }
    }
    return (widths, nil)
}

function parse_extra_widths(r: io::Reader) -> ({string: string}, Error) {
    let mutable extra_widths = ({string: string})::new()
    for (line, err) in read_lines(r) {
        if err != nil {
            return (nil, err)
        }
        let f = bytes::fields(line.data)
        if f.length() != 3 {
            return (nil, fmt::errorf("want 3 fields, got %d", f.length()))
        }
        when (f[0] as string) is {
            _ => {
                return (nil, fmt::errorf("unknown extra width type %s", f[0]))
            }
            "imm_const" => {
                extra_widths[(f[1] as string)] = (f[2] as string)
            }
            "reg" => {
                extra_widths["XED_REG_" + (f[1] as string)] = (f[2] as string)
            }
            "nt" => {
                extra_widths[(f[1] as string) + "()"] = (f[2] as string)
            }
        }
    }
    return (extra_widths, nil)
}

function parse_states(r: io::Reader) -> ({string: string}, Error) {
    let (data, err) = ioutil::read_all(r)
    if err != nil {
        return (nil, fmt::errorf("parse states: %v", err))
    }
    let line_re = regexp::must_compile("^\\s*(\\w+)\\s+([^#]+)")
    let mutable states = ({string: string})::new()
    for l in strings::split((data as string), "\n") {
        {
            let m = line_re.find_string_submatch(l)
            if m != nil {
                let (name, replacements) = (m[1], m[2])
                states[name] = strings::trim_space(replacements)
            }
        }
    }
    return (states, nil)
}

function parse_xtypes(r: io::Reader) -> ({string: &Xtype}, Error) {
    let (data, err) = ioutil::read_all(r)
    if err != nil {
        return (nil, fmt::errorf("parse xtypes: %v", err))
    }
    let line_re = regexp::must_compile("^\\s*(\\w+)\\s+(\\w+)\\s*(\\d+)")
    let mutable xtypes = ({string: &Xtype})::new()
    for l in strings::split((data as string), "\n") {
        {
            let m = line_re.find_string_submatch(l)
            if m != nil {
                let (name, base_type, size) = (m[1], m[2], m[3])
                xtypes[name] = &Xtype { name: name, base_type: base_type, size: size }
            }
        }
    }
    return (xtypes, nil)
}
