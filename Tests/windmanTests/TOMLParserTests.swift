import Testing
@testable import windman

@Suite("TOML subset parser")
struct TOMLParserTests {
    @Test("Parses tables, array tables, strings, integers and comments")
    func fullDocument() {
        let text = """
        # a comment
        title = "windman" # trailing comment

        [move]
        step_x = 50
        step_y = -5

        [[bindings]]
        combo = "alt+j"
        action = "focus_app"

        [[bindings]]
        combo = "alt+s"
        action = "apply_default_geometry"

        [apps."com.google.Chrome"]
        width = 2100
        height = 1325
        offset_x = 10
        """

        let document = parseOrFail(text)
        #expect(document.tables[[]]?["title"] == .string("windman"))
        #expect(document.tables[["move"]]?["step_x"] == .integer(50))
        #expect(document.tables[["move"]]?["step_y"] == .integer(-5))

        let bindings = document.arrays[["bindings"]]
        #expect(bindings?.count == 2)
        #expect(bindings?[0]["combo"] == .string("alt+j"))
        #expect(bindings?[1]["action"] == .string("apply_default_geometry"))

        let app = document.tables[["apps", "com.google.Chrome"]]
        #expect(app?["width"] == .integer(2100))
        #expect(app?["offset_x"] == .integer(10))
    }

    @Test("Handles escapes and hashes inside strings")
    func stringEscapes() {
        let document = parseOrFail("key = \"a#b\\\"c\\\\d\"")
        #expect(document.tables[[]]?["key"] == .string("a#b\"c\\d"))
    }

    @Test("Parses integers with underscores and explicit plus signs")
    func integerForms() {
        let document = parseOrFail("big = 1_600\nplus = +12")
        #expect(document.tables[[]]?["big"] == .integer(1600))
        #expect(document.tables[[]]?["plus"] == .integer(12))
    }

    @Test("Reports the line number for an unterminated string")
    func unterminatedString() {
        expectParseError("a = 1\nb = \"oops", line: 2)
    }

    @Test("Rejects duplicate keys and tables")
    func duplicates() {
        expectParseError("a = 1\na = 2", line: 2)
        expectParseError("[move]\nstep_x = 1\n[move]\nstep_y = 2", line: 3)
    }

    @Test("Rejects malformed headers, unsupported values and invalid keys")
    func malformed() {
        expectParseError("[move", line: 1)
        expectParseError("pi = 3.14", line: 1)
        expectParseError("move.step_x = 50", line: 1)
        expectParseError("just some words", line: 1)
    }

    // MARK: - Helpers

    private func parseOrFail(_ text: String) -> TOMLDocument {
        switch TOMLParser.parse(text) {
        case .success(let document):
            return document
        case .failure(let error):
            Issue.record("expected parse success, got \(error)")
            return TOMLDocument()
        }
    }

    private func expectParseError(_ text: String, line: Int) {
        switch TOMLParser.parse(text) {
        case .success:
            Issue.record("expected parse failure at line \(line), got success")
        case .failure(.parse(let errorLine, _)):
            #expect(errorLine == line)
        case .failure(let error):
            Issue.record("expected ConfigError.parse, got \(error)")
        }
    }
}
