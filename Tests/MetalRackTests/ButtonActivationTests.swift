#if os(iOS)
import XCTest
import MetalRackUI
import MetalRackScene

private final class HitButton: MRButton {
    override func hitTest(_ touch: MRPointerEvent!) -> Bool { true }
}
private final class ButtonCounter: NSObject {
    var calls = 0
    @objc func tapped(_ sender: Any?) { calls += 1 }
}
final class ButtonActivationTests: XCTestCase {
    private func button(_ target: ButtonCounter, begin: Bool) -> MRButton {
        let button = HitButton()
        button.m_strTouchSound = nil
        button.setShrinkOnTouch(false)
        button.setClickOnTouchBegin(begin)
        button.addTouchTarget(#selector(ButtonCounter.tapped(_:)), for: target)
        return button
    }
    private func tap(_ button: MRButton, id: UInt) {
        let event = MRPointerEvent(identifier:id, position:.zero, previousPosition:.zero, timestamp:ProcessInfo.processInfo.systemUptime)
        XCTAssertTrue(button.pointerBegan(event))
        button.pointerEnded(event)
        RunLoop.current.run(until:Date(timeIntervalSinceNow:0.01))
    }
    func testHeldPressRetainsItsAcceptedHitRegion() {
        for overrideSize in [false, true] {
            for fraction: CGFloat in [0.1, 0.5, 0.9] {
                let input = MRInput()
                let environment = MRSceneEnvironment(context: MRRenderContext(), scheduler: MRScheduler(), input: input)
                let parent = MRNode(), button = MRButton(), target = ButtonCounter()
                parent.addChild(button); parent.attach(to: environment)
                defer { parent.detachFromEnvironment() }
                button.contentSize = CGSize(width: 100, height: 60)
                button.setDefaultScale(1)
                if overrideSize { button.setHitTestOverrideSize(CGSize(width: 120, height: 70)) }
                button.setDeselectOnDrag(true); button.m_strTouchSound = nil
                button.addTouchTarget(#selector(ButtonCounter.tapped(_:)), for: target)
                let point = button.convert(toWorldSpace: CGPoint(x: 100 * fraction, y: 30))
                let event = MRPointerEvent(identifier: 99, position: point, previousPosition: point, timestamp: 1)
                XCTAssertTrue(button.pointerBegan(event))
                button.advanceTime(0); button.advanceTime(0.2)
                XCTAssertEqual(button.scale, 0.75, accuracy: 0.001)
                button.pointerMoved(event); button.pointerEnded(event)
                RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01))
                XCTAssertEqual(target.calls, 1, "A stationary accepted press must survive feedback shrink: override=\(overrideSize), fraction=\(fraction)")
            }
        }
    }
    func testCapturedPressStillCancelsForDragDisableHideAndCancellation() {
        for mode in 0..<4 {
            let environment = MRSceneEnvironment(context: MRRenderContext(), scheduler: MRScheduler(), input: MRInput())
            let parent = MRNode(), button = MRButton(), target = ButtonCounter()
            parent.scale = 1.3; parent.addChild(button); parent.attach(to: environment)
            defer { parent.detachFromEnvironment() }
            button.contentSize = CGSize(width: 100, height: 60); button.setDefaultScale(1.5)
            button.setDeselectOnDrag(true); button.m_strTouchSound = nil
            button.addTouchTarget(#selector(ButtonCounter.tapped(_:)), for: target)
            let point = button.convert(toWorldSpace: CGPoint(x: 90, y: 30))
            let event = MRPointerEvent(identifier: 101, position: point, previousPosition: point, timestamp: 1)
            XCTAssertTrue(button.pointerBegan(event)); button.advanceTime(0); button.advanceTime(0.2)
            switch mode {
            case 0:
                let outside = MRPointerEvent(identifier: 101, position: CGPoint(x: point.x + 500, y: point.y), previousPosition: point, timestamp: 2)
                button.pointerMoved(outside)
            case 1: button.enabled = false
            case 2: parent.visible = false
            default: button.pointerCancelled(event)
            }
            button.pointerEnded(event)
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01))
            XCTAssertEqual(target.calls, 0, "Stable feedback geometry must not bypass real cancellation: \(mode)")
        }
    }
    func testDistinctControlsDoNotSuppressEachOther() {
        for begin in [false,true] {
            let first = ButtonCounter(), second = ButtonCounter()
            let a = button(first,begin:begin), b = button(second,begin:begin)
            tap(a,id:1);tap(b,id:2)
            XCTAssertEqual(first.calls,1)
            XCTAssertEqual(second.calls,1,"Another control's activation must not discard this control's first tap")
        }
    }
    func testSameControlStillRejectsAccidentalDoubleTap() {
        for begin in [false,true] {
            let target = ButtonCounter(), button = button(target,begin:begin)
            tap(button,id:3);tap(button,id:4)
            XCTAssertEqual(target.calls,1)
            RunLoop.current.run(until:Date(timeIntervalSinceNow:0.26))
            tap(button,id:5)
            XCTAssertEqual(target.calls,2)
        }
    }
}
#endif
