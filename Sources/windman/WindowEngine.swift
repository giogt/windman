import AppKit
import ApplicationServices
import CoreGraphics
import Darwin

@_silgen_name("_AXUIElementGetWindow")
private func windmanCopyWindowID(
    _ element: AXUIElement,
    _ windowID: UnsafeMutablePointer<CGWindowID>
) -> AXError

/// Window actions over Accessibility. Every operation returns
/// `Result<Void, WindowError>`; callers short-circuit with `flatMap` and the
/// hotkey dispatch in `main` logs any failure once.
final class WindowEngine {
    private struct RestoreState {
        let pid: pid_t
        let originalFrame: CGRect
        let maximizedFrame: CGRect
    }

    private struct WindowContext {
        let pid: pid_t
        let bundleIdentifier: String?
        let displayName: String
        let appElement: AXUIElement
        let windowElement: AXUIElement
        let windowID: CGWindowID?
    }

    private enum AXAttribute {
        static let enhancedUserInterface = "AXEnhancedUserInterface" as CFString
    }

    private var restoreStates: [CGWindowID: RestoreState] = [:]

    // MARK: - Dispatch

    func perform(_ action: HotkeyAction, config: WindmanConfig) -> Result<Void, WindowError> {
        switch action {
        case .focusApplication(let bundleIdentifier):
            return AppSwitcher.focusOrLaunchApplication(bundleIdentifier: bundleIdentifier)
        case .moveLeft:
            return move(dx: -CGFloat(config.moveStepX), dy: 0)
        case .moveRight:
            return move(dx: CGFloat(config.moveStepX), dy: 0)
        case .moveUp:
            return move(dx: 0, dy: -CGFloat(config.moveStepY))
        case .moveDown:
            return move(dx: 0, dy: CGFloat(config.moveStepY))
        case .snapLeft:
            return snap(edge: .left, config: config)
        case .snapRight:
            return snap(edge: .right, config: config)
        case .snapTop:
            return snap(edge: .top, config: config)
        case .snapBottom:
            return snap(edge: .bottom, config: config)
        case .toggleMaximize:
            return toggleMaximize()
        case .centerWindow:
            return center(config: config)
        case .applyDefaultGeometry:
            return applyDefaultGeometry(config: config)
        }
    }

    // MARK: - Window actions

    private func move(dx: CGFloat, dy: CGFloat) -> Result<Void, WindowError> {
        focusedWindowContext()
            .flatMap { context in
                self.readFrame(of: context).map { frame in
                    (context, WindowGeometry.movedFrame(frame, dx: dx, dy: dy))
                }
            }
            .flatMap { pair in self.setFrame(pair.1, of: pair.0) }
    }

    private func snap(edge: SnapEdge, config: WindmanConfig) -> Result<Void, WindowError> {
        focusedWindowContext()
            .flatMap { context in
                self.readFrame(of: context).flatMap { frame in
                    self.screenGeometry(forWindowFrame: frame).map { geometry in
                        (context, WindowGeometry.snappedFrame(
                            frame,
                            edge: edge,
                            in: geometry.visibleFrameAX,
                            marginX: CGFloat(config.snapMarginX),
                            marginY: CGFloat(config.snapMarginY)
                        ))
                    }
                }
            }
            .flatMap { pair in self.setFrame(pair.1, of: pair.0) }
    }

    private func center(config: WindmanConfig) -> Result<Void, WindowError> {
        focusedWindowContext()
            .flatMap { context in
                self.readFrame(of: context).flatMap { frame in
                    self.screenGeometry(forWindowFrame: frame).map { geometry in
                        (context, WindowGeometry.centeredFrame(
                            windowSize: frame.size,
                            in: geometry.visibleFrameAX,
                            verticalOffset: CGFloat(config.verticalShift)
                        ))
                    }
                }
            }
            .flatMap { pair in self.setFrame(pair.1, of: pair.0) }
    }

    /// Hammerspoon `alt+s`: apply the configured fixed dimensions (centred,
    /// with the per-app offset) for the frontmost app's bundle ID, or keep
    /// the window's current size and centre it when the app is unconfigured.
    private func applyDefaultGeometry(config: WindmanConfig) -> Result<Void, WindowError> {
        focusedWindowContext()
            .flatMap { context in
                self.readFrame(of: context).flatMap { frame in
                    self.screenGeometry(forWindowFrame: frame).map { geometry in
                        let appDefault = context.bundleIdentifier.flatMap { config.apps[$0] }
                        let dimensions = appDefault?.dimensions ?? frame.size
                        let offset = appDefault?.offset ?? .zero
                        return (context, WindowGeometry.defaultGeometryFrame(
                            dimensions: dimensions,
                            offset: offset,
                            in: geometry.visibleFrameAX,
                            topMargin: CGFloat(config.topMargin),
                            verticalShift: CGFloat(config.verticalShift)
                        ))
                    }
                }
            }
            .flatMap { pair in self.setFrame(pair.1, of: pair.0) }
    }

    private func toggleMaximize() -> Result<Void, WindowError> {
        focusedWindowContext().flatMap { context in
            guard let windowID = context.windowID else {
                return .failure(.missingWindowID)
            }
            return self.readFrame(of: context).flatMap { currentFrame in
                self.screenGeometry(forWindowFrame: currentFrame).flatMap { geometry in
                    let maximizedFrame = WindowGeometry.maximizedFrame(in: geometry.visibleFrameAX)

                    if let state = self.restoreStates[windowID] {
                        let belongsToWindow = state.pid == context.pid
                        let stillMaximized = WindowGeometry.framesApproximatelyEqual(
                            currentFrame, state.maximizedFrame
                        )
                        if belongsToWindow && stillMaximized {
                            return self.setFrame(state.originalFrame, of: context)
                                .map { self.restoreStates[windowID] = nil }
                        }
                        // Moved, resized, changed owner, or the ID was reused.
                        self.restoreStates.removeValue(forKey: windowID)
                    }

                    return self.setFrame(maximizedFrame, of: context).map {
                        self.restoreStates[windowID] = RestoreState(
                            pid: context.pid,
                            originalFrame: currentFrame,
                            maximizedFrame: maximizedFrame
                        )
                    }
                }
            }
        }
    }

    // MARK: - Context: frontmost app, focused window, screen

    private func focusedWindowContext() -> Result<WindowContext, WindowError> {
        guard let frontmostApp = NSWorkspace.shared.frontmostApplication else {
            return .failure(.noFrontmostApplication)
        }
        let displayName = frontmostApp.localizedName
            ?? frontmostApp.bundleIdentifier
            ?? "the frontmost application"

        guard AccessibilityPermission.canControl(bundleIdentifier: frontmostApp.bundleIdentifier) else {
            return .failure(.permissionDenied(message: AccessibilityPermission.controlDeniedMessage(
                appName: displayName,
                bundleIdentifier: frontmostApp.bundleIdentifier
            )))
        }

        let appElement = AXUIElementCreateApplication(frontmostApp.processIdentifier)
        var rawWindow: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(
            appElement,
            kAXFocusedWindowAttribute as CFString,
            &rawWindow
        )

        guard status == .success, let rawWindow, CFGetTypeID(rawWindow) == AXUIElementGetTypeID() else {
            if status == .apiDisabled {
                return .failure(.permissionDenied(message: AccessibilityPermission.controlDeniedMessage(
                    appName: displayName,
                    bundleIdentifier: frontmostApp.bundleIdentifier
                )))
            }
            if status == .success {
                return .failure(.noFocusedWindow(app: displayName))
            }
            return .failure(.axReadFailed(
                attribute: "AXFocusedWindow",
                status: status.rawValue
            ))
        }

        let windowElement = rawWindow as! AXUIElement
        return .success(WindowContext(
            pid: frontmostApp.processIdentifier,
            bundleIdentifier: frontmostApp.bundleIdentifier,
            displayName: displayName,
            appElement: appElement,
            windowElement: windowElement,
            windowID: windowID(of: windowElement)
        ))
    }

    /// Geometry of the screen containing the window (largest intersection,
    /// then the main screen), matching Hammerspoon's `win:screen()`.
    private func screenGeometry(forWindowFrame frameAX: CGRect) -> Result<ScreenGeometry, WindowError> {
        let screens = NSScreen.screens
        guard let primary = screens.first else {
            return .failure(.noScreen)
        }
        let primaryFrame = primary.frame
        let center = CGPoint(x: frameAX.midX, y: frameAX.midY)

        func axFrame(of screen: NSScreen) -> CGRect {
            ScreenGeometry(primaryFrame: primaryFrame, visibleFrameCocoa: screen.visibleFrame)
                .cocoaToAX(screen.frame)
        }

        let chosen = screens.first(where: { axFrame(of: $0).contains(center) })
            ?? screens.max(by: { lhs, rhs in
                intersectionArea(axFrame(of: lhs), frameAX) < intersectionArea(axFrame(of: rhs), frameAX)
            })
            ?? primary

        return .success(ScreenGeometry(
            primaryFrame: primaryFrame,
            visibleFrameCocoa: chosen.visibleFrame
        ))
    }

    private func intersectionArea(_ lhs: CGRect, _ rhs: CGRect) -> CGFloat {
        let intersection = lhs.intersection(rhs)
        return intersection.isNull ? 0 : intersection.width * intersection.height
    }

    private func windowID(of window: AXUIElement) -> CGWindowID? {
        var windowID: CGWindowID = 0
        guard windmanCopyWindowID(window, &windowID) == .success, windowID != 0 else {
            return nil
        }
        return windowID
    }

    // MARK: - AX frame access

    /// Applies position, then size, then position again (the final position
    /// corrects clamping performed while resizing), then reads the frame
    /// back and verifies it within tolerance. Chromium/Electron's
    /// `AXEnhancedUserInterface` is toggled off during the write.
    private func setFrame(_ frame: CGRect, of context: WindowContext) -> Result<Void, WindowError> {
        let wasEnabled = enhancedUserInterfaceEnabled(on: context.appElement)
        if wasEnabled == true {
            setEnhancedUserInterface(false, on: context.appElement)
        }
        defer {
            if wasEnabled == true {
                setEnhancedUserInterface(true, on: context.appElement)
            }
        }

        return applyFrame(frame, to: context.windowElement)
            .flatMap { _ in self.readFrame(of: context) }
            .flatMap { readBack -> Result<Void, WindowError> in
                WindowGeometry.framesApproximatelyEqual(readBack, frame)
                    ? .success(())
                    : .failure(.frameMismatch(wanted: frame, got: readBack))
            }
            .map { _ in self.clearRestoreState(for: context.windowID) }
    }

    private func applyFrame(_ frame: CGRect, to window: AXUIElement) -> Result<Void, WindowError> {
        var origin = frame.origin
        var size = frame.size
        guard let positionValue = AXValueCreate(.cgPoint, &origin) else {
            return .failure(.axValueCreationFailed(attribute: "AXPosition"))
        }
        guard let sizeValue = AXValueCreate(.cgSize, &size) else {
            return .failure(.axValueCreationFailed(attribute: "AXSize"))
        }
        return setAXValue(window, attribute: kAXPositionAttribute as CFString,
                          name: "AXPosition", value: positionValue)
            .flatMap { _ in
                self.setAXValue(window, attribute: kAXSizeAttribute as CFString,
                                name: "AXSize", value: sizeValue)
            }
            .flatMap { _ in
                self.setAXValue(window, attribute: kAXPositionAttribute as CFString,
                                name: "AXPosition", value: positionValue)
            }
    }

    private func readFrame(of context: WindowContext) -> Result<CGRect, WindowError> {
        readFrame(of: context.windowElement)
    }

    private func readFrame(of window: AXUIElement) -> Result<CGRect, WindowError> {
        copyAXValue(from: window, attribute: kAXPositionAttribute as CFString, name: "AXPosition")
            .flatMap { positionValue in
                self.copyAXValue(from: window, attribute: kAXSizeAttribute as CFString, name: "AXSize")
                    .map { (positionValue, $0) }
            }
            .flatMap { pair -> Result<CGRect, WindowError> in
                var origin = CGPoint.zero
                var size = CGSize.zero
                guard AXValueGetValue(pair.0, .cgPoint, &origin) else {
                    return .failure(.axDecodingFailed(attribute: "AXPosition"))
                }
                guard AXValueGetValue(pair.1, .cgSize, &size) else {
                    return .failure(.axDecodingFailed(attribute: "AXSize"))
                }
                return .success(CGRect(origin: origin, size: size))
            }
    }

    private func copyAXValue(
        from element: AXUIElement,
        attribute: CFString,
        name: String
    ) -> Result<AXValue, WindowError> {
        var rawValue: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, attribute, &rawValue)
        guard status == .success, let rawValue else {
            return .failure(.axReadFailed(attribute: name, status: status.rawValue))
        }
        guard CFGetTypeID(rawValue) == AXValueGetTypeID() else {
            return .failure(.axDecodingFailed(attribute: name))
        }
        return .success(rawValue as! AXValue)
    }

    private func setAXValue(
        _ element: AXUIElement,
        attribute: CFString,
        name: String,
        value: AXValue
    ) -> Result<Void, WindowError> {
        let status = AXUIElementSetAttributeValue(element, attribute, value)
        return status == .success
            ? .success(())
            : .failure(.axWriteFailed(attribute: name, status: status.rawValue))
    }

    private func clearRestoreState(for windowID: CGWindowID?) {
        guard let windowID else {
            return
        }
        restoreStates.removeValue(forKey: windowID)
    }

    // MARK: - Chromium / Electron compatibility

    private func enhancedUserInterfaceEnabled(on appElement: AXUIElement) -> Bool? {
        var rawValue: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(
            appElement,
            AXAttribute.enhancedUserInterface,
            &rawValue
        )
        guard status == .success,
              let rawValue,
              CFGetTypeID(rawValue) == CFBooleanGetTypeID() else {
            return nil
        }
        return CFBooleanGetValue((rawValue as! CFBoolean))
    }

    private func setEnhancedUserInterface(_ enabled: Bool, on appElement: AXUIElement) {
        let status = AXUIElementSetAttributeValue(
            appElement,
            AXAttribute.enhancedUserInterface,
            enabled ? kCFBooleanTrue : kCFBooleanFalse
        )
        if status != .success {
            windmanLog("could not set AXEnhancedUserInterface to \(enabled) (AXError \(status.rawValue))")
        }
    }
}
