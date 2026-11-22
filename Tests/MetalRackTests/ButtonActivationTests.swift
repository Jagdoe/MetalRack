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
