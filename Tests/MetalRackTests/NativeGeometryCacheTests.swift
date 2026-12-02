import XCTest
import MetalRackScene

private final class LiveBoundsNode: MRNode {
    var rectangle = CGRect(x: 0,y: 0,width: 10,height: 20)
    override var localDrawBounds: CGRect { rectangle }
}
private final class LiveTransformNode: MRNode {
    var offset: CGFloat = 0
    override var nodeToParentTransform: CGAffineTransform { CGAffineTransform(translationX: offset,y: 0) }
}
private final class LiveSizeSprite: MRSprite {
    var logicalWidth: CGFloat = 12
    override var contentSize: CGSize {
        get { CGSize(width: logicalWidth,height: 10) }
        set { super.contentSize = newValue }
    }
}

final class NativeGeometryCacheTests: XCTestCase {
    private func uncachedBounds(_ node: MRNode) -> CGRect {
        var bounds = node.localDrawBounds
        for child in node.children ?? [] {
            let b = uncachedBounds(child)
            if !b.isNull { bounds = bounds.union(b.applying(child.nodeToParentTransform)) }
        }
        return bounds
    }
    private func texture(_ context: MRRenderContext) -> MRTexture {
        var backend = MRRenderBackend()
        backend.upload = { _, _, _, _, _ in }
        backend.removeTexture = { _, _ in }
        context.setBackend(backend)
        let pixels = [UInt8](repeating: 255,count: 16*16*4)
        return pixels.withUnsafeBytes { MRTexture(context: context,width: 16,height: 16,rgba: $0.baseAddress!)! }
    }
    private func frame(_ texture: MRTexture, second: Bool = false) -> MRSpriteFrame {
        MRSpriteFrame(texture: texture,
            pixelRect: second ? CGRect(x: 8,y: 0,width: 4,height: 8) : CGRect(x: 0,y: 0,width: 8,height: 4),
            originalSize: CGSize(width: 12,height: 10),
            trimOffset: second ? CGPoint(x: -1,y: 3) : CGPoint(x: 2,y: -1),
            pixelsPerPoint: 2,rotated: second)!
    }
    private func vertices(_ sprite: MRSprite) -> Data {
        var values = [MRRenderVertex](repeating: MRRenderVertex(),count: 6)
        let count = values.withUnsafeMutableBufferPointer { sprite.writeLocalVertices($0.baseAddress!) }
        return values.withUnsafeBytes { Data($0.prefix(Int(count)*MemoryLayout<MRRenderVertex>.stride)) }
    }
    func testWarmVerticesMatchFreshSpritesAcrossAllInputsAndCallerMutation() {
        let context = MRRenderContext()
        let image = texture(context)
        let sprite = MRSprite(frame: frame(image))!
        func check() {
            let fresh = MRSprite(frame: sprite.frame)!
            fresh.contentSize = sprite.contentSize; fresh.flipX = sprite.flipX; fresh.flipY = sprite.flipY
            fresh.color = sprite.color; fresh.opacity = sprite.opacity
            let expected = vertices(fresh)
            XCTAssertEqual(vertices(sprite),expected); XCTAssertEqual(vertices(sprite),expected)
            var scratch = [MRRenderVertex](repeating: MRRenderVertex(),count: 6)
            scratch.withUnsafeMutableBufferPointer { _ = sprite.writeLocalVertices($0.baseAddress!) }
            scratch[0].x = 999
            XCTAssertEqual(vertices(sprite),expected,"Caller-owned vertex buffers cannot mutate the cache")
        }
        check(); sprite.flipX = true; check(); sprite.flipY = true; check()
        sprite.contentSize = CGSize(width: 18,height: 14); check()
        sprite.color = MRColor3B(r: 40,g: 120,b: 240); sprite.opacity = 87; check()
        sprite.frame = frame(image,second: true); check()
        sprite.opacity = 0; check(); sprite.opacity = 255; check()
        sprite.frame = nil; check()
        context.setBackend(MRRenderBackend())
    }
    func testBoundsInvalidateForSameCanvasNewFrameFlipTransformsAndReparenting() {
        let context = MRRenderContext(), image = texture(context)
        let root = MRNode(), group = MRNode(), sprite = MRSprite(frame: frame(image))!
        root.addChild(group); group.addChild(sprite)
        XCTAssertEqual(sprite.localDrawBounds,CGRect(x: 6,y: 3,width: 4,height: 2))
        let first = root.paintedBounds
        XCTAssertTrue((root.value(forKey: "paintedBoundsValid") as! NSNumber).boolValue)
        sprite.frame = frame(image,second: true)
        XCTAssertFalse((root.value(forKey: "paintedBoundsValid") as! NSNumber).boolValue)
        XCTAssertEqual(sprite.localDrawBounds,CGRect(x: 3,y: 7,width: 4,height: 2))
        XCTAssertNotEqual(root.paintedBounds,first)
        sprite.flipX = true; sprite.flipY = true
        XCTAssertEqual(root.paintedBounds,sprite.localDrawBounds.applying(sprite.nodeToWorldTransform))
        sprite.position = CGPoint(x: 50,y: -30); group.rotation = 35; group.scaleX = -2
        XCTAssertEqual(root.paintedBounds,uncachedBounds(root))
        let other = MRNode(); sprite.removeFromParent(); other.addChild(sprite)
        XCTAssertTrue(root.paintedBounds.isNull)
        XCTAssertEqual(other.paintedBounds,sprite.localDrawBounds.applying(sprite.nodeToWorldTransform))
        sprite.frame = nil; XCTAssertTrue(other.paintedBounds.isNull)
        context.setBackend(MRRenderBackend())
    }
    func testCustomUntrackedBoundsRemainLiveThroughAncestorsAndRemoval() {
        let root = MRNode(), group = MRNode(), custom = LiveBoundsNode()
        root.addChild(group); group.addChild(custom)
        XCTAssertEqual(root.paintedBounds,custom.rectangle)
        custom.rectangle = CGRect(x: -50,y: -20,width: 100,height: 30)
        XCTAssertEqual(root.paintedBounds,custom.rectangle,"Existing custom getters need no new invalidation calls")
        custom.removeFromParent()
        XCTAssertTrue(root.paintedBounds.isNull)
        XCTAssertTrue((root.value(forKey: "paintedBoundsValid") as! NSNumber).boolValue)
        group.addChild(custom); custom.rectangle = CGRect(x: 1,y: 2,width: 3,height: 4)
        XCTAssertEqual(root.paintedBounds,custom.rectangle)
    }
    func testCustomTransformGettersDoNotRequireNewNotifications() {
        let root = MRNode(), moving = LiveTransformNode(), paint = LiveBoundsNode()
        root.addChild(moving); moving.addChild(paint)
        XCTAssertEqual(root.paintedBounds,uncachedBounds(root))
        moving.offset = 123
        XCTAssertEqual(root.paintedBounds,uncachedBounds(root))
        XCTAssertEqual(root.paintedBounds.minX,123)
    }
    func testCustomLogicalSizeGettersKeepVerticesAndBoundsLive() {
        let context = MRRenderContext(), image = texture(context)
        let root = MRNode(), sprite = LiveSizeSprite(frame: frame(image))!
        root.addChild(sprite)
        let first = vertices(sprite); _ = root.paintedBounds
        sprite.logicalWidth = 40
        let fresh = MRSprite(frame: sprite.frame)!; fresh.contentSize = sprite.contentSize
        XCTAssertEqual(vertices(sprite),vertices(fresh))
        XCTAssertNotEqual(vertices(sprite),first)
        XCTAssertEqual(root.paintedBounds,uncachedBounds(root))
        context.setBackend(MRRenderBackend())
    }
}
