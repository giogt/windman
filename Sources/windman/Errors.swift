import CoreGraphics
import Foundation

// Errors are values: every fallible operation returns
// `Result<Success, TypedError>` and callers short-circuit with `flatMap`.
// Only the top boundary (main / hotkey dispatch) logs a failure.

enum ConfigError: Error, Equatable, CustomStringConvertible {
    case io(path: String, reason: String)
    case parse(line: Int, message: String)
    case validation(field: String, message: String)

    var description: String {
        switch self {
        case .io(let path, let reason):
            return "could not read config at \(path): \(reason)"
        case .parse(let line, let message):
            return "config parse error at line \(line): \(message)"
        case .validation(let field, let message):
            return "invalid config (\(field)): \(message)"
        }
    }
}

enum KeyComboError: Error, Equatable, CustomStringConvertible {
    case empty
    case unknownModifier(String)
    case duplicateModifier(String)
    case unknownKey(String)
    case missingKey

    var description: String {
        switch self {
        case .empty:
            return "empty key combination"
        case .unknownModifier(let name):
            return "unknown modifier \"\(name)\" (expected ctrl, alt/opt, cmd, shift)"
        case .duplicateModifier(let name):
            return "duplicate modifier \"\(name)\""
        case .unknownKey(let name):
            return "unknown key \"\(name)\""
        case .missingKey:
            return "key combination has no key (trailing \"+\"?)"
        }
    }
}

enum HotkeyError: Error, Equatable, CustomStringConvertible {
    case handlerInstallFailed(status: Int32)
    case registrationFailed(keyCode: UInt32, modifiers: UInt32, status: Int32)
    case duplicateID(UInt32)

    var description: String {
        switch self {
        case .handlerInstallFailed(let status):
            return "could not install the Carbon hotkey event handler (OSStatus \(status))"
        case .registrationFailed(let keyCode, let modifiers, let status):
            return "could not register hotkey keyCode=\(keyCode) modifiers=\(modifiers) "
                + "(OSStatus \(status)); it may conflict with another shortcut"
        case .duplicateID(let id):
            return "hotkey id \(id) is already registered"
        }
    }
}

enum WindowError: Error, Equatable, CustomStringConvertible {
    case noFrontmostApplication
    case noFocusedWindow(app: String)
    case permissionDenied(message: String)
    case missingWindowID
    case noScreen
    case appNotFound(bundleIdentifier: String)
    case activationFailed(bundleIdentifier: String)
    case axReadFailed(attribute: String, status: Int32)
    case axWriteFailed(attribute: String, status: Int32)
    case axValueCreationFailed(attribute: String)
    case axDecodingFailed(attribute: String)
    case frameMismatch(wanted: CGRect, got: CGRect)

    var description: String {
        switch self {
        case .noFrontmostApplication:
            return "no frontmost application"
        case .noFocusedWindow(let app):
            return "no focused window in \(app)"
        case .permissionDenied(let message):
            return message
        case .missingWindowID:
            return "could not determine the window's CGWindowID"
        case .noScreen:
            return "no screen is available"
        case .appNotFound(let bundleIdentifier):
            return "no installed application found for bundle identifier \(bundleIdentifier)"
        case .activationFailed(let bundleIdentifier):
            return "could not activate \(bundleIdentifier)"
        case .axReadFailed(let attribute, let status):
            return "could not read AX attribute \(attribute) (AXError \(status))"
        case .axWriteFailed(let attribute, let status):
            return "could not set AX attribute \(attribute) (AXError \(status))"
        case .axValueCreationFailed(let attribute):
            return "could not create AXValue for \(attribute)"
        case .axDecodingFailed(let attribute):
            return "could not decode AX attribute \(attribute)"
        case .frameMismatch(let wanted, let got):
            return "window frame did not match after resizing: wanted \(wanted), got \(got)"
        }
    }
}

extension Result {
    /// Logs a failure at the boundary and yields `nil`; successes pass through.
    func valueOrLog(context: String) -> Success? {
        switch self {
        case .success(let value):
            return value
        case .failure(let error):
            windmanLog(context.isEmpty ? "\(error)" : "\(context): \(error)")
            return nil
        }
    }

    /// Logs a failure at the boundary; returns true on success.
    @discardableResult
    func logFailure(context: String = "") -> Bool {
        switch self {
        case .success:
            return true
        case .failure(let error):
            windmanLog(context.isEmpty ? "\(error)" : "\(context): \(error)")
            return false
        }
    }
}
