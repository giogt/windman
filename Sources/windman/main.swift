import AppKit
import Darwin
import Foundation

private func printUsage(toError: Bool) {
    let text = """
    windman — keyboard-driven window management daemon

    Usage: windman [--config <path>]

      --config <path>   Config file path (default: ~/.config/windman/config.toml,
                        honouring $XDG_CONFIG_HOME)
      -h, --help        Show this help

    """
    if toError {
        fputs(text, stderr)
    } else {
        print(text, terminator: "")
    }
}

var configPath = WindmanConfig.defaultPath
var arguments = CommandLine.arguments.dropFirst().makeIterator()
while let argument = arguments.next() {
    switch argument {
    case "--config":
        guard let path = arguments.next() else {
            fputs("windman: --config requires a path\n", stderr)
            exit(EXIT_FAILURE)
        }
        configPath = path
    case "-h", "--help":
        printUsage(toError: false)
        exit(EXIT_SUCCESS)
    default:
        fputs("windman: unknown argument \"\(argument)\"\n", stderr)
        printUsage(toError: true)
        exit(EXIT_FAILURE)
    }
}

let application = NSApplication.shared
_ = application.setActivationPolicy(.accessory)

// Config: missing file -> built-in defaults; invalid file -> log the error
// and fall back to built-in defaults. Either way the daemon keeps running.
let config: WindmanConfig
switch WindmanConfig.load(at: configPath) {
case .success(let loaded):
    config = loaded.config
    if loaded.source == .builtInDefaults {
        windmanLog("no config file at \(configPath); using built-in defaults")
    } else {
        windmanLog("loaded config from \(configPath)")
    }
case .failure(let error):
    windmanLog("\(error); falling back to built-in defaults")
    config = .defaults
}

let engine = WindowEngine()

let hotkeyManager: HotkeyManager
switch HotkeyManager.create() {
case .failure(let error):
    windmanLog("\(error); exiting")
    exit(EXIT_FAILURE)
case .success(let manager):
    hotkeyManager = manager
}

var registeredHotkeyCount = 0
for (index, binding) in config.bindings.enumerated() {
    let id = UInt32(index + 1)
    let result = hotkeyManager.register(binding.combo, id: id) {
        engine.perform(binding.action, config: config)
            .logFailure(context: "action for \(binding.comboText)")
    }
    switch result {
    case .success:
        registeredHotkeyCount += 1
    case .failure(let error):
        windmanLog("\(error) (binding \(binding.comboText))")
    }
}

let authorization = AccessibilityPermission.authorizationAtStartup()
windmanLog(
    AccessibilityPermission.startupMessage(
        authorization: authorization,
        hotkeyCount: registeredHotkeyCount,
        appPath: Bundle.main.bundlePath
    )
)

if registeredHotkeyCount == 0 {
    windmanLog("no hotkeys were registered; check for conflicting shortcuts or an empty bindings list")
}

withExtendedLifetime(hotkeyManager) {
    withExtendedLifetime(engine) {
        application.run()
    }
}
