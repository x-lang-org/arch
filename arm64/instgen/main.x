// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// instgen is used to generate the ARM64 instruction table for encoding and decoding.
// Usage:
//
//	instgen [-i=inputDir] [-o=outputDir] [-pins=file] [-decoder=file] [-url=url] [-version=version]
//
// Users can download the ARM64 XML instruction manual from
// https://developer.arm.com/downloads/-/exploration-tools,
// decompress it, and pass the directory containing the latest XML
// instruction files by "-i" to instgen. Example:
//
//	curl -o foo.gz https://developer.arm.com/-/cdn-downloads/permalink/Exploration-Tools-A64-ISA/ISA_A64/ISA_A64_xml_A_profile-2025-12.tar.gz
//	mkdir foo
//	(cd foo; tar xfz ../foo.gz)
//	./instgen -i foo/ISA_A64_xml_A_profile-2025-12
//
// If the user does not provide "-i" option, the program will try to do the above
// automatically, the temporary directory will be cleaned up after the program exits.
//
// The program parses and processes all the XML files, and generates four .go files:
// inst_gen.go, elem_gen.go, goops_gen.go and arm64ops_gen.go to the output directory.
// The output directory is assumed to be GOROOT, these four files will be generated to
// <outputDir>/src/cmd/internal/obj/arm64/.
//
// If -o option is not specified, no output files will be generated.
//
// The -pins option writes the encodings that the end-to-end pass pins, the same
// ones that "-e2e" writes to arm64sveenc.s, to the file it names, one per line as
// the bytes of the instruction in memory order, a bar, a tab and the assembler
// line. It is the form in which arm64asm's testdata holds them.
//
// The -decoder option writes the SVE decoder tables for arm64asm to the file it
// names, with the constraints that reject the words the tables would otherwise
// accept.
//
// Since the format of the ARM64 instruction specification document may update,
// this parser may not work for some versions of the XML document.
// Due to differences in documents between different versions, the generated instruction
// table may also be inconsistent, mainly elements. These differences need to be fixed
// when applying the output to the assembler and disassembler.
//
// The current implementation is based on version:
// https://developer.arm.com/-/cdn-downloads/permalink/Exploration-Tools-A64-ISA/ISA_A64/ISA_A64_xml_A_profile-2025-12.tar.gz
// And after decompressing the tarball, the latest version will be used, i.e. "ISA_A64_xml_A_profile-2025-12".
// Users can provide the url and version of the xml files by "-url" and "-version" options.
// But there is no guarantee that the logic of instgen will work for other versions.

module main

import flag
import log
import os
import "golang.org/x/arch/arm64/instgen/xmlspec"

let input = flag::string_val("i", "", "the input directory of the xml files, this is an optional argument")

let output = flag::string_val("o", "", "the output directory of the generated files, this is an optional argument")

let pins_out = flag::string_val("pins", "", "write the encodings that the e2e pass pins to this file, in the form arm64asm's testdata uses, this is an optional argument that needs -o")

let gen_e2_e = flag::bool_val("e2e", false, "generate end-to-end test data")

let decoder_out = flag::string_val("decoder", "", "the file to write the SVE decoder tables to for arm64asm, this is an optional argument")

let url = flag::string_val("url", xmlspec::EXPECTED_URL, "the url of the xml files")

let version = flag::string_val("version", xmlspec::EXPECTED_VERSION, "the version of the xml files")

function main() {
    log::set_flags(log::LSTD_FLAGS | log::LSHORTFILE)
    flag::parse()
    let mutable xml_dir = *input
    if *input == "" {
        let (tmp_dir, mutable err) = os::mkdir_temp("", "instgen_xml_spec")
        if err != nil {
            flag::usage()
            os::exit(1)
        }
        defer os::remove_all(tmp_dir)
        (xml_dir, err) = xmlspec::get_arm64_xml_spec(tmp_dir, *url, *version)
        if err != nil {
            flag::usage()
            return
        }
    }
    let insts = xmlspec::parse_xml_files(xml_dir)
    xmlspec::process_xml_files(insts)
    if *decoder_out != "" {
        generate_decoder(insts, *decoder_out)
    }
    if *output != "" {
        generate(insts, *output, *gen_e2_e)
    }
    let mutable err_cnt = 0
    for inst in insts {
        if inst == nil {
            continue
        }
        if inst.parse_error != "" {
            err_cnt += 1
            log::printf("error: %s", inst.parse_error)
        }
    }
    log::printf("len(insts) = %v, error count = %v\n", insts.length(), err_cnt)
}
