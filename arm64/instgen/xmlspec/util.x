// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module xmlspec

import archive.tar
import compress.gzip
import fmt
import io
import net.http
import os
import path.filepath
import strings

// GetArm64XMLSpec downloads the ARM64 XML spec from the given URL to a temporary directory.
// It returns the path to directory containing all instruction XML files.
// If anything goes wrong, it will return an error.
export function get_arm64_xml_spec(tmp_dir: string, url: string, version: string) -> (string, Error) {
    {
        let err = download_arm64_xml_spec(tmp_dir, url)
        if err != nil {
            return ("", fmt::errorf("downloadArm64XMLSpec failed: %v", err))
        }
    }
    let (entries, err_1) = os::read_dir(tmp_dir)
    if err_1 != nil {
        return ("", fmt::errorf("os.ReadDir failed: %v", err_1))
    }
    let mutable xml_dir: string = ""
    for e in entries {
        if e.is_dir() and strings::has_prefix(e.name(), version) {
            xml_dir = filepath::join(tmp_dir, e.name())
            break
        }
    }
    if xml_dir == "" {
        return ("", fmt::errorf("could not find extracted XML directory in %s", tmp_dir))
    }
    return (xml_dir, nil)
}

// downloadArm64XMLSpec downloads the ARM64 XML spec from the given URL to the given directory.
function download_arm64_xml_spec(dir: string, url: string) -> Error {
    let (resp, err) = http::get(url)
    if err != nil {
        return fmt::errorf("fetching ARM64 XML spec from %s failed: %v", url, err)
    }
    defer resp.body.close()
    if resp.status_code != http::STATUS_OK {
        return fmt::errorf("fetching ARM64 XML spec from %s returned status: %s", url, resp.status)
    }
    {
        let err_1 = extract_tar_gz(resp.body, dir)
        if err_1 != nil {
            return err_1
        }
    }
    return nil
}

// extractTarGz extracts the tar.gz file to the given directory.
function extract_tar_gz(r: io::Reader, dir: string) -> Error {
    let (gzr, err) = gzip::new_reader(r)
    if err != nil {
        return err
    }
    defer gzr.close()
    let tr = tar::new_reader(gzr)
    loop {
        let (header, err_1) = tr.next()
        if err_1 == io::eof {
            break
        }
        if err_1 != nil {
            return err_1
        }
        let target = filepath::join(dir, header.name)
        when header.typeflag is {
            tar::TYPE_DIR => {
                {
                    let err_2 = os::mkdir_all(target, 0755)
                    if err_2 != nil {
                        return err_2
                    }
                }
            }
            tar::TYPE_REG => {
                {
                    let err_3 = os::mkdir_all(filepath::dir(target), 0755)
                    if err_3 != nil {
                        return err_3
                    }
                }
                let (f, err_4) = os::create(target)
                if err_4 != nil {
                    return err_4
                }
                {
                    let (_, err_5) = io::copy(f, tr)
                    if err_5 != nil {
                        f.close()
                        return err_5
                    }
                }
                f.close()
            }
        }
    }
    return nil
}

export const EXPECTED_URL = "https://developer.arm.com/-/cdn-downloads/permalink/Exploration-Tools-A64-ISA/ISA_A64/ISA_A64_xml_A_profile-2025-12.tar.gz"

export const EXPECTED_VERSION = "ISA_A64_xml_A_profile-2025-12"
