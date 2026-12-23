import AppKit

/// Focus-or-launch behaviour for `focus_app` bindings: activate the running
/// app (all its windows, as Hammerspoon's `hs.application.open` does for a
/// running app), otherwise launch it through `NSWorkspace`.
enum AppSwitcher {
    static func focusOrLaunchApplication(
        bundleIdentifier: String
    ) -> Result<Void, WindowError> {
        if let runningApp = NSWorkspace.shared.runningApplications.first(where: {
            $0.bundleIdentifier == bundleIdentifier && !$0.isTerminated
        }) {
            if runningApp.isHidden {
                runningApp.unhide()
            }
            return runningApp.activate(options: [.activateAllWindows])
                ? .success(())
                : .failure(.activationFailed(bundleIdentifier: bundleIdentifier))
        }

        guard let applicationURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else {
            return .failure(.appNotFound(bundleIdentifier: bundleIdentifier))
        }

        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: applicationURL, configuration: configuration) { _, error in
            if let error {
                // The launch is asynchronous; this completion handler is the
                // boundary where its failure is logged.
                windmanLog("could not launch \(bundleIdentifier): \(error.localizedDescription)")
            }
        }
        return .success(())
    }
}
