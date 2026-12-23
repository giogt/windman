import Foundation

/// Values supported by windman's TOML subset: strings and integers.
enum TOMLValue: Equatable {
    case string(String)
    case integer(Int)
}

/// A parsed TOML document. Tables are keyed by path segments, e.g.
/// `[apps."com.google.Chrome"]` is stored under `["apps", "com.google.Chrome"]`
/// and `[[bindings]]` entries under `["bindings"]`.
struct TOMLDocument: Equatable {
    var tables: [[String]: [String: TOMLValue]] = [:]
    var arrays: [[String]: [[String: TOMLValue]]] = [:]
}

/// Hand-rolled parser for the TOML subset windman needs: comments, `[table]`
/// and `[[array-of-tables]]` headers (bare or quoted dotted segments),
/// `key = "string"` and `key = integer` assignments. Errors carry the
/// 1-based line number.
enum TOMLParser {
    static func parse(_ text: String) -> Result<TOMLDocument, ConfigError> {
        var document = TOMLDocument()
        var currentTable: [String]? = nil
        var currentArray: [String]? = nil

        for (index, rawLine) in text.components(separatedBy: "\n").enumerated() {
            let lineNumber = index + 1
            let line = stripComment(rawLine).trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                continue
            }

            if line.hasPrefix("[") {
                let isArray = line.hasPrefix("[[")
                let closer = isArray ? "]]" : "]"
                guard line.hasSuffix(closer), line.count > closer.count + (isArray ? 1 : 0) else {
                    return .failure(.parse(line: lineNumber, message: "malformed table header \"\(line)\""))
                }
                let inner = String(line.dropFirst(isArray ? 2 : 1).dropLast(closer.count))
                switch parseDottedPath(inner, line: lineNumber) {
                case .failure(let error):
                    return .failure(error)
                case .success(let path):
                    if isArray {
                        document.arrays[path, default: []].append([:])
                        currentArray = path
                        currentTable = nil
                    } else {
                        guard document.tables[path] == nil else {
                            return .failure(.parse(
                                line: lineNumber,
                                message: "duplicate table [\(path.joined(separator: "."))]"
                            ))
                        }
                        document.tables[path] = [:]
                        currentTable = path
                        currentArray = nil
                    }
                }
                continue
            }

            // key = value
            guard let equals = line.firstIndex(of: "=") else {
                return .failure(.parse(line: lineNumber, message: "expected \"key = value\", got \"\(line)\""))
            }
            let keyText = String(line[line.startIndex..<equals]).trimmingCharacters(in: .whitespaces)
            let valueText = String(line[line.index(after: equals)...]).trimmingCharacters(in: .whitespaces)

            let key: String
            if keyText.hasPrefix("\"") {
                switch parseBasicString(keyText, line: lineNumber) {
                case .failure(let error):
                    return .failure(error)
                case .success(let parsed):
                    key = parsed
                }
            } else {
                guard isBareKey(keyText) else {
                    return .failure(.parse(line: lineNumber, message: "invalid key \"\(keyText)\""))
                }
                key = keyText
            }

            let value: TOMLValue
            switch parseValue(valueText, line: lineNumber) {
            case .failure(let error):
                return .failure(error)
            case .success(let parsed):
                value = parsed
            }

            if let arrayPath = currentArray {
                guard var elements = document.arrays[arrayPath], !elements.isEmpty else {
                    return .failure(.parse(line: lineNumber, message: "assignment outside of an array table"))
                }
                guard elements[elements.count - 1][key] == nil else {
                    return .failure(.parse(line: lineNumber, message: "duplicate key \"\(key)\""))
                }
                elements[elements.count - 1][key] = value
                document.arrays[arrayPath] = elements
            } else {
                let path = currentTable ?? []
                var table = document.tables[path] ?? [:]
                guard table[key] == nil else {
                    return .failure(.parse(line: lineNumber, message: "duplicate key \"\(key)\""))
                }
                table[key] = value
                document.tables[path] = table
            }
        }

        return .success(document)
    }

    // MARK: - Lexical helpers

    private static func stripComment(_ line: String) -> String {
        var result = ""
        var inString = false
        var escaped = false
        for character in line {
            if inString {
                result.append(character)
                if escaped {
                    escaped = false
                } else if character == "\\" {
                    escaped = true
                } else if character == "\"" {
                    inString = false
                }
            } else if character == "#" {
                break
            } else {
                if character == "\"" {
                    inString = true
                }
                result.append(character)
            }
        }
        return result
    }

    private static func isBareKey(_ text: String) -> Bool {
        !text.isEmpty && text.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }
    }

    private static func parseValue(_ text: String, line: Int) -> Result<TOMLValue, ConfigError> {
        if text.hasPrefix("\"") {
            return parseBasicString(text, line: line).map(TOMLValue.string)
        }
        let digits = text.hasPrefix("-") || text.hasPrefix("+")
            ? String(text.dropFirst())
            : text
        let cleaned = digits.replacingOccurrences(of: "_", with: "")
        if !cleaned.isEmpty, cleaned.allSatisfy({ $0.isNumber }), let value = Int(text.replacingOccurrences(of: "_", with: "")) {
            return .success(.integer(value))
        }
        return .failure(.parse(line: line, message: "unsupported value \"\(text)\" (expected a quoted string or an integer)"))
    }

    /// Parses a `"`…`"` basic string that must span the whole input.
    /// Supports the escapes `\"`, `\\`, `\n`, `\t`, `\r`.
    private static func parseBasicString(_ text: String, line: Int) -> Result<String, ConfigError> {
        var result = ""
        var escaped = false
        var closed = false
        for (offset, character) in text.enumerated() {
            if offset == 0 {
                continue // opening quote
            }
            if closed {
                return .failure(.parse(line: line, message: "unexpected characters after string \"\(text)\""))
            }
            if escaped {
                switch character {
                case "\"": result.append("\"")
                case "\\": result.append("\\")
                case "n": result.append("\n")
                case "t": result.append("\t")
                case "r": result.append("\r")
                default:
                    return .failure(.parse(line: line, message: "invalid escape \"\\\(character)\" in string"))
                }
                escaped = false
            } else if character == "\\" {
                escaped = true
            } else if character == "\"" {
                closed = true
            } else {
                result.append(character)
            }
        }
        guard closed else {
            return .failure(.parse(line: line, message: "unterminated string \"\(text)\""))
        }
        return .success(result)
    }

    private static func parseDottedPath(_ text: String, line: Int) -> Result<[String], ConfigError> {
        var segments: [String] = []
        var remainder = Substring(text)
        while true {
            remainder = remainder.drop(while: { $0 == " " || $0 == "\t" })
            guard !remainder.isEmpty else {
                return .failure(.parse(line: line, message: "empty table header"))
            }
            if remainder.hasPrefix("\"") {
                // Quoted segment: scan to the closing quote.
                var segment = ""
                var escaped = false
                var closedIndex: String.Index?
                for index in remainder.indices.dropFirst() {
                    let character = remainder[index]
                    if escaped {
                        segment.append(character == "\"" || character == "\\" ? character : character)
                        escaped = false
                    } else if character == "\\" {
                        escaped = true
                    } else if character == "\"" {
                        closedIndex = index
                        break
                    } else {
                        segment.append(character)
                    }
                }
                guard let closedIndex else {
                    return .failure(.parse(line: line, message: "unterminated quoted segment in header \"\(text)\""))
                }
                segments.append(segment)
                remainder = remainder[remainder.index(after: closedIndex)...]
            } else {
                let segment = remainder.prefix(while: { $0 != "." && $0 != " " && $0 != "\t" })
                guard isBareKey(String(segment)) else {
                    return .failure(.parse(line: line, message: "invalid header segment \"\(segment)\""))
                }
                segments.append(String(segment))
                remainder = remainder[segment.endIndex...]
            }
            remainder = remainder.drop(while: { $0 == " " || $0 == "\t" })
            if remainder.isEmpty {
                break
            }
            guard remainder.hasPrefix(".") else {
                return .failure(.parse(line: line, message: "expected \".\" in header \"\(text)\""))
            }
            remainder = remainder.dropFirst()
        }
        return .success(segments)
    }
}
