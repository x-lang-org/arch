// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module x86asm

import bytes
import debug.elf
import encoding.binary
import fmt
import io
import log
import os
import strconv
import strings
import testing

// Apologies for the proprietary path, but we need objdump 2.24 + some committed patches that will land in 2.25.
const OBJDUMP_PATH = "/Users/rsc/bin/objdump2"

function test_objdump32(t: &testing::T, generate: (([byte]) -> unit) -> unit) {
    test_objdump_arch(t, generate, 32)
}

function test_objdump64(t: &testing::T, generate: (([byte]) -> unit) -> unit) {
    test_objdump_arch(t, generate, 64)
}

function test_objdump_arch(t: &testing::T, generate: (([byte]) -> unit) -> unit, arch: integer) {
    if testing::short() {
        t.skip("skipping objdump test in short mode")
    }
    {
        let (_, err) = os::stat(OBJDUMP_PATH)
        if err != nil {
            t.skip(err)
        }
    }
    test_ext_dis(t, "gnu", arch, objdump, generate, allowed_mismatch_objdump)
}

function objdump(mutable ext: &ExtDis) -> Error {
    if ext.arch == 32 {
        {
            let err = write_elf32(ext.file, ext.size)
            if err != nil {
                return err
            }
        }
    } else {
        {
            let err_1 = write_elf64(ext.file, ext.size)
            if err_1 != nil {
                return err_1
            }
        }
    }
    let (b, err_2) = ext.run(OBJDUMP_PATH, "-d", "-z", ext.file.name())
    if err_2 != nil {
        return err_2
    }
    let mutable nmatch: integer = 0
    let mutable reading: boolean = false
    let mutable next: uint32 = START
    let mutable addr: uint32 = 0
    let mutable encbuf: [byte; 32] = ([byte; 32])::zero()
    let mutable enc: [byte] = nil
    let mutable text: string = ""
    let flush = function() {
        if addr == next {
            when text is {
                "repz" => {
                    text = "rep"
                }
                "repnz" => {
                    text = "repn"
                }
                _ => {
                    text = strings::replace(text, "repz ", "rep ", -1)
                    text = strings::replace(text, "repnz ", "repn ", -1)
                }
            }
            {
                let m = pcrelw.find_string_submatch(text)
                if m != nil {
                    let (targ, _) = strconv::parse_uint(m[2], 16, 64)
                    text = fmt::sprintf("%s .%+#x", m[1], (((targ as uint32) - ((addr as uint16) as uint32) - (enc.length() as uint32)) as int16))
                }
            }
            {
                let m_1 = pcrel.find_string_submatch(text)
                if m_1 != nil {
                    let (targ_1, _) = strconv::parse_uint(m_1[2], 16, 64)
                    text = fmt::sprintf("%s .%+#x", m_1[1], (((targ_1 as uint32) - addr - (enc.length() as uint32)) as int32))
                }
            }
            text = strings::replace(text, "0x0(", "(", -1)
            text = strings::replace(text, "%st(0)", "%st", -1)
            ext.dec.send(ExtInst { addr: addr, enc: encbuf, nenc: enc.length(), text: text })
            encbuf = ([byte; 32])::zero()
            enc = nil
            next += 32
        }
    }
    let textangle = ("<.text>:" as [byte])
    loop {
        let (line, err_3) = b.read_slice('\n')
        if err_3 != nil {
            if err_3 == io::eof {
                break
            }
            return fmt::errorf("reading objdump output: %v", err_3)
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
    if next != (START + (ext.size as uint32)) {
        return fmt::errorf("not enough results found [%d %d]", next, START + ext.size)
    }
    {
        let err_4 = ext.wait()
        if err_4 != nil {
            return fmt::errorf("exec: %v", err_4)
        }
    }
    return nil
}

function parse_line(mutable line: [byte], encstart: [byte]) -> (uint32, [byte], string) {
    let mutable addr: uint32 = 0
    _ = addr
    let mutable enc: [byte] = nil
    _ = enc
    let mutable text: string = ""
    _ = text
    let oline = line
    let mutable i = index(line, ":\t")
    if i < 0 {
        log::fatalf("cannot parse disassembly: %q", oline)
    }
    let (x, err) = strconv::parse_uint((trim_space(line[..<i]) as string), 16, 32)
    if err != nil {
        log::fatalf("cannot parse disassembly: %q", oline)
    }
    addr = (x as uint32)
    line = line[i + 2..]
    i = bytes::index_byte(line, '\t')
    if i < 0 {
        log::fatalf("cannot parse disassembly: %q", oline)
    }
    let (_tmp, ok) = parse_hex(line[..<i], encstart)
    enc = _tmp
    if not ok {
        log::fatalf("cannot parse disassembly: %q", oline)
    }
    line = trim_space(line[i..])
    {
        let mutable i_1 = bytes::index_byte(line, '#')
        if i_1 >= 0 {
            line = trim_space(line[..<i_1])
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

// writeELF32 writes an ELF32 header to the file,
// describing a text segment that starts at start
// and extends for size bytes.
function write_elf32(f: &os::File, size: integer) -> Error {
    f.seek(0, io::SEEK_START)
    let mutable hdr: elf::Header32 = elf::Header32 {}
    let mutable prog: elf::Prog32 = elf::Prog32 {}
    let mutable sect: elf::Section32 = elf::Section32 {}
    let buf: bytes::Buffer = bytes::Buffer {}
    binary::write(&buf, binary::little_endian, &hdr)
    let off1 = buf.len()
    binary::write(&buf, binary::little_endian, &prog)
    let off2 = buf.len()
    binary::write(&buf, binary::little_endian, &sect)
    let off3 = buf.len()
    buf.reset()
    let data = (elf::ELFDATA2_LSB as byte)
    hdr = elf::Header32 { ident: ([byte; 16]) { 0x7F, 'E', 'L', 'F', 1, data, 1 }, type: 2, machine: (elf::EM_386 as uint16), version: 1, entry: START, phoff: (off1 as uint32), shoff: (off2 as uint32), flags: 0x05000002, ehsize: (off1 as uint16), phentsize: ((off2 - off1) as uint16), phnum: 1, shentsize: ((off3 - off2) as uint16), shnum: 3, shstrndx: 2 }
    binary::write(&buf, binary::little_endian, &hdr)
    prog = elf::Prog32 { type: 1, off: START, vaddr: START, paddr: START, filesz: (size as uint32), memsz: (size as uint32), flags: 5, align: START }
    binary::write(&buf, binary::little_endian, &prog)
    binary::write(&buf, binary::little_endian, &sect)
    sect = elf::Section32 { name: 1, type: (elf::SHT_PROGBITS as uint32), addr: START, off: START, size: (size as uint32), flags: ((elf::SHF_ALLOC | elf::SHF_EXECINSTR) as uint32), addralign: 4 }
    binary::write(&buf, binary::little_endian, &sect)
    sect = elf::Section32 { name: ("\x00.text\x00".length() as uint32), type: (elf::SHT_STRTAB as uint32), addr: 0, off: ((off2 + ((off3 - off2) * 3)) as uint32), size: ("\x00.text\x00.shstrtab\x00".length() as uint32), addralign: 1 }
    binary::write(&buf, binary::little_endian, &sect)
    buf.write_string("\x00.text\x00.shstrtab\x00")
    f.write(buf.bytes())
    return nil
}

// writeELF64 writes an ELF64 header to the file,
// describing a text segment that starts at start
// and extends for size bytes.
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
    hdr = elf::Header64 { ident: ([byte; 16]) { 0x7F, 'E', 'L', 'F', 2, data, 1 }, type: 2, machine: (elf::EM_X86_64 as uint16), version: 1, entry: START, phoff: (off1 as uint64), shoff: (off2 as uint64), flags: 0x05000002, ehsize: (off1 as uint16), phentsize: ((off2 - off1) as uint16), phnum: 1, shentsize: ((off3 - off2) as uint16), shnum: 3, shstrndx: 2 }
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
