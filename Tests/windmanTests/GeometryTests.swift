import CoreGraphics
import Testing
@testable import windman

@Suite("Window geometry")
struct GeometryTests {
    private let accuracy: CGFloat = 0.001

    // MARK: - Coordinate conversion

    @Test("Cocoa visible frame converts to top-left AX coordinates")
    func cocoaVisibleFrameConversion() {
        let geometry = ScreenGeometry(
            primaryFrame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            visibleFrameCocoa: CGRect(x: 0, y: 25, width: 1440, height: 850)
        )

        expectRect(geometry.visibleFrameAX, CGRect(x: 0, y: 25, width: 1440, height: 850))
    }

    @Test("Cocoa to AX conversion round-trips")
    func coordinateConversionRoundTrip() {
        let geometry = ScreenGeometry(
            primaryFrame: CGRect(x: 0, y: 0, width: 1728, height: 1117),
            visibleFrameCocoa: CGRect(x: 0, y: 70, width: 1728, height: 1000)
        )
        let cocoaRect = CGRect(x: 120, y: 200, width: 800, height: 500)

        let axRect = geometry.cocoaToAX(cocoaRect)
        expectRect(axRect, CGRect(x: 120, y: 417, width: 800, height: 500))
        expectRect(geometry.axToCocoa(axRect), cocoaRect)
    }

    @Test("Maximized frame fills the visible frame")
    func maximizedFrame() {
        let visibleFrameAX = CGRect(x: 0, y: 25, width: 1440, height: 850)
        let maximized = WindowGeometry.maximizedFrame(in: visibleFrameAX)

        expectRect(maximized, visibleFrameAX)
    }

    // MARK: - Move and snap (Hammerspoon parity)

    @Test("Move translates the origin and keeps the size")
    func movedFrame() {
        let frame = CGRect(x: 100, y: 200, width: 800, height: 600)

        expectRect(
            WindowGeometry.movedFrame(frame, dx: -50, dy: 35),
            CGRect(x: 50, y: 235, width: 800, height: 600)
        )
        expectRect(
            WindowGeometry.movedFrame(frame, dx: 50, dy: -35),
            CGRect(x: 150, y: 165, width: 800, height: 600)
        )
    }

    @Test("Snap aligns each edge to the screen edge plus margin, keeping size")
    func snappedFrames() {
        let visible = CGRect(x: 0, y: 25, width: 1000, height: 700)
        let frame = CGRect(x: 300, y: 300, width: 400, height: 300)

        expectRect(
            WindowGeometry.snappedFrame(frame, edge: .left, in: visible, marginX: 5, marginY: 5),
            CGRect(x: 5, y: 300, width: 400, height: 300)
        )
        expectRect(
            WindowGeometry.snappedFrame(frame, edge: .right, in: visible, marginX: 5, marginY: 5),
            CGRect(x: 595, y: 300, width: 400, height: 300)
        )
        expectRect(
            WindowGeometry.snappedFrame(frame, edge: .top, in: visible, marginX: 5, marginY: 5),
            CGRect(x: 300, y: 30, width: 400, height: 300)
        )
        expectRect(
            WindowGeometry.snappedFrame(frame, edge: .bottom, in: visible, marginX: 5, marginY: 5),
            CGRect(x: 300, y: 420, width: 400, height: 300)
        )
    }

    // MARK: - Centering (keep size)

    @Test("Centered frame keeps window size and centers both axes")
    func centeredFrame() {
        let visibleFrameAX = CGRect(x: 100, y: 50, width: 1000, height: 700)
        let centered = WindowGeometry.centeredFrame(
            windowSize: CGSize(width: 400, height: 300),
            in: visibleFrameAX,
            verticalOffset: 0
        )

        expectRect(centered, CGRect(x: 400, y: 250, width: 400, height: 300))
    }

    @Test("Negative vertical offset moves the window upward, positive downward")
    func centeredFrameOffsets() {
        let visibleFrameAX = CGRect(x: 0, y: 25, width: 1000, height: 700)
        let windowSize = CGSize(width: 400, height: 300)

        // Geometric center Y is 25 + (700 - 300) / 2 = 225.
        expectRect(
            WindowGeometry.centeredFrame(windowSize: windowSize, in: visibleFrameAX, verticalOffset: -30),
            CGRect(x: 300, y: 195, width: 400, height: 300)
        )
        expectRect(
            WindowGeometry.centeredFrame(windowSize: windowSize, in: visibleFrameAX, verticalOffset: 25),
            CGRect(x: 300, y: 250, width: 400, height: 300)
        )
    }

    @Test("Centered frame clamps inside the visible frame")
    func centeredFrameClamping() {
        let visibleFrameAX = CGRect(x: 0, y: 25, width: 1000, height: 700)
        let windowSize = CGSize(width: 400, height: 300)

        expectRect(
            WindowGeometry.centeredFrame(windowSize: windowSize, in: visibleFrameAX, verticalOffset: -10_000),
            CGRect(x: 300, y: 25, width: 400, height: 300)
        )
        expectRect(
            WindowGeometry.centeredFrame(windowSize: windowSize, in: visibleFrameAX, verticalOffset: 10_000),
            CGRect(x: 300, y: 425, width: 400, height: 300)
        )
    }

    // MARK: - Default geometry (Hammerspoon setWindowFrame port)

    @Test("Default geometry centers the dimensions with the vertical shift")
    func defaultGeometryCentering() {
        let visible = CGRect(x: 0, y: 25, width: 1000, height: 700)
        let frame = WindowGeometry.defaultGeometryFrame(
            dimensions: CGSize(width: 400, height: 300),
            offset: .zero,
            in: visible,
            topMargin: 12,
            verticalShift: -5
        )

        // x = (1000 - 400) / 2 = 300; y = 25 + (700 - 300) / 2 - 5 = 220.
        expectRect(frame, CGRect(x: 300, y: 220, width: 400, height: 300))
    }

    @Test("Default geometry applies the per-app offset after clamping")
    func defaultGeometryOffset() {
        let visible = CGRect(x: 0, y: 25, width: 1000, height: 700)
        let frame = WindowGeometry.defaultGeometryFrame(
            dimensions: CGSize(width: 400, height: 300),
            offset: CGPoint(x: 10, y: -5),
            in: visible,
            topMargin: 12,
            verticalShift: -5
        )

        expectRect(frame, CGRect(x: 310, y: 215, width: 400, height: 300))
    }

    @Test("Default geometry clamps below the top margin")
    func defaultGeometryTopClamp() {
        let visible = CGRect(x: 0, y: 25, width: 1000, height: 700)
        let frame = WindowGeometry.defaultGeometryFrame(
            dimensions: CGSize(width: 400, height: 300),
            offset: .zero,
            in: visible,
            topMargin: 12,
            verticalShift: -500
        )

        expectRect(frame, CGRect(x: 300, y: 37, width: 400, height: 300))
    }

    @Test("Default geometry clamps to the left screen edge for oversized widths")
    func defaultGeometryLeftClamp() {
        let visible = CGRect(x: 0, y: 25, width: 1000, height: 700)
        let frame = WindowGeometry.defaultGeometryFrame(
            dimensions: CGSize(width: 1200, height: 300),
            offset: .zero,
            in: visible,
            topMargin: 12,
            verticalShift: 0
        )

        expectRect(frame, CGRect(x: 0, y: 225, width: 1200, height: 300))
    }

    @Test("Default geometry pins screen-tall windows to the top")
    func defaultGeometryTallPinning() {
        let visible = CGRect(x: 0, y: 25, width: 1000, height: 700)
        // 695 >= 700 - 12, so y is pinned to visible.minY (25), not minY + topMargin.
        let frame = WindowGeometry.defaultGeometryFrame(
            dimensions: CGSize(width: 400, height: 695),
            offset: .zero,
            in: visible,
            topMargin: 12,
            verticalShift: -5
        )

        expectRect(frame, CGRect(x: 300, y: 25, width: 400, height: 695))
    }

    // MARK: - Frame comparison

    @Test("Approximate frame comparison uses tolerance")
    func approximateFrameComparison() {
        let reference = CGRect(x: 100, y: 200, width: 500, height: 400)

        #expect(WindowGeometry.framesApproximatelyEqual(
            reference,
            CGRect(x: 101.5, y: 198.5, width: 501.5, height: 398.5)
        ))
        #expect(!WindowGeometry.framesApproximatelyEqual(
            reference,
            CGRect(x: 102.5, y: 200, width: 500, height: 400)
        ))
    }

    // MARK: - Helpers

    private func expectRect(_ actual: CGRect, _ expected: CGRect) {
        #expect(abs(actual.minX - expected.minX) <= accuracy)
        #expect(abs(actual.minY - expected.minY) <= accuracy)
        #expect(abs(actual.width - expected.width) <= accuracy)
        #expect(abs(actual.height - expected.height) <= accuracy)
    }
}
