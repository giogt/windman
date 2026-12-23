import ApplicationServices
import Darwin
import Foundation

/// How macOS exposes the legacy Accessibility permission and the newer,
/// app-scoped System & App Protection Override permission.
enum AccessibilityPermissionModel: Equatable {
    case legacy(settingName: String)
    case systemAndAppProtectionOverride

    static var current: AccessibilityPermissionModel {
        if #available(macOS 27.3, *) {
            return .systemAndAppProtectionOverride
        }
        if #available(macOS 27.0, *) {
            return .legacy(settingName: "Device Control and Data Access")
        }
        return .legacy(settingName: "Accessibility")
    }

    var requiresManualGrant: Bool {
        self == .systemAndAppProtectionOverride
    }
}

enum AccessibilityAuthorization: Equatable {
    case full
    case partial
    case none
}

enum AccessibilityPermission {
    static func authorizationAtStartup() -> AccessibilityAuthorization {
        let model = AccessibilityPermissionModel.current
        if model.requiresManualGrant {
            // macOS 27.3 no longer shows a useful system prompt for this permission.
            return currentAuthorization()
        }

        let promptKey = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [promptKey: true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options) ? .full : .none
    }

    static func currentAuthorization() -> AccessibilityAuthorization {
        guard AccessibilityPermissionModel.current.requiresManualGrant else {
            return AXIsProcessTrusted() ? .full : .none
        }

        if hasFullControl() {
            return .full
        }
        // On macOS 27.3, AXIsProcessTrusted() is true when at least one app is allowed.
        return AXIsProcessTrusted() ? .partial : .none
    }

    static func canControl(bundleIdentifier: String?) -> Bool {
        guard AccessibilityPermissionModel.current.requiresManualGrant else {
            return AXIsProcessTrusted()
        }

        guard let key = ScopedAXConstants.targetBundleIdentifierKey else {
            return AXIsProcessTrusted()
        }
        guard let bundleIdentifier, !bundleIdentifier.isEmpty else {
            return hasFullControl()
        }
        let options = [key as String: bundleIdentifier] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    static func startupMessage(
        model: AccessibilityPermissionModel = .current,
        authorization: AccessibilityAuthorization,
        hotkeyCount: Int,
        appPath: String
    ) -> String {
        let prefix = "started with \(hotkeyCount) hotkey(s); "

        switch model {
        case .systemAndAppProtectionOverride:
            switch authorization {
            case .full:
                return prefix + "System & App Protection Override is granted for all apps"
            case .partial:
                return prefix
                    + "System & App Protection Override is granted for selected apps only; "
                    + "window actions work only on allowed apps. To allow all apps, add \(appPath) under "
                    + "Override System Protections in System Settings > Privacy & Security > "
                    + "System & App Protection Override."
            case .none:
                return prefix
                    + "System & App Protection Override is not granted. App switching works, but "
                    + "window actions need permission. Open System Settings > Privacy & Security > "
                    + "System & App Protection Override, click +, choose \(appPath), and select "
                    + "Override System Protections; then restart Windman."
            }

        case .legacy(let settingName):
            switch authorization {
            case .full:
                return prefix + "\(settingName) permission granted"
            case .partial, .none:
                return prefix
                    + "\(settingName) permission is not granted yet. App switching works, but window "
                    + "actions need permission in System Settings > Privacy & Security > \(settingName)."
            }
        }
    }

    static func controlDeniedMessage(
        model: AccessibilityPermissionModel = .current,
        appName: String,
        bundleIdentifier: String?
    ) -> String {
        let target: String
        if let bundleIdentifier, !bundleIdentifier.isEmpty {
            target = "\(appName) (\(bundleIdentifier))"
        } else {
            target = appName
        }

        switch model {
        case .systemAndAppProtectionOverride:
            return "Windman is not allowed to control \(target). Open System Settings > Privacy & "
                + "Security > System & App Protection Override, add Windman if needed, and allow it to "
                + "control \(appName) (or choose Override System Protections for all apps)."
        case .legacy(let settingName):
            return "\(settingName) permission is required to control \(target); enable Windman in "
                + "System Settings > Privacy & Security > \(settingName)"
        }
    }

    private static func hasFullControl() -> Bool {
        if let options = optionsForAllApplications() {
            return AXIsProcessTrustedWithOptions(options)
        }
        return AXIsProcessTrusted()
    }

    private static func optionsForAllApplications() -> CFDictionary? {
        guard let key = ScopedAXConstants.targetBundleIdentifierKey,
              let allApplications = ScopedAXConstants.allApplicationsTarget else {
            return nil
        }
        let options: [String: Any] = [key as String: allApplications]
        return options as CFDictionary
    }
}

/// Constants introduced in macOS 27.3. Resolve them at runtime so the project
/// still builds with older SDKs and runs on systems before macOS 27.3.
private enum ScopedAXConstants {
    static let targetBundleIdentifierKey = resolveStringConstant(
        "kAXTrustedCheckOptionTargetBundleIdentifier"
    )
    static let allApplicationsTarget = resolveStringConstant(
        "kAXTrustedCheckTargetAllApplications"
    )

    private static func resolveStringConstant(_ name: String) -> CFString? {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), name) else {
            return nil
        }
        return symbol.assumingMemoryBound(to: CFString.self).pointee
    }
}
