// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module riscv64asm

import bytes
import debug.elf
import encoding.binary
import fmt
import io
import log
import os
import os.exec
import regexp
import strconv
import strings
import testing

let mutable objdump_path = "riscv64-linux-gnu-objdump"

function test_objdump_riscv64(t: &testing::T, generate: (([byte]) -> unit) -> unit) {
    test_objdump_arch(t, generate)
}

function test_objdump_arch(t: &testing::T, generate: (([byte]) -> unit) -> unit) {
    let version = check_objdump_riscv64(t)
    test_ext_dis(t, "gnu", objdump, generate, function(text: string, inst: &Inst, dec: ExtInst) -> boolean {
        return allowed_mismatch_objdump(text, inst, dec, version)
    })
    test_ext_dis(t, "plan9", objdump, generate, function(text_1: string, inst_1: &Inst, dec_1: ExtInst) -> boolean {
        return allowed_mismatch_objdump(text_1, inst_1, dec_1, version)
    })
}

function check_objdump_riscv64(t: &testing::T) -> string {
    let (mutable objdump_path_1, mutable err) = exec::look_path(objdump_path)
    if err != nil {
        objdump_path_1 = "objdump"
    }
    let (out, _tmp) = exec::command(objdump_path_1, "-i").output()
    err = _tmp
    if err != nil {
        t.skipf("cannot run objdump: %v\n%s", err, out)
    }
    if not strings::contains((out as string), "riscv") {
        t.skip("objdump does not have RISC-V support")
    }
    return parse_objdump_version((out as string))
}

let objdump_version_rx = regexp::must_compile("\\b(\\d+\\.\\d+)")

// parseObjdumpVersion extracts the version number from objdump -i output.
function parse_objdump_version(out: string) -> string {
    let m = objdump_version_rx.find_string_submatch(out)
    if (m != nil) and (m.length() > 1) {
        return m[1]
    }
    return ""
}

function objdump(mutable ext: &ExtDis) -> Error {
    {
        let err = write_elf64(ext.file, ext.size)
        if err != nil {
            return err
        }
    }
    let (b, err_1) = ext.run(objdump_path, "-M numeric", "-d", "-z", ext.file.name())
    if err_1 != nil {
        return err_1
    }
    let mutable nmatch: integer = 0
    let mutable reading: boolean = false
    let mutable next: uint64 = START
    let mutable addr: uint64 = 0
    let mutable encbuf: [byte; 4] = ([byte; 4])::zero()
    let mutable enc: [byte] = nil
    let mutable text: string = ""
    let flush = function() {
        if addr == next {
            if (text == "undefined") and (enc.length() == 4) {
                text = "error: unknown instruction"
                enc = nil
            }
            if enc.length() == 4 {
                (enc[0], enc[3]) = (enc[3], enc[0])
                (enc[1], enc[2]) = (enc[2], enc[1])
            }
            ext.dec.send(ExtInst { addr: addr, enc: encbuf, nenc: enc.length(), text: text })
            encbuf = ([byte; 4])::zero()
            enc = nil
            next += 4
        }
    }
    let textangle = ("<.text>:" as [byte])
    loop {
        let (line, err_2) = b.read_slice('\n')
        if err_2 != nil {
            if err_2 == io::eof {
                break
            }
            return fmt::errorf("reading objdump output: %v", err_2)
        }
        if bytes::contains(line, textangle) {
            reading = true
            continue
        }
        if not reading {
            continue
        }
        if debug {
            os::stdout.write(line)
        }
        {
            let enc1 = parse_continuation(line, encbuf[..<enc.length()])
            if enc1 != nil {
                enc = enc1
                continue
            }
        }
        flush()
        nmatch += 1
        (addr, enc, text) = parse_line(line, encbuf[..<0])
        if addr > next {
            return fmt::errorf("address out of sync expected <= %#x at %q in:\n%s", next, line, line)
        }
    }
    flush()
    if next != (START + (ext.size as uint64)) {
        return fmt::errorf("not enough results found [%d %d]", next, START + ext.size)
    }
    {
        let err_3 = ext.wait()
        if err_3 != nil {
            return fmt::errorf("exec: %v", err_3)
        }
    }
    return nil
}

let undefined = ("undefined" as [byte])
let unpredictable = ("unpredictable" as [byte])
let slashslash = ("//" as [byte])

function parse_line(mutable line: [byte], encstart: [byte]) -> (uint64, [byte], string) {
    let mutable addr: uint64 = 0
    _ = addr
    let mutable enc: [byte] = nil
    _ = enc
    let mutable text: string = ""
    _ = text
    let mutable ok = false
    let oline = line
    let mutable i = bytes::index(line, (":\t" as [byte]))
    if i < 0 {
        log::fatalf("cannot parse disassembly: %q", oline)
    }
    let (x, err) = strconv::parse_uint((bytes::trim_space(line[..<i]) as string), 16, 32)
    if err != nil {
        log::fatalf("cannot parse disassembly: %q", oline)
    }
    addr = (x as uint64)
    line = line[i + 2..]
    i = bytes::index_byte(line, '\t')
    if i < 0 {
        log::fatalf("cannot parse disassembly: %q", oline)
    }
    (enc, ok) = parse_hex(line[..<i], encstart)
    if not ok {
        log::fatalf("cannot parse disassembly: %q", oline)
    }
    line = bytes::trim_space(line[i..])
    if bytes::contains(line, undefined) {
        text = "undefined"
        return (addr, enc, text)
    }
    if false and bytes::contains(line, unpredictable) {
        text = "unpredictable"
        return (addr, enc, text)
    }
    {
        let mutable i_1 = bytes::index_byte(line, '#')
        if i_1 >= 0 {
            line = bytes::trim_space(line[..<i_1])
        }
    }
    {
        let mutable i_2 = bytes::index(line, slashslash)
        if i_2 >= 0 {
            line = bytes::trim_space(line[..<i_2])
        }
    }
    text = (fix_space(line) as string)
    return (addr, enc, text)
}

// fixSpace rewrites runs of spaces, tabs, and newline characters into single spaces in s.
// If s must be rewritten, it is rewritten in place.
function fix_space(mutable s: [byte]) -> [byte] {
    s = bytes::trim_space(s)
    {
        let mutable i = 0
        while i < s.length() {
            if (s[i] == '\t') or (s[i] == '\n') or ((i > 0) and (s[i] == ' ') and (s[i - 1] == ' ')) {
                jump 'fix
            }
            i += 1
        }
    }
    return s
    label 'fix:
    let mutable b = s
    let mutable w = 0
    {
        let mutable i_1 = 0
        while i_1 < s.length() {
            let mutable c = s[i_1]
            if (c == '\t') or (c == '\n') {
                c = ' '
            }
            if (c == ' ') and (w > 0) and (b[w - 1] == ' ') {
                i_1 += 1
                continue
            }
            b[w] = c
            w += 1
            i_1 += 1
        }
    }
    if (w > 0) and (b[w - 1] == ' ') {
        w -= 1
    }
    return b[..<w]
}

function parse_continuation(mutable line: [byte], mutable enc: [byte]) -> [byte] {
    let i = bytes::index(line, (":\t" as [byte]))
    if i < 0 {
        return nil
    }
    line = line[i + 1..]
    (enc, _) = parse_hex(line, enc)
    return enc
}

// writeELF64 writes an ELF64 header to the file, describing a text
// segment that starts at start (0x8000) and extends for size bytes.
function write_elf64(f: &os::File, size: integer) -> Error {
    f.seek(0, io::SEEK_START)
    let mutable hdr: elf::Header64 = elf::Header64 {}
    let mutable prog: elf::Prog64 = elf::Prog64 {}
    let mutable sect: elf::Section64 = elf::Section64 {}
    let buf: bytes::Buffer = bytes::Buffer {}
    binary::write(&buf, binary::little_endian, &hdr)
    let off1 = buf.len()
    binary::write(&buf, binary::little_endian, &prog)
    let off2 = buf.len()
    binary::write(&buf, binary::little_endian, &sect)
    let off3 = buf.len()
    buf.reset()
    let data = (elf::ELFDATA2_LSB as byte)
    hdr = elf::Header64 { ident: ([byte; 16]) { 0x7F, 'E', 'L', 'F', 2, data, 1 }, type: 2, machine: (elf::EM_RISCV as uint16), version: 1, entry: START, phoff: (off1 as uint64), shoff: (off2 as uint64), flags: 0x5, ehsize: (off1 as uint16), phentsize: ((off2 - off1) as uint16), phnum: 1, shentsize: ((off3 - off2) as uint16), shnum: 4, shstrndx: 3 }
    binary::write(&buf, binary::little_endian, &hdr)
    prog = elf::Prog64 { type: 1, off: START, vaddr: START, paddr: START, filesz: (size as uint64), memsz: (size as uint64), flags: 5, align: START }
    binary::write(&buf, binary::little_endian, &prog)
    binary::write(&buf, binary::little_endian, &sect)
    sect = elf::Section64 { name: 1, type: (elf::SHT_PROGBITS as uint32), addr: START, off: START, size: (size as uint64), flags: ((elf::SHF_ALLOC | elf::SHF_EXECINSTR) as uint64), addralign: 4 }
    binary::write(&buf, binary::little_endian, &sect)
    let strtabsize = "\x00.text\x00.riscv.attributes\x00.shstrtab\x00".length()
    let exts = "rv64i2p0_m2p0_a2p0_f2p0_d2p0_q2p0_c2p0_v1p0_" + "zacas1p0_zicbom1p0_zicbop1p0_zicboz1p0_zicond1p0_zmmul1p0_" + "zfh1p0_zfhmin1p0_zba1p0_zbb1p0_zbc1p0_zbs1p0_" + "zvkg1p0_zvkned1p0_zvknha1p0_zvknhb1p0_zvksed1p0_zvksh1p0"
    let b = build_riscv_attributes(exts)
    sect = elf::Section64 { name: ("\x00.text\x00".length() as uint32), type: (0x70000003 as uint32), addr: 0, off: ((off2 + ((off3 - off2) * 4) + strtabsize) as uint64), size: (b.length() as uint64), addralign: 1 }
    binary::write(&buf, binary::little_endian, &sect)
    sect = elf::Section64 { name: ("\x00.text\x00.riscv.attributes\x00".length() as uint32), type: (elf::SHT_STRTAB as uint32), addr: 0, off: ((off2 + ((off3 - off2) * 4)) as uint64), size: (strtabsize as uint64), addralign: 1 }
    binary::write(&buf, binary::little_endian, &sect)
    buf.write_string("\x00.text\x00.riscv.attributes\x00.shstrtab\x00")
    buf.write(b)
    f.write(buf.bytes())
    return nil
}

function build_riscv_attributes(exts: string) -> [byte] {
    let mutable content = ([byte]) { 5 }
    content = content.extend((exts as [byte]))
    content = content.appending(0)
    content = content.appending_all([8, 1, 10, 11])
    let sub = &bytes::Buffer {}
    sub.write_byte(1)
    binary::write(sub, binary::little_endian, ((1 + 4 + content.length()) as uint32))
    sub.write(content)
    let buf = &bytes::Buffer {}
    buf.write_byte('A')
    binary::write(buf, binary::little_endian, ((4 + 6 + sub.len()) as uint32))
    buf.write_string("riscv\x00")
    buf.write(sub.bytes())
    return buf.bytes()
}
