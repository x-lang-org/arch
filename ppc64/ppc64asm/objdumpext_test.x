// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Copied and simplified from rsc.io/arm/armasm/objdumpext_test.go.

module ppc64asm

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

let mutable objdump_path = "objdump"

let objdump_cross_names = ([string; 2]) { "powerpc64-linux-gnu-objdump", "powerpc64le-linux-gnu-objdump" }

function test_objdump(t: &testing::T, generate: (([byte]) -> unit) -> unit) {
    if testing::short() {
        t.skip("skipping objdump test in short mode")
    }
    if (runtime::GOARCH != "ppc64le") and (runtime::GOARCH != "ppc64") {
        let mutable found = false
        for c in objdump_cross_names {
            {
                let (_, err) = exec::look_path(c)
                if err == nil {
                    objdump_path = c
                    found = true
                    break
                }
            }
        }
        if not found {
            t.skip("skipping; test requires host tool objdump for ppc64 or ppc64le")
        }
    } else {
        {
            let (_, err_1) = exec::look_path(objdump_path)
            if err_1 != nil {
                t.skip(err_1)
            }
        }
    }
    test_ext_dis(t, "gnu", objdump, generate, allowed_mismatch_objdump)
}

function objdump(mutable ext: &ExtDis) -> Error {
    {
        let err = write_elf64(ext.file, ext.size)
        if err != nil {
            return err
        }
    }
    let (b, err_1) = ext.run(objdump_path, "-d", "-z", ext.file.name())
    if err_1 != nil {
        return err_1
    }
    let mutable nmatch: integer = 0
    let mutable reading: boolean = false
    let mutable next: uint32 = START
    let mutable addr: uint32 = 0
    let mutable encbuf: [byte; 8] = ([byte; 8])::zero()
    let mutable enc: [byte] = nil
    let mutable text: string = ""
    let flush = function() {
        if addr == next {
            {
                let m = pcrel.find_string_submatch(text)
                if m != nil {
                    let (targ, _) = strconv::parse_uint(m[2], 16, 64)
                    text = fmt::sprintf("%s.%+#x", m[1], (((targ as uint32) - addr) as int32))
                }
            }
            if strings::has_prefix(text, "stmia") {
                text = "stm" + text[5..]
            }
            if strings::has_prefix(text, "stmfd") {
                text = "stmdb" + text[5..]
            }
            if strings::has_prefix(text, "ldmfd") {
                text = "ldm" + text[5..]
            }
            text = strings::replace(text, "#0.0", "#0", -1)
            if (text == "undefined") and (enc.length() == 4) {
                text = "error: unknown instruction"
                enc = nil
            }
            if strings::has_prefix(text, ".long") and ((enc[0] >> 2) == 1) {
                next += 4
            }
            ext.dec.send(ExtInst { addr: addr, enc: encbuf, nenc: enc.length(), text: text })
            encbuf = ([byte; 8])::zero()
            next += (enc.length() as uint32)
            enc = nil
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
    if next != (START + (ext.size as uint32)) {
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

let undefined = ("<UNDEFINED>" as [byte])
let unpredictable = ("<UNPREDICTABLE>" as [byte])
let illegal_shifter = ("<illegal shifter operand>" as [byte])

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
    if bytes::contains(line, undefined) {
        text = "undefined"
        return (addr, enc, text)
    }
    if bytes::contains(line, illegal_shifter) {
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

// writeELF64 writes an ELF64 header to the file,
// describing a text segment that starts at start
// and extends for size bytes.
function write_elf64(f: &os::File, size: integer) -> Error {
    f.seek(0, io::SEEK_START)
    let mutable hdr: elf::Header64 = elf::Header64 {}
    let mutable prog: elf::Prog64 = elf::Prog64 {}
    let mutable sect: elf::Section64 = elf::Section64 {}
    let buf: bytes::Buffer = bytes::Buffer {}
    binary::write(&buf, binary::big_endian, &hdr)
    let off1 = buf.len()
    binary::write(&buf, binary::big_endian, &prog)
    let off2 = buf.len()
    binary::write(&buf, binary::big_endian, &sect)
    let off3 = buf.len()
    buf.reset()
    let data = (elf::ELFDATA2_MSB as byte)
    hdr = elf::Header64 { ident: ([byte; 16]) { 0x7F, 'E', 'L', 'F', 2, data, 1 }, type: 2, machine: (elf::EM_PPC64 as uint16), version: 1, entry: START, phoff: (off1 as uint64), shoff: (off2 as uint64), flags: 0x05000002, ehsize: (off1 as uint16), phentsize: ((off2 - off1) as uint16), phnum: 1, shentsize: ((off3 - off2) as uint16), shnum: 3, shstrndx: 2 }
    binary::write(&buf, binary::big_endian, &hdr)
    prog = elf::Prog64 { type: 1, off: START, vaddr: START, paddr: START, filesz: (size as uint64), memsz: (size as uint64), flags: 5, align: START }
    binary::write(&buf, binary::big_endian, &prog)
    binary::write(&buf, binary::big_endian, &sect)
    sect = elf::Section64 { name: 1, type: (elf::SHT_PROGBITS as uint32), addr: START, off: START, size: (size as uint64), flags: ((elf::SHF_ALLOC | elf::SHF_EXECINSTR) as uint64), addralign: 4 }
    binary::write(&buf, binary::big_endian, &sect)
    sect = elf::Section64 { name: ("\x00.text\x00".length() as uint32), type: (elf::SHT_STRTAB as uint32), addr: 0, off: ((off2 + ((off3 - off2) * 3)) as uint64), size: ("\x00.text\x00.shstrtab\x00".length() as uint64), addralign: 1 }
    binary::write(&buf, binary::big_endian, &sect)
    buf.write_string("\x00.text\x00.shstrtab\x00")
    f.write(buf.bytes())
    return nil
}
