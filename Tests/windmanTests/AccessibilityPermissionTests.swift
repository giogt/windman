import Testing
@testable import windman

@Suite("Accessibility permission guidance")
struct AccessibilityPermissionTests {
    private let overrideModel = AccessibilityPermissionModel.systemAndAppProtectionOverride

    @Test("macOS 27.3 full grant message reports all-app access")
    func overrideFullMessage() {
        let message = AccessibilityPermission.startupMessage(
            model: overrideModel,
            authorization: .full,
            hotkeyCount: 7,
            appPath: "/Applications/Windman.app"
        )

        #expect(message.contains("started with 7 hotkey(s)"))
        #expect(message.contains("System & App Protection Override is granted for all apps"))
    }

    @Test("macOS 27.3 partial grant explains selected-app limitation")
    func overridePartialMessage() {
        let message = AccessibilityPermission.startupMessage(
            model: overrideModel,
            authorization: .partial,
            hotkeyCount: 7,
            appPath: "/Applications/Windman.app"
        )

        #expect(message.contains("selected apps only"))
        #expect(message.contains("window actions work only on allowed apps"))
        #expect(message.contains("/Applications/Windman.app"))
        #expect(message.contains("Override System Protections"))
        #expect(message.contains("System & App Protection Override"))
    }

    @Test("macOS 27.3 missing grant gives manual setup steps")
    func overrideMissingMessage() {
        let message = AccessibilityPermission.startupMessage(
            model: overrideModel,
            authorization: .none,
            hotkeyCount: 7,
            appPath: "/Users/me/Applications/Windman.app"
        )

        #expect(message.contains("started with 7 hotkey(s)"))
        #expect(message.contains("System & App Protection Override is not granted"))
        #expect(message.contains("App switching works"))
        #expect(message.contains("click +"))
        #expect(message.contains("/Users/me/Applications/Windman.app"))
        #expect(message.contains("Override System Protections"))
        #expect(message.contains("restart Windman"))
        #expect(!message.contains("Accessibility"))
    }

    @Test("Legacy Accessibility messages keep their original wording")
    func legacyAccessibilityMessage() {
        let model = AccessibilityPermissionModel.legacy(settingName: "Accessibility")
        let missing = AccessibilityPermission.startupMessage(
            model: model,
            authorization: .none,
            hotkeyCount: 4,
            appPath: "/Applications/Windman.app"
        )
        let granted = AccessibilityPermission.startupMessage(
            model: model,
            authorization: .full,
            hotkeyCount: 4,
            appPath: "/Applications/Windman.app"
        )

        #expect(missing.contains("Accessibility permission is not granted yet"))
        #expect(missing.contains("Privacy & Security > Accessibility"))
        #expect(granted.contains("Accessibility permission granted"))
        #expect(!missing.contains("System & App Protection Override"))
    }

    @Test("macOS 27.0 through 27.2 messages use Device Control and Data Access")
    func intermediateLegacyMessage() {
        let model = AccessibilityPermissionModel.legacy(
            settingName: "Device Control and Data Access"
        )
        let message = AccessibilityPermission.startupMessage(
            model: model,
            authorization: .none,
            hotkeyCount: 1,
            appPath: "/Applications/Windman.app"
        )

        #expect(message.contains("Device Control and Data Access permission is not granted yet"))
        #expect(message.contains("Privacy & Security > Device Control and Data Access"))
    }

    @Test("macOS 27.3 per-app denial names the app and the correct settings pane")
    func overrideControlDeniedMessage() {
        let message = AccessibilityPermission.controlDeniedMessage(
            model: overrideModel,
            appName: "Terminal",
            bundleIdentifier: "com.apple.Terminal"
        )

        #expect(message.contains("Terminal"))
        #expect(message.contains("com.apple.Terminal"))
        #expect(message.contains("System & App Protection Override"))
        #expect(message.contains("Override System Protections"))
        #expect(message.contains("add Windman if needed"))
        #expect(!message.contains("Accessibility"))
    }

    @Test("Legacy per-app denial names the legacy permission")
    func legacyControlDeniedMessage() {
        let message = AccessibilityPermission.controlDeniedMessage(
            model: .legacy(settingName: "Accessibility"),
            appName: "Terminal",
            bundleIdentifier: "com.apple.Terminal"
        )

        #expect(message.contains("Accessibility permission is required"))
        #expect(message.contains("Terminal (com.apple.Terminal)"))
        #expect(message.contains("Privacy & Security > Accessibility"))
        #expect(!message.contains("System & App Protection Override"))
    }

    @Test("Denial message tolerates a missing bundle identifier")
    func controlDeniedWithoutBundleIdentifier() {
        let message = AccessibilityPermission.controlDeniedMessage(
            model: overrideModel,
            appName: "Unknown App",
            bundleIdentifier: nil
        )

        #expect(message.contains("Unknown App"))
        #expect(message.contains("control Unknown App. Open"))
    }
}
