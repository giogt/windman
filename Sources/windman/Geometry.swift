import CoreGraphics

/// Mapping between Cocoa's bottom-left global coordinates and Accessibility's
/// top-left global coordinates (anchored to the primary display).
struct ScreenGeometry: Equatable {
    let primaryFrame: CGRect
    let visibleFrameCocoa: CGRect

    var visibleFrameAX: CGRect {
        cocoaToAX(visibleFrameCocoa)
    }

    /// Full screen frame in AX coordinates.
    func cocoaToAX(_ rect: CGRect) -> CGRect {
        CGRect(
            x: rect.minX - primaryFrame.minX,
            y: primaryFrame.maxY - rect.maxY,
            width: rect.width,
            height: rect.height
        )
    }

    func axToCocoa(_ rect: CGRect) -> CGRect {
        CGRect(
            x: rect.minX + primaryFrame.minX,
            y: primaryFrame.maxY - rect.maxY,
            width: rect.width,
            height: rect.height
        )
    }
}

enum SnapEdge: Equatable {
    case left, right, top, bottom
}

/// Pure window-frame calculations in Accessibility (top-left origin)
/// coordinates. No AppKit/AX access happens here, so every formula is
/// unit-testable.
enum WindowGeometry {
    static let frameTolerance: CGFloat = 2.0

    static func maximizedFrame(in visibleFrame: CGRect) -> CGRect {
        visibleFrame
    }

    /// Move by a delta, keeping size. No clamping, matching Hammerspoon's
    /// `win:setFrame` behaviour for the move bindings.
    static func movedFrame(_ frame: CGRect, dx: CGFloat, dy: CGFloat) -> CGRect {
        CGRect(x: frame.minX + dx, y: frame.minY + dy, width: frame.width, height: frame.height)
    }

    /// Align one edge of the window to the corresponding screen edge,
    /// keeping size (Hammerspoon snap bindings).
    static func snappedFrame(
        _ frame: CGRect,
        edge: SnapEdge,
        in visibleFrame: CGRect,
        marginX: CGFloat,
        marginY: CGFloat
    ) -> CGRect {
        switch edge {
        case .left:
            return CGRect(x: visibleFrame.minX + marginX, y: frame.minY,
                          width: frame.width, height: frame.height)
        case .right:
            return CGRect(x: visibleFrame.minX + visibleFrame.width - frame.width - marginX,
                          y: frame.minY, width: frame.width, height: frame.height)
        case .top:
            return CGRect(x: frame.minX, y: visibleFrame.minY + marginY,
                          width: frame.width, height: frame.height)
        case .bottom:
            return CGRect(x: frame.minX,
                          y: visibleFrame.minY + visibleFrame.height - frame.height - marginY,
                          width: frame.width, height: frame.height)
        }
    }

    /// Centre keeping the window's size, shifted vertically by `verticalOffset`
    /// points (negative moves up), clamped inside the visible frame.
    static func centeredFrame(
        windowSize: CGSize,
        in visibleFrame: CGRect,
        verticalOffset: CGFloat
    ) -> CGRect {
        let width = max(0, windowSize.width)
        let height = max(0, windowSize.height)

        let proposedX = visibleFrame.minX + (visibleFrame.width - width) / 2
        let proposedY = visibleFrame.minY + (visibleFrame.height - height) / 2 + verticalOffset

        return CGRect(
            x: clampedOrigin(proposedX, span: width, lowerBound: visibleFrame.minX, length: visibleFrame.width),
            y: clampedOrigin(proposedY, span: height, lowerBound: visibleFrame.minY, length: visibleFrame.height),
            width: width,
            height: height
        )
    }

    /// Port of Hammerspoon's `setWindowFrame`: centre a window of the given
    /// dimensions on the screen, shift it vertically, clamp it to the screen
    /// (respecting a top margin below the menu bar), pin windows at least as
    /// tall as the screen minus the top margin to the top, then apply the
    /// per-app offset.
    static func defaultGeometryFrame(
        dimensions: CGSize,
        offset: CGPoint,
        in visibleFrame: CGRect,
        topMargin: CGFloat,
        verticalShift: CGFloat
    ) -> CGRect {
        var x = visibleFrame.minX + (visibleFrame.width - dimensions.width) / 2
        var y = visibleFrame.minY + (visibleFrame.height - dimensions.height) / 2 + verticalShift

        x = max(x, visibleFrame.minX)
        y = max(y, visibleFrame.minY + topMargin)
        if dimensions.height >= visibleFrame.height - topMargin {
            y = visibleFrame.minY
        }

        return CGRect(
            x: x + offset.x,
            y: y + offset.y,
            width: dimensions.width,
            height: dimensions.height
        )
    }

    static func framesApproximatelyEqual(
        _ lhs: CGRect,
        _ rhs: CGRect,
        tolerance: CGFloat = frameTolerance
    ) -> Bool {
        abs(lhs.minX - rhs.minX) <= tolerance
            && abs(lhs.minY - rhs.minY) <= tolerance
            && abs(lhs.width - rhs.width) <= tolerance
            && abs(lhs.height - rhs.height) <= tolerance
    }

    private static func clampedOrigin(
        _ proposed: CGFloat,
        span: CGFloat,
        lowerBound: CGFloat,
        length: CGFloat
    ) -> CGFloat {
        guard span < length else {
            return lowerBound
        }
        return clamp(proposed, lower: lowerBound, upper: lowerBound + length - span)
    }

    private static func clamp(_ value: CGFloat, lower: CGFloat, upper: CGFloat) -> CGFloat {
        min(max(value, lower), upper)
    }
}
