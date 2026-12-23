import Carbon.HIToolbox
import Testing
@testable import windman

@Suite("Key combo parsing")
struct KeyComboTests {
    @Test("Parses a single modifier and a letter key")
    func simpleCombo() {
        expectCombo("alt+j", keyCode: UInt32(kVK_ANSI_J), modifiers: UInt32(optionKey))
    }

    @Test("Parses multiple modifiers and an arrow key, case-insensitively")
    func multipleModifiers() {
        expectCombo(
            "CTRL+Alt+Cmd+Left",
            keyCode: UInt32(kVK_LeftArrow),
            modifiers: UInt32(controlKey) | UInt32(optionKey) | UInt32(cmdKey)
        )
    }

    @Test("Parses punctuation keys")
    func punctuation() {
        expectCombo("alt+;", keyCode: UInt32(kVK_ANSI_Semicolon), modifiers: UInt32(optionKey))
        expectCombo("ctrl+alt+-", keyCode: UInt32(kVK_ANSI_Minus),
                    modifiers: UInt32(controlKey) | UInt32(optionKey))
    }

    @Test("Parses digits, function keys and named keys")
    func namedKeys() {
        expectCombo("shift+cmd+3", keyCode: UInt32(kVK_ANSI_3),
                    modifiers: UInt32(shiftKey) | UInt32(cmdKey))
        expectCombo("alt+f5", keyCode: UInt32(kVK_F5), modifiers: UInt32(optionKey))
        expectCombo("cmd+space", keyCode: UInt32(kVK_Space), modifiers: UInt32(cmdKey))
        expectCombo("ctrl+alt+Down", keyCode: UInt32(kVK_DownArrow),
                    modifiers: UInt32(controlKey) | UInt32(optionKey))
    }

    @Test("Tolerates whitespace around tokens")
    func whitespace() {
        expectCombo("alt + j", keyCode: UInt32(kVK_ANSI_J), modifiers: UInt32(optionKey))
    }

    @Test("Rejects empty input, trailing plus, and modifier-only combos")
    func missingKey() {
        expectError("", .empty)
        expectError("alt+", .missingKey)
        expectError("alt", .missingKey)
        expectError("ctrl+alt", .missingKey)
    }

    @Test("Rejects unknown modifiers and keys")
    func unknownNames() {
        expectError("bogus+j", .unknownModifier("bogus"))
        expectError("alt+banana", .unknownKey("banana"))
    }

    @Test("Rejects duplicate modifiers")
    func duplicateModifier() {
        expectError("alt+opt+j", .duplicateModifier("opt"))
        expectError("cmd+command+j", .duplicateModifier("command"))
    }

    // MARK: - Helpers

    private func expectCombo(_ text: String, keyCode: UInt32, modifiers: UInt32) {
        switch KeyCombo.parse(text) {
        case .success(let combo):
            #expect(combo.keyCode == keyCode)
            #expect(combo.modifiers == modifiers)
        case .failure(let error):
            Issue.record("expected success for \"\(text)\", got \(error)")
        }
    }

    private func expectError(_ text: String, _ expected: KeyComboError) {
        switch KeyCombo.parse(text) {
        case .success(let combo):
            Issue.record("expected failure for \"\(text)\", got \(combo)")
        case .failure(let error):
            #expect(error == expected)
        }
    }
}
