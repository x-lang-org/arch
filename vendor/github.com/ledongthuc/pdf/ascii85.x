// file with help function for ascii85 decoder
// later if new decoders is going to add it reasonable to rename file and add them here
// also create interfaces to switch between them (like in unidoc)

module pdf

import io

struct AlphaReader {
    reader: io::Reader,
}

function new_alpha_reader(reader: io::Reader) -> &AlphaReader {
    return &AlphaReader { reader: reader }
}

function check_ascii85(r: byte) -> byte {
    if (r >= '!') and (r <= 'u') {
        return r
    }
    if r == '~' {
        return 1
    }
    return 0
}

export function (a: &AlphaReader).read(p: [byte]) -> (integer, Error) {
    let (n, err) = a.reader.read(p)
    if err == io::eof {
    }
    if err != nil {
        return (n, err)
    }
    let mutable buf = ([byte])::with_length(n)
    let mutable tilda = false
    {
        let mutable i = 0
        while i < n {
            let char = check_ascii85(p[i])
            if (char == '>') and tilda {
                break
            }
            if char > 1 {
                buf[i] = char
            }
            if char == 1 {
                tilda = true
            }
            i += 1
        }
    }
    p.copy_from(buf)
    return (n, nil)
}
