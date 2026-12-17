module x86asm

import bytes
import fmt
import io
import log
import os
import strconv
import strings
import testing

// xed binary from Intel sde-external-6.22.0-2014-03-06.
const XED_PATH = "/Users/rsc/bin/xed"

function test_xed_arch(t: &testing::T, arch: integer, generate: (([byte]) -> unit) -> unit) {
    if testing::short() {
        t.skip("skipping xed test in short mode")
    }
    {
        let (_, err) = os::stat(XED_PATH)
        if err != nil {
            t.skip(err)
        }
    }
    test_ext_dis(t, "intel", arch, xed, generate, allowed_mismatch_xed)
}

function test_xed32(t: &testing::T, generate: (([byte]) -> unit) -> unit) {
    test_xed_arch(t, 32, generate)
}

function test_xed64(t: &testing::T, generate: (([byte]) -> unit) -> unit) {
    test_xed_arch(t, 64, generate)
}

function xed(mutable ext: &ExtDis) -> Error {
    let (b, err) = ext.run(XED_PATH, fmt::sprintf("-%d", ext.arch), "-n", "1G", "-ir", ext.file.name())
    if err != nil {
        return err
    }
    let mutable nmatch = 0
    let mutable next = (START as uint32)
    let mutable addr: uint32 = 0
    let mutable encbuf: [byte; 32] = ([byte; 32])::zero()
    let mutable enc: [byte] = nil
    let mutable text: string = ""
    let xed_end = ("# end of text section" as [byte])
    let xed_end1 = ("# Errors" as [byte])
    let mutable eof = false
    loop {
        let (line, err_1) = b.read_slice('\n')
        if err_1 != nil {
            if err_1 == io::eof {
                break
            }
            return fmt::errorf("reading objdump output: %v", err_1)
        }
        if debug {
            os::stdout.write(line)
        }
        if bytes::has_prefix(line, xed_end) or bytes::has_prefix(line, xed_end1) {
            eof = true
        }
        if eof {
            continue
        }
        nmatch += 1
        (addr, enc, text) = parse_line_xed(line, encbuf[..<0])
        if addr > next {
            return fmt::errorf("address out of sync expected <= %#x at %q in:\n%s", next, line, line)
        }
        if addr < next {
            continue
        }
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
        ext.dec.send(ExtInst { addr: addr, enc: encbuf, nenc: enc.length(), text: text })
        encbuf = ([byte; 32])::zero()
        enc = nil
        next += 32
    }
    if next != (START + (ext.size as uint32)) {
        return fmt::errorf("not enough results found [%d %d]", next, START + ext.size)
    }
    {
        let err_2 = ext.wait()
        if err_2 != nil {
            return fmt::errorf("exec: %v", err_2)
        }
    }
    return nil
}

let xed_in_raw = ("In raw..." as [byte])
let xed_dots = ("..." as [byte])
let xdis = ("XDIS " as [byte])
let xed_error = ("ERROR: " as [byte])
let xed_no_decode = ("Could not decode at offset: 0x" as [byte])

function parse_line_xed(line: [byte], encstart: [byte]) -> (uint32, [byte], string) {
    let mutable addr: uint32 = 0
    _ = addr
    let mutable enc: [byte] = nil
    _ = enc
    let oline = line
    if bytes::has_prefix(line, xed_in_raw) or bytes::has_prefix(line, xed_dots) {
        return (0, nil, "")
    }
    if bytes::has_prefix(line, xed_error) {
        let mutable i = bytes::index_byte(line[xed_error.length()..], ' ')
        if i < 0 {
            log::fatalf("cannot parse error: %q", oline)
        }
        let errstr = (line[xed_error.length()..] as string)
        i = bytes::index(line, xed_no_decode)
        if i < 0 {
            log::fatalf("cannot parse error: %q", oline)
        }
        i += xed_no_decode.length()
        let j = bytes::index_byte(line[i..], ' ')
        if j < 0 {
            log::fatalf("cannot parse error: %q", oline)
        }
        let (x, err) = strconv::parse_uint((trim_space(line[i..<i + j]) as string), 16, 32)
        if err != nil {
            log::fatalf("cannot parse disassembly: %q", oline)
        }
        addr = (x as uint32)
        return (addr, nil, errstr)
    }
    if not bytes::has_prefix(line, xdis) {
        log::fatalf("cannot parse disassembly: %q", oline)
    }
    let mutable i_1 = bytes::index_byte(line, ':')
    if i_1 < 0 {
        log::fatalf("cannot parse disassembly: %q", oline)
    }
    let (x_1, err_1) = strconv::parse_uint((trim_space(line[xdis.length()..<i_1]) as string), 16, 32)
    if err_1 != nil {
        log::fatalf("cannot parse disassembly: %q", oline)
    }
    addr = (x_1 as uint32)
    i_1 += 1
    while (i_1 < line.length()) and (line[i_1] == ' ') {
        i_1 += 1
    }
    while (i_1 < line.length()) and (line[i_1] != ' ') {
        i_1 += 1
    }
    while (i_1 < line.length()) and (line[i_1] == ' ') {
        i_1 += 1
    }
    while (i_1 < line.length()) and (line[i_1] != ' ') {
        i_1 += 1
    }
    while (i_1 < line.length()) and (line[i_1] == ' ') {
        i_1 += 1
    }
    let hex_start = i_1
    while (i_1 < line.length()) and (line[i_1] != ' ') {
        i_1 += 1
    }
    let hex_end = i_1
    while (i_1 < line.length()) and (line[i_1] == ' ') {
        i_1 += 1
    }
    let text_start = i_1
    while (i_1 < line.length()) and (line[i_1] != '\n') {
        i_1 += 1
    }
    let text_end = i_1
    let (_tmp, ok) = parse_hex(line[hex_start..<hex_end], encstart)
    enc = _tmp
    if not ok {
        log::fatalf("cannot parse disassembly: %q", oline)
    }
    return (addr, enc, (fix_space(line[text_start..<text_end]) as string))
}
