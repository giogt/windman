import Darwin

/// Writes one diagnostic line to stderr (the LaunchAgent captures it in
/// `~/Library/Logs/windman/windman.err.log`). This is the boundary where
/// `Result` failures are turned into log output; core code returns errors.
func windmanLog(_ message: String) {
    fputs("windman: \(message)\n", stderr)
}
