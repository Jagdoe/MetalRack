import XCTest
import MetalRack
import MetalRackScene
#if canImport(UIKit)
import UIKit

final class FrameRateTests: XCTestCase {
    @MainActor func testFrameRateChangesUpdateExistingDisplayClockWithoutPausing() throws {
        let renderer = try SceneRenderer(device: XCTUnwrap(MTLCreateSystemDefaultDevice()))
        let view = SceneView(frame: CGRect(x: 0, y: 0, width: 320, height: 240), renderer: renderer)
        let link = try XCTUnwrap(Mirror(reflecting: view).children.first(where: { $0.label == "clock" })?.value as? CADisplayLink)
        let paused = link.isPaused
        for fps in [30, 60, 30, 60] {
            view.preferredFramesPerSecond = fps
            XCTAssertEqual(link.preferredFramesPerSecond, fps)
            XCTAssertEqual(link.isPaused, paused)
        }
    }
}
#endif

private final class ElapsedFrameProbe: NSObject {
    var elapsed: Float = 0
    @objc func update(_ delta: Float) { elapsed += delta }
}
final class FrameDeltaTests: XCTestCase {
    func testThirtyAndSixtyFramesAdvanceSameElapsedTimeAndMovement() {
        var elapsed: [Float] = [], positions: [CGFloat] = []
        for fps in [30, 60] {
            let context = MRRenderContext(), scheduler = MRScheduler()
            var backend = MRRenderBackend()
            backend.beginFrame = { _, _ in }
            backend.draw = { _, _, _, _, _, _, _, _ in }
            backend.present = { _ in }
            context.setBackend(backend)
            let driver = MRSceneDriver(context: context, scheduler: scheduler)
            driver.logicalSize = CGSize(width: 320, height: 240)
            let root = MRNode(), probe = ElapsedFrameProbe()
            driver.scene = root
            scheduler.scheduleUpdate(target: probe, priority: 0, paused: false)
            root.run(MRMoveBy(duration: 4, position: CGPoint(x: 120, y: 0)))
            driver.step(0) // SceneView establishes the initial timestamp with a zero delta.
            for _ in 0..<(fps * 2) { driver.step(1 / Float(fps)) }
            elapsed.append(probe.elapsed); positions.append(root.position.x)
        }
        XCTAssertEqual(elapsed[0], 2, accuracy: 0.00001)
        XCTAssertEqual(elapsed[0], elapsed[1], accuracy: 0.00001)
        XCTAssertEqual(positions[0], positions[1], accuracy: 0.001)
    }
}
