import Carbon.HIToolbox
import Foundation

/// A physical key plus Carbon modifier mask registered as a global hotkey.
struct KeyCombo: Hashable {
    let keyCode: UInt32
    let modifiers: UInt32

    /// Parses strings like `alt+j`, `ctrl+alt+cmd+Left`, `alt+;`,
    /// `shift+cmd+space`. Modifier names are case-insensitive:
    /// `ctrl`/`control`, `alt`/`opt`/`option`, `cmd`/`command`, `shift`.
    /// The last `+`-separated token is the key (letter, digit, punctuation,
    /// arrow, F1–F12, space, tab, return, escape, delete).
    static func parse(_ text: String) -> Result<KeyCombo, KeyComboError> {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else {
            return .failure(.empty)
        }
        guard !trimmed.hasSuffix("+") else {
            return .failure(.missingKey)
        }

        let tokens = trimmed.split(separator: "+", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        guard let keyToken = tokens.last, !keyToken.isEmpty else {
            return .failure(.missingKey)
        }
        if Self.modifiersByName[keyToken] != nil {
            return .failure(.missingKey)
        }
        guard let keyCode = Self.keyCodesByName[keyToken] else {
            return .failure(.unknownKey(keyToken))
        }

        var modifiers: UInt32 = 0
        for token in tokens.dropLast() {
            guard let modifier = Self.modifiersByName[token] else {
                return .failure(.unknownModifier(token))
            }
            guard modifiers & modifier == 0 else {
                return .failure(.duplicateModifier(token))
            }
            modifiers |= modifier
        }

        return .success(KeyCombo(keyCode: keyCode, modifiers: modifiers))
    }

    private static let modifiersByName: [String: UInt32] = [
        "ctrl": UInt32(controlKey),
        "control": UInt32(controlKey),
        "alt": UInt32(optionKey),
        "opt": UInt32(optionKey),
        "option": UInt32(optionKey),
        "cmd": UInt32(cmdKey),
        "command": UInt32(cmdKey),
        "shift": UInt32(shiftKey),
    ]

    private static let keyCodesByName: [String: UInt32] = {
        var map: [String: UInt32] = [
            "a": UInt32(kVK_ANSI_A), "b": UInt32(kVK_ANSI_B), "c": UInt32(kVK_ANSI_C),
            "d": UInt32(kVK_ANSI_D), "e": UInt32(kVK_ANSI_E), "f": UInt32(kVK_ANSI_F),
            "g": UInt32(kVK_ANSI_G), "h": UInt32(kVK_ANSI_H), "i": UInt32(kVK_ANSI_I),
            "j": UInt32(kVK_ANSI_J), "k": UInt32(kVK_ANSI_K), "l": UInt32(kVK_ANSI_L),
            "m": UInt32(kVK_ANSI_M), "n": UInt32(kVK_ANSI_N), "o": UInt32(kVK_ANSI_O),
            "p": UInt32(kVK_ANSI_P), "q": UInt32(kVK_ANSI_Q), "r": UInt32(kVK_ANSI_R),
            "s": UInt32(kVK_ANSI_S), "t": UInt32(kVK_ANSI_T), "u": UInt32(kVK_ANSI_U),
            "v": UInt32(kVK_ANSI_V), "w": UInt32(kVK_ANSI_W), "x": UInt32(kVK_ANSI_X),
            "y": UInt32(kVK_ANSI_Y), "z": UInt32(kVK_ANSI_Z),
            "0": UInt32(kVK_ANSI_0), "1": UInt32(kVK_ANSI_1), "2": UInt32(kVK_ANSI_2),
            "3": UInt32(kVK_ANSI_3), "4": UInt32(kVK_ANSI_4), "5": UInt32(kVK_ANSI_5),
            "6": UInt32(kVK_ANSI_6), "7": UInt32(kVK_ANSI_7), "8": UInt32(kVK_ANSI_8),
            "9": UInt32(kVK_ANSI_9),
            ";": UInt32(kVK_ANSI_Semicolon), ",": UInt32(kVK_ANSI_Comma),
            ".": UInt32(kVK_ANSI_Period), "/": UInt32(kVK_ANSI_Slash),
            "\\": UInt32(kVK_ANSI_Backslash), "[": UInt32(kVK_ANSI_LeftBracket),
            "]": UInt32(kVK_ANSI_RightBracket), "'": UInt32(kVK_ANSI_Quote),
            "-": UInt32(kVK_ANSI_Minus), "=": UInt32(kVK_ANSI_Equal),
            "`": UInt32(kVK_ANSI_Grave),
            "left": UInt32(kVK_LeftArrow), "arrowleft": UInt32(kVK_LeftArrow),
            "right": UInt32(kVK_RightArrow), "arrowright": UInt32(kVK_RightArrow),
            "up": UInt32(kVK_UpArrow), "arrowup": UInt32(kVK_UpArrow),
            "down": UInt32(kVK_DownArrow), "arrowdown": UInt32(kVK_DownArrow),
            "f1": UInt32(kVK_F1), "f2": UInt32(kVK_F2), "f3": UInt32(kVK_F3),
            "f4": UInt32(kVK_F4), "f5": UInt32(kVK_F5), "f6": UInt32(kVK_F6),
            "f7": UInt32(kVK_F7), "f8": UInt32(kVK_F8), "f9": UInt32(kVK_F9),
            "f10": UInt32(kVK_F10), "f11": UInt32(kVK_F11), "f12": UInt32(kVK_F12),
            "space": UInt32(kVK_Space),
            "tab": UInt32(kVK_Tab), "return": UInt32(kVK_Return), "enter": UInt32(kVK_Return),
            "escape": UInt32(kVK_Escape), "esc": UInt32(kVK_Escape),
            "delete": UInt32(kVK_Delete), "backspace": UInt32(kVK_Delete),
        ]
        return map
    }()
}
