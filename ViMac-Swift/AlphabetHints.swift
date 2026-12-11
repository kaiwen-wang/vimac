//
//  AlphabetHints.swift
//  ViMac-Swift
//
//  Created by Dexter Leng on 12/9/19.
//  Copyright © 2019 Dexter Leng. All rights reserved.
//

// Refer to:
// https://github.com/philc/vimium/blob/881a6fdc3644f55fc02ad56454203f654cc76618/content_scripts/link_hints.coffee#L434
class AlphabetHints {
    let hintKeystrokeQueue: [String] = []
    
    func hintStrings(linkCount: Int, hintCharacters: String) -> [String] {
        if linkCount == 0 {
            return []
        }
        
        var hints = [""]
        var offset = 0
        // Hints never repeat a character, so stop once the next hint to expand already uses every character.
        while (hints.count - offset < linkCount || hints.count == 1) && hints[offset].count < hintCharacters.count {
            let hint = hints[offset]
            offset += 1
            for allowedCharacter in hintCharacters where !hint.contains(allowedCharacter) {
                hints.append(String(allowedCharacter) + hint)
            }
        }
        return Array(hints[offset...].prefix(linkCount)).sorted().map { String($0.reversed()) }.map { $0.uppercased() }
    }
}
