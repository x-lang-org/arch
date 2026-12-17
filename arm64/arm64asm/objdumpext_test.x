// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Copied and simplified from ../../arm/armasm/objdumpext_test.go.

module arm64asm

import bytes
import debug.elf
import encoding.binary
import fmt
import io
import log
import os
import os.exec
import runtime
import strconv
import strings
import testing

let mutable objdump_path = "/usr/bin/objdump"

// objdumpFlags are extra arguments for objdump, for tests that need them.
let mutable objdump_flags: [string]

function init() {
    if runtime::GOOS == "openbsd" {
        objdump_path = "/usr/bin/llvm-objdump"
    }
}

function test_objdump_arm64_1(t: &testing::T, generate: (([byte]) -> unit) -> unit) {
    test_objdump_arch(t, generate, MODE_ARM64)
}

function test_objdump_arch(t: &testing::T, generate: (([byte]) -> unit) -> unit, arch: Mode) {
    check_objdump_aarch64(t)
    test_ext_dis(t, "gnu", arch, objdump, generate, allowed_mismatch_objdump)
    test_ext_dis(t, "plan9", arch, objdump, generate, allowed_mismatch_objdump)
}

function check_objdump_aarch64(t: &testing::T) {
    let (out, err) = exec::command(objdump_path, "-i").output()
    if err != nil {
        t.skipf("cannot run objdump: %v\n%s", err, out)
    }
    if not strings::contains((out as string), "aarch64") {
        t.skip("objdump does not have aarch64 support")
    }
}

function objdump(mutable ext: &ExtDis) -> Error {
    if ext.arch == MODE_ARM64 {
        {
            let err = write_elf64(ext.file, ext.size)
            if err != nil {
                return err
            }
        }
    } else {
        panic("unknown arch")
    }
    let (b, err_1) = ext.run(([string]) { objdump_path, "-d", "-z" }.extend(objdump_flags).appending(ext.file.name())...)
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
            {
                let m = pcrelprfmim.find_string_submatch(text)
                if m != nil {
                    let (targ, _) = strconv::parse_uint(m[2], 16, 64)
                    text = fmt::sprintf("%s .%+#x", m[1], ((targ - (addr as uint64)) as uint64))
                }
            }
            {
                let m_1 = pcrelprfm.find_string_submatch(text)
                if m_1 != nil {
                    let (targ_1, _) = strconv::parse_uint(m_1[2], 16, 64)
                    text = fmt::sprintf("%s .%+#x", m_1[1], ((targ_1 - (addr as uint64)) as uint64))
                }
            }
            {
                let m_2 = pcrelim.find_string_submatch(text)
                if m_2 != nil {
                    let (targ_2, _) = strconv::parse_uint(m_2[2], 16, 64)
                    text = fmt::sprintf("%s .%+#x", m_2[1], ((targ_2 - (addr as uint64)) as uint64))
                }
            }
            {
                let m_3 = pcrelimzr.find_string_submatch(text)
                if m_3 != nil {
                    let (targ_3, _) = strconv::parse_uint(m_3[2], 16, 64)
                    text = fmt::sprintf("%s .%+#x", m_3[1], ((targ_3 - (addr as uint64)) as uint64))
                }
            }
            {
                let m_4 = pcrelr.find_string_submatch(text)
                if m_4 != nil {
                    let (targ_4, _) = strconv::parse_uint(m_4[2], 16, 64)
                    if strings::contains(m_4[1], "adrp") {
                        text = fmt::sprintf("%s .%+#x", m_4[1], ((targ_4 - ((addr & 0xfffff000) as uint64)) as uint64))
                    } else {
                        text = fmt::sprintf("%s .%+#x", m_4[1], ((targ_4 - (addr as uint64)) as uint64))
                    }
                }
            }
            {
                let m_5 = pcrelrzr.find_string_submatch(text)
                if m_5 != nil {
                    let (targ_5, _) = strconv::parse_uint(m_5[2], 16, 64)
                    if strings::contains(m_5[1], "adrp") {
                        text = fmt::sprintf("%s .%+#x", m_5[1], ((targ_5 - ((addr & 0xfffff000) as uint64)) as uint64))
                    } else {
                        text = fmt::sprintf("%s .%+#x", m_5[1], ((targ_5 - (addr as uint64)) as uint64))
                    }
                }
            }
            {
                let m_6 = pcrel.find_string_submatch(text)
                if m_6 != nil {
                    let (targ_6, _) = strconv::parse_uint(m_6[2], 16, 64)
                    text = fmt::sprintf("%s .%+#x", m_6[1], ((targ_6 - (addr as uint64)) as uint64))
                }
            }
            if strings::has_prefix(text, "mov") and strings::contains(text, "//") {
                let s = strings::split(text, " //")
                text = s[0]
            }
            text = strings::replace(text, "#0.0", "#0", -1)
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
    let mutable i = index(line, ":\t")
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
        let mutable i_1 = bytes::index_byte(line, ';')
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

function parse_continuation(mutable line: [byte], mutable enc: [byte]) -> [byte] {
    let i = index(line, ":\t")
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
    hdr = elf::Header64 { ident: ([byte; 16]) { 0x7F, 'E', 'L', 'F', 2, data, 1 }, type: 2, machine: (elf::EM_AARCH64 as uint16), version: 1, entry: START, phoff: (off1 as uint64), shoff: (off2 as uint64), flags: 0x05000002, ehsize: (off1 as uint16), phentsize: ((off2 - off1) as uint16), phnum: 1, shentsize: ((off3 - off2) as uint16), shnum: 3, shstrndx: 2 }
    binary::write(&buf, binary::little_endian, &hdr)
    prog = elf::Prog64 { type: 1, off: START, vaddr: START, paddr: START, filesz: (size as uint64), memsz: (size as uint64), flags: 5, align: START }
    binary::write(&buf, binary::little_endian, &prog)
    binary::write(&buf, binary::little_endian, &sect)
    sect = elf::Section64 { name: 1, type: (elf::SHT_PROGBITS as uint32), addr: START, off: START, size: (size as uint64), flags: ((elf::SHF_ALLOC | elf::SHF_EXECINSTR) as uint64), addralign: 4 }
    binary::write(&buf, binary::little_endian, &sect)
    sect = elf::Section64 { name: ("\x00.text\x00".length() as uint32), type: (elf::SHT_STRTAB as uint32), addr: 0, off: ((off2 + ((off3 - off2) * 3)) as uint64), size: ("\x00.text\x00.shstrtab\x00".length() as uint64), addralign: 1 }
    binary::write(&buf, binary::little_endian, &sect)
    buf.write_string("\x00.text\x00.shstrtab\x00")
    f.write(buf.bytes())
    return nil
}
