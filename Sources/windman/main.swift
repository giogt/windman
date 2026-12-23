import AppKit
import Darwin

let application = NSApplication.shared
_ = application.setActivationPolicy(.accessory)

// Placeholder replaced once config/hotkeys/engine land.
windmanLog("starting (scaffold)")
application.run()
