import Foundation
import Testing
@testable import windman

@Suite("Config decoding")
struct ConfigTests {
    @Test("Sections present in the file override the built-in defaults")
    func overrides() {
        let text = """
        [[bindings]]
        combo = "alt+j"
        action = "focus_app"
        bundle_id = "dev.zed.Zed"

        [[bindings]]
        combo = "alt+m"
        action = "toggle_maximize"

        [apps."com.example.App"]
        width = 1200
        height = 900
        offset_y = -10

        [move]
        step_x = 10

        [snap]
        margin_y = 8

        [default_geometry]
        vertical_shift = 20
        """
        let config = decodeOrFail(text)

        #expect(config.bindings.count == 2)
        #expect(config.bindings.first?.action == .focusApplication(bundleIdentifier: "dev.zed.Zed"))
        #expect(config.bindings.last?.action == .toggleMaximize)

        #expect(config.apps.count == 1)
        #expect(config.apps["com.example.App"] == AppDefaultGeometry(width: 1200, height: 900, offsetX: 0, offsetY: -10))

        #expect(config.moveStepX == 10)
        #expect(config.moveStepY == WindmanConfig.defaults.moveStepY)
        #expect(config.snapMarginX == WindmanConfig.defaults.snapMarginX)
        #expect(config.snapMarginY == 8)
        #expect(config.topMargin == WindmanConfig.defaults.topMargin)
        #expect(config.verticalShift == 20)
    }

    @Test("A file with only one setting keeps the other defaults")
    func partialFileKeepsDefaults() {
        let config = decodeOrFail("[move]\nstep_x = 10")
        #expect(config.moveStepX == 10)
        #expect(config.bindings == WindmanConfig.defaults.bindings)
        #expect(config.apps == WindmanConfig.defaults.apps)
    }

    @Test("Rejects duplicate key combinations")
    func duplicateCombo() {
        expectInvalid("""
        [[bindings]]
        combo = "alt+j"
        action = "toggle_maximize"

        [[bindings]]
        combo = "alt+J"
        action = "center_window"
        """, messageContains: "duplicate")
    }

    @Test("Rejects focus_app without a bundle_id and other actions with one")
    func bundleIDRules() {
        expectInvalid("""
        [[bindings]]
        combo = "alt+j"
        action = "focus_app"
        """, messageContains: "bundle_id")

        expectInvalid("""
        [[bindings]]
        combo = "alt+j"
        action = "move_left"
        bundle_id = "com.example.App"
        """, messageContains: "bundle_id")
    }

    @Test("Rejects unknown actions, keys and tables")
    func unknownNames() {
        expectInvalid("""
        [[bindings]]
        combo = "alt+j"
        action = "explode"
        """, messageContains: "unknown action")

        expectInvalid("[move]\nspeed = 5", messageContains: "unknown key")
        expectInvalid("[bogus]\nx = 1", messageContains: "unknown table")
        expectInvalid("bogus = 1", messageContains: "unknown top-level key")
    }

    @Test("Rejects invalid combos reported through KeyCombo parsing")
    func invalidCombo() {
        expectInvalid("""
        [[bindings]]
        combo = "alt+banana"
        action = "move_left"
        """, messageContains: "unknown key")
    }

    @Test("Rejects per-app geometry with missing or non-positive dimensions")
    func invalidAppGeometry() {
        expectInvalid("""
        [apps."com.example.App"]
        width = 1200
        """, messageContains: "height")

        expectInvalid("""
        [apps."com.example.App"]
        width = 0
        height = 900
        """, messageContains: "positive")

        expectInvalid("""
        [apps."com.example.App"]
        width = "wide"
        height = 900
        """, messageContains: "integer")
    }

    @Test("Missing config file yields the built-in defaults")
    func missingFileUsesDefaults() {
        switch WindmanConfig.load(at: "/nonexistent/windman-tests/config.toml") {
        case .failure(let error):
            Issue.record("expected success, got \(error)")
        case .success(let loaded):
            #expect(loaded.source == .builtInDefaults)
            #expect(loaded.config == WindmanConfig.defaults)
        }
    }

    @Test("The shipped example config decodes exactly to the built-in defaults")
    func exampleConfigMatchesDefaults() {
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // Tests/windmanTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // package root
        let examplePath = packageRoot.appendingPathComponent("config.example.toml").path

        switch WindmanConfig.load(at: examplePath) {
        case .failure(let error):
            Issue.record("expected success loading \(examplePath), got \(error)")
        case .success(let loaded):
            #expect(loaded.source == .file)
            #expect(loaded.config == WindmanConfig.defaults)
        }
    }

    @Test("Built-in defaults mirror the Hammerspoon configuration")
    func defaultsMirrorHammerspoon() {
        let defaults = WindmanConfig.defaults

        #expect(defaults.apps.count == 21)
        #expect(defaults.apps["com.google.Chrome"] == AppDefaultGeometry(width: 2100, height: 1325))
        #expect(defaults.apps["com.apple.MobileSMS"] == AppDefaultGeometry(width: 1392, height: 1080))
        #expect(defaults.apps["com.superlogical.rex"] == AppDefaultGeometry(width: 1480, height: 980))

        #expect(defaults.bindings.count == 17)
        #expect(defaults.bindings.contains {
            $0.comboText == "alt+s" && $0.action == .applyDefaultGeometry
        })
        #expect(defaults.bindings.contains {
            $0.comboText == "ctrl+alt+Left" && $0.action == .snapLeft
        })
        #expect(defaults.bindings.contains {
            $0.comboText == "ctrl+alt+cmd+Right" && $0.action == .moveRight
        })

        #expect(defaults.moveStepX == 50 && defaults.moveStepY == 35)
        #expect(defaults.snapMarginX == 5 && defaults.snapMarginY == 5)
        #expect(defaults.topMargin == 12 && defaults.verticalShift == -5)
    }

    // MARK: - Helpers

    private func decodeOrFail(_ text: String) -> WindmanConfig {
        switch TOMLParser.parse(text).flatMap(WindmanConfig.decode) {
        case .success(let config):
            return config
        case .failure(let error):
            Issue.record("expected decode success, got \(error)")
            return .defaults
        }
    }

    private func expectInvalid(_ text: String, messageContains needle: String) {
        switch TOMLParser.parse(text).flatMap(WindmanConfig.decode) {
        case .success:
            Issue.record("expected validation failure containing \"\(needle)\", got success")
        case .failure(let error):
            #expect(error.description.contains(needle))
        }
    }
}
