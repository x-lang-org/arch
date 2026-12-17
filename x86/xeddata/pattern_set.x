// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module xeddata

import sort
import strings

// PatternSet wraps instruction PATTERN properties providing set operations on them.
export type PatternSet = {string: boolean}

// NewPatternSet decodes pattern string into PatternSet.
export function new_pattern_set(pattern: string) -> PatternSet {
    let mutable pset = make(PatternSet)
    for f in strings::fields(pattern) {
        pset[f] = true
    }
    return pset
}

// PatternAliases is extendable map of pattern keys aliases.
// Maps human-readable key to XED property.
//
// Used in PatternSet.Is.
export let pattern_aliases = ({string: string}) { "VEX": "VEXVALID=1", "EVEX": "VEXVALID=2", "XOP": "VEXVALID=3", "MemOnly": "MOD!=3", "RegOnly": "MOD=3" }

// String returns pattern printer representation.
// All properties are sorted.
export function (pset: PatternSet).string() -> string {
    let mutable keys: [string] = nil
    for k in pset.keys() {
        keys = keys.appending(k)
    }
    sort::strings(keys)
    return strings::join(keys, " ")
}

// Is reports whether set contains key k.
// In contrast with direct pattern set lookup, it does
// check if PatternAliases[k] is available to be used instead of k in lookup.
export function (pset: PatternSet).is(k: string) -> boolean {
    {
        let alias_ = pattern_aliases[k]
        if alias_ != "" {
            return pset[alias_]
        }
    }
    return pset[k]
}

// Replace inserts newKey if oldKey is defined.
// oldKey is removed if insertion is performed.
export function (mutable pset: PatternSet).replace(old_key: string, new_key: string) {
    if pset[old_key] {
        pset[new_key] = true
        pset.remove(old_key)
    }
}

// Index returns index from keys of first matching key.
// Returns -1 if does not contain any of given keys.
export function (pset: PatternSet).index(keys: [string]...) -> integer {
    for (i, k) in keys {
        if pset[k] {
            return i
        }
    }
    return -1
}

// Match is like MatchOrDefault("", keyval...).
export function (pset: PatternSet).match(keyval: [string]...) -> string {
    return pset.match_or_default("", keyval...)
}

// MatchOrDefault returns first matching key associated value.
// Returns defaultValue if no match is found.
//
// Keyval structure can be described as {"k1", "v1", ..., "kN", "vN"}.
export function (pset: PatternSet).match_or_default(default_value: string, keyval: [string]...) -> string {
    {
        let mutable i = 0
        while i < keyval.length() {
            let key = keyval[i + 0]
            let val = keyval[i + 1]
            if pset[key] {
                return val
            }
            i += 2
        }
    }
    return default_value
}
