import CoreGraphics
import Foundation

/// An action a key combination can trigger.
enum HotkeyAction: Equatable {
    case focusApplication(bundleIdentifier: String)
    case moveLeft, moveRight, moveUp, moveDown
    case snapLeft, snapRight, snapTop, snapBottom
    case toggleMaximize
    case centerWindow
    case applyDefaultGeometry
}

struct KeyBinding: Equatable {
    let comboText: String
    let combo: KeyCombo
    let action: HotkeyAction
}

/// Fixed point size (+ optional offset) applied by `apply_default_geometry`,
/// mirroring Hammerspoon's per-app `dimensions`/`offset` config.
struct AppDefaultGeometry: Equatable {
    let width: Int
    let height: Int
    let offsetX: Int
    let offsetY: Int

    init(width: Int, height: Int, offsetX: Int = 0, offsetY: Int = 0) {
        self.width = width
        self.height = height
        self.offsetX = offsetX
        self.offsetY = offsetY
    }

    var dimensions: CGSize {
        CGSize(width: CGFloat(width), height: CGFloat(height))
    }

    var offset: CGPoint {
        CGPoint(x: CGFloat(offsetX), y: CGFloat(offsetY))
    }
}

struct WindmanConfig: Equatable {
    var bindings: [KeyBinding]
    var apps: [String: AppDefaultGeometry]
    var moveStepX: Int
    var moveStepY: Int
    var snapMarginX: Int
    var snapMarginY: Int
    var topMargin: Int
    var verticalShift: Int

    // MARK: - Built-in defaults (used when the config file is missing or invalid)

    static let defaults = WindmanConfig(
        bindings: [
            KeyBinding(comboText: "alt+j", action: .focusApplication(bundleIdentifier: "com.superlogical.rex")),
            KeyBinding(comboText: "alt+k", action: .focusApplication(bundleIdentifier: "com.brave.Browser")),
            KeyBinding(comboText: "alt+l", action: .focusApplication(bundleIdentifier: "dev.zed.Zed")),
            KeyBinding(comboText: "alt+;", action: .focusApplication(bundleIdentifier: "com.apple.MobileSMS")),
            KeyBinding(comboText: "alt+u", action: .focusApplication(bundleIdentifier: "ch.protonmail.desktop")),
            KeyBinding(comboText: "alt+i", action: .focusApplication(bundleIdentifier: "com.apple.iCal")),

            KeyBinding(comboText: "ctrl+alt+cmd+Left", action: .moveLeft),
            KeyBinding(comboText: "ctrl+alt+cmd+Right", action: .moveRight),
            KeyBinding(comboText: "ctrl+alt+cmd+Up", action: .moveUp),
            KeyBinding(comboText: "ctrl+alt+cmd+Down", action: .moveDown),

            KeyBinding(comboText: "ctrl+alt+Left", action: .snapLeft),
            KeyBinding(comboText: "ctrl+alt+Right", action: .snapRight),
            KeyBinding(comboText: "ctrl+alt+Up", action: .snapTop),
            KeyBinding(comboText: "ctrl+alt+Down", action: .snapBottom),

            KeyBinding(comboText: "alt+m", action: .toggleMaximize),
            KeyBinding(comboText: "alt+c", action: .centerWindow),
            KeyBinding(comboText: "alt+s", action: .applyDefaultGeometry),
        ],
        apps: [
            "app.zen-browser.zen": AppDefaultGeometry(width: 2100, height: 1325),
            "ch.protonmail.desktop": AppDefaultGeometry(width: 1800, height: 1200),
            "com.apple.iCal": AppDefaultGeometry(width: 1800, height: 1200),
            "com.apple.MobileSMS": AppDefaultGeometry(width: 1392, height: 1080),
            "com.brave.Browser": AppDefaultGeometry(width: 2100, height: 1325),
            "com.google.Chrome": AppDefaultGeometry(width: 2100, height: 1325),
            "com.mitchellh.ghostty": AppDefaultGeometry(width: 1600, height: 1200),
            "com.neovide.neovide": AppDefaultGeometry(width: 1600, height: 1200),
            "com.qobuz.desktop": AppDefaultGeometry(width: 2100, height: 1325),
            "com.superlogical.rex": AppDefaultGeometry(width: 1480, height: 980),
            "com.vscodium": AppDefaultGeometry(width: 1600, height: 1200),
            "dev.zed.Zed": AppDefaultGeometry(width: 1600, height: 1200),
            "net.imput.helium": AppDefaultGeometry(width: 2100, height: 1325),
            "org.alacritty": AppDefaultGeometry(width: 1600, height: 1200),
            "org.mozilla.librewolf": AppDefaultGeometry(width: 2100, height: 1325),
            "us.zoom.xos": AppDefaultGeometry(width: 2100, height: 1325),
            "com.brave.Browser.app.jnpecgipniidlgicjocehkhajgdnjekh": AppDefaultGeometry(width: 1800, height: 1200),
            "com.brave.Browser.app.ojibjkjikcpjonjjngfkegflhmffeemk": AppDefaultGeometry(width: 1800, height: 1200),
            "com.google.Chrome.app.fmgjjmmmlfnkbppncabfkddbjimcfncm": AppDefaultGeometry(width: 1800, height: 1200),
            "com.google.Chrome.app.kjbdgfilnfhdoflbpgamdcdgpehopbep": AppDefaultGeometry(width: 1800, height: 1200),
            "com.google.Chrome.app.pommaclcbfghclhalboakcipcmmndhcj": AppDefaultGeometry(width: 1392, height: 1080),
        ],
        moveStepX: 50,
        moveStepY: 35,
        snapMarginX: 5,
        snapMarginY: 5,
        topMargin: 12,
        verticalShift: -5
    )

    // MARK: - Paths and loading

    /// `~/.config/windman/config.toml`, honouring `$XDG_CONFIG_HOME`.
    static var defaultPath: String {
        if let xdg = ProcessInfo.processInfo.environment["XDG_CONFIG_HOME"],
           xdg.hasPrefix("/"), !xdg.isEmpty {
            return "\(xdg)/windman/config.toml"
        }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return "\(home)/.config/windman/config.toml"
    }

    /// Loads and validates the config at `path`. A missing file is not an
    /// error: it yields the built-in defaults with source `.builtInDefaults`.
    /// A present-but-invalid file yields `.failure`; the caller logs it and
    /// falls back to `defaults`.
    static func load(at path: String) -> Result<LoadedConfig, ConfigError> {
        guard FileManager.default.fileExists(atPath: path) else {
            return .success(LoadedConfig(config: .defaults, source: .builtInDefaults))
        }
        let text: String
        do {
            text = try String(contentsOfFile: path, encoding: .utf8)
        } catch {
            return .failure(.io(path: path, reason: error.localizedDescription))
        }
        return TOMLParser.parse(text)
            .flatMap(decode)
            .map { LoadedConfig(config: $0, source: .file) }
    }

    // MARK: - Decoding a parsed document

    /// Sections present in the file override the built-in defaults:
    /// `[[bindings]]` replaces all bindings, any `[apps.…]` table replaces
    /// the whole app map, and scalar settings override individually.
    static func decode(_ document: TOMLDocument) -> Result<WindmanConfig, ConfigError> {
        var config = WindmanConfig.defaults

        for path in document.arrays.keys.sorted(by: { $0.joined(separator: ".") < $1.joined(separator: ".") })
            where path != ["bindings"] {
            return .failure(.validation(
                field: path.joined(separator: "."),
                message: "unknown array table (only [[bindings]] is supported)"
            ))
        }

        var decodedApps: [String: AppDefaultGeometry] = [:]
        var sawAppsTable = false

        for (path, table) in document.tables.sorted(by: { $0.key.joined(separator: ".") < $1.key.joined(separator: ".") }) {
            switch path {
            case []:
                if let key = table.keys.sorted().first {
                    return .failure(.validation(field: key, message: "unknown top-level key (use a table such as [move])"))
                }

            case ["move"]:
                for key in table.keys.sorted() {
                    switch key {
                    case "step_x":
                        switch intValue(table[key], field: "move.step_x").flatMap({ positive($0, field: "move.step_x") }) {
                        case .success(let value): config.moveStepX = value
                        case .failure(let error): return .failure(error)
                        }
                    case "step_y":
                        switch intValue(table[key], field: "move.step_y").flatMap({ positive($0, field: "move.step_y") }) {
                        case .success(let value): config.moveStepY = value
                        case .failure(let error): return .failure(error)
                        }
                    default:
                        return .failure(.validation(field: "move.\(key)", message: "unknown key (expected step_x or step_y)"))
                    }
                }

            case ["snap"]:
                for key in table.keys.sorted() {
                    switch key {
                    case "margin_x":
                        switch intValue(table[key], field: "snap.margin_x").flatMap({ nonNegative($0, field: "snap.margin_x") }) {
                        case .success(let value): config.snapMarginX = value
                        case .failure(let error): return .failure(error)
                        }
                    case "margin_y":
                        switch intValue(table[key], field: "snap.margin_y").flatMap({ nonNegative($0, field: "snap.margin_y") }) {
                        case .success(let value): config.snapMarginY = value
                        case .failure(let error): return .failure(error)
                        }
                    default:
                        return .failure(.validation(field: "snap.\(key)", message: "unknown key (expected margin_x or margin_y)"))
                    }
                }

            case ["default_geometry"]:
                for key in table.keys.sorted() {
                    switch key {
                    case "top_margin":
                        switch intValue(table[key], field: "default_geometry.top_margin")
                            .flatMap({ nonNegative($0, field: "default_geometry.top_margin") }) {
                        case .success(let value): config.topMargin = value
                        case .failure(let error): return .failure(error)
                        }
                    case "vertical_shift":
                        switch intValue(table[key], field: "default_geometry.vertical_shift") {
                        case .success(let value): config.verticalShift = value
                        case .failure(let error): return .failure(error)
                        }
                    default:
                        return .failure(.validation(field: "default_geometry.\(key)", message: "unknown key (expected top_margin or vertical_shift)"))
                    }
                }

            case let appPath where appPath.count == 2 && appPath[0] == "apps":
                let bundleIdentifier = appPath[1]
                sawAppsTable = true
                switch decodeApp(bundleIdentifier: bundleIdentifier, table: table) {
                case .failure(let error):
                    return .failure(error)
                case .success(let geometry):
                    decodedApps[bundleIdentifier] = geometry
                }

            default:
                return .failure(.validation(
                    field: path.joined(separator: "."),
                    message: "unknown table (expected [move], [snap], [default_geometry] or [apps.\"<bundle.id>\"])"
                ))
            }
        }
        if sawAppsTable {
            config.apps = decodedApps
        }

        if let bindingTables = document.arrays[["bindings"]] {
            switch decodeBindings(bindingTables) {
            case .failure(let error):
                return .failure(error)
            case .success(let bindings):
                config.bindings = bindings
            }
        }

        return .success(config)
    }

    private static func decodeApp(
        bundleIdentifier: String,
        table: [String: TOMLValue]
    ) -> Result<AppDefaultGeometry, ConfigError> {
        let field = "apps.\(bundleIdentifier)"
        for key in table.keys.sorted() where !["width", "height", "offset_x", "offset_y"].contains(key) {
            return .failure(.validation(field: "\(field).\(key)", message: "unknown key (expected width, height, offset_x or offset_y)"))
        }
        guard let widthValue = table["width"] else {
            return .failure(.validation(field: "\(field).width", message: "missing required width"))
        }
        guard let heightValue = table["height"] else {
            return .failure(.validation(field: "\(field).height", message: "missing required height"))
        }
        return intValue(widthValue, field: "\(field).width")
            .flatMap { positive($0, field: "\(field).width") }
            .flatMap { width in
                intValue(heightValue, field: "\(field).height")
                    .flatMap { positive($0, field: "\(field).height") }
                    .map { height in (width, height) }
            }
            .flatMap { width, height in
                optionalInt(table["offset_x"], field: "\(field).offset_x")
                    .flatMap { offsetX in
                        optionalInt(table["offset_y"], field: "\(field).offset_y")
                            .map { offsetY in
                                AppDefaultGeometry(width: width, height: height, offsetX: offsetX, offsetY: offsetY)
                            }
                    }
            }
    }

    private static func decodeBindings(
        _ tables: [[String: TOMLValue]]
    ) -> Result<[KeyBinding], ConfigError> {
        var bindings: [KeyBinding] = []
        var seenCombos: [KeyCombo: String] = [:]

        for (index, table) in tables.enumerated() {
            let field = "bindings[\(index)]"
            for key in table.keys.sorted() where !["combo", "action", "bundle_id"].contains(key) {
                return .failure(.validation(field: "\(field).\(key)", message: "unknown key (expected combo, action or bundle_id)"))
            }
            guard let comboValue = table["combo"] else {
                return .failure(.validation(field: "\(field).combo", message: "missing required combo"))
            }
            guard let actionValue = table["action"] else {
                return .failure(.validation(field: "\(field).action", message: "missing required action"))
            }
            let comboText: String
            let actionText: String
            switch stringValue(comboValue, field: "\(field).combo") {
            case .failure(let error): return .failure(error)
            case .success(let value): comboText = value
            }
            switch stringValue(actionValue, field: "\(field).action") {
            case .failure(let error): return .failure(error)
            case .success(let value): actionText = value
            }

            let bundleIdentifier = table["bundle_id"].flatMap { value -> String? in
                if case .string(let text) = value { return text }
                return nil
            }
            if table["bundle_id"] != nil, bundleIdentifier == nil {
                return .failure(.validation(field: "\(field).bundle_id", message: "expected a quoted string"))
            }

            let action: HotkeyAction
            switch actionText {
            case "focus_app":
                guard let bundleIdentifier, !bundleIdentifier.isEmpty else {
                    return .failure(.validation(field: "\(field).bundle_id", message: "focus_app requires a non-empty bundle_id"))
                }
                action = .focusApplication(bundleIdentifier: bundleIdentifier)
            case "move_left": action = .moveLeft
            case "move_right": action = .moveRight
            case "move_up": action = .moveUp
            case "move_down": action = .moveDown
            case "snap_left": action = .snapLeft
            case "snap_right": action = .snapRight
            case "snap_top": action = .snapTop
            case "snap_bottom": action = .snapBottom
            case "toggle_maximize": action = .toggleMaximize
            case "center_window": action = .centerWindow
            case "apply_default_geometry": action = .applyDefaultGeometry
            default:
                return .failure(.validation(
                    field: "\(field).action",
                    message: "unknown action \"\(actionText)\" (expected focus_app, move_*, snap_*, toggle_maximize, center_window or apply_default_geometry)"
                ))
            }
            if bundleIdentifier != nil, actionText != "focus_app" {
                return .failure(.validation(field: "\(field).bundle_id", message: "bundle_id is only valid for focus_app"))
            }

            let combo: KeyCombo
            switch KeyCombo.parse(comboText) {
            case .failure(let error):
                return .failure(.validation(field: "\(field).combo", message: "\(error)"))
            case .success(let parsed):
                combo = parsed
            }
            if let existing = seenCombos[combo] {
                return .failure(.validation(
                    field: "\(field).combo",
                    message: "duplicate key combination \"\(comboText)\" conflicts with \"\(existing)\""
                ))
            }
            seenCombos[combo] = comboText
            bindings.append(KeyBinding(comboText: comboText, combo: combo, action: action))
        }

        return .success(bindings)
    }

    // MARK: - Scalar helpers

    private static func intValue(_ value: TOMLValue?, field: String) -> Result<Int, ConfigError> {
        guard let value else {
            return .failure(.validation(field: field, message: "missing value"))
        }
        guard case .integer(let int) = value else {
            return .failure(.validation(field: field, message: "expected an integer"))
        }
        return .success(int)
    }

    private static func optionalInt(_ value: TOMLValue?, field: String) -> Result<Int, ConfigError> {
        guard let value else {
            return .success(0)
        }
        return intValue(value, field: field)
    }

    private static func stringValue(_ value: TOMLValue, field: String) -> Result<String, ConfigError> {
        guard case .string(let text) = value else {
            return .failure(.validation(field: field, message: "expected a quoted string"))
        }
        return .success(text)
    }

    private static func positive(_ value: Int, field: String) -> Result<Int, ConfigError> {
        value > 0
            ? .success(value)
            : .failure(.validation(field: field, message: "expected a positive integer, got \(value)"))
    }

    private static func nonNegative(_ value: Int, field: String) -> Result<Int, ConfigError> {
        value >= 0
            ? .success(value)
            : .failure(.validation(field: field, message: "expected a non-negative integer, got \(value)"))
    }
}

private extension KeyBinding {
    init(comboText: String, action: HotkeyAction) {
        switch KeyCombo.parse(comboText) {
        case .success(let combo):
            self.init(comboText: comboText, combo: combo, action: action)
        case .failure(let error):
            preconditionFailure("built-in binding \"\(comboText)\" is invalid: \(error)")
        }
    }
}

enum ConfigSource: Equatable {
    case file
    case builtInDefaults
}

struct LoadedConfig {
    let config: WindmanConfig
    let source: ConfigSource
}
