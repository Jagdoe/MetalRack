# MetalRack

## Native scene CPU caches — December 1, 2026

Native sprites reuse local vertices until frame, logical size, flip, colour or
opacity changes. Returned vertex buffers remain caller-owned. Native containers
and sprites also cache painted bounds, invalidating ancestors on geometry/tree
changes while preserving visibility-independent bounds and painter ordering.
Existing custom bounds getters remain live: subtrees containing an untracked
getter are not cached. A custom getter can opt in through
`hasTrackedLocalDrawBounds` only if it calls `invalidatePaintedBounds` whenever
its drawable geometry changes. Camera transforms still apply at visit time.
Custom transform getters also keep ancestor bounds live; custom logical-size
getters retain live vertex calculation rather than assuming setter notification.

The scheduler reuses immutable registration snapshots until registrations or
priorities change. Pause flags, cancellation, callback order, first-tick warmup,
elapsed delivery, repeats and callback-time registration changes retain their
existing behavior. No frame-rate or timer-frequency policy changes.

`NativeGeometryCacheTests` covers warm/fresh vertex parity, caller-buffer
isolation, same-canvas frame replacement, flips, transforms, reparenting and
untracked custom getters. `NativeSchedulerTests` also checks snapshot reuse and
live mutations. These caches introduce no game assets, texture allocation,
shader, resolution or application-lifecycle policy.

Read the [architecture and project-agnostic usage analysis](Docs/Architecture_and_Usage.md) for the rendering flow, API contracts, integration examples, ownership boundaries and current limitations.

Local Swift package shared by ZombieSwift and Rocket. Requires iOS 17+ or macOS 14+, and a Metal device. Add `.package(path: "../MetalRack")` and depend on the `MetalRack` product, or add the local package in Xcode.

## Ownership

The package contains no game assets, gameplay types, HUD layout, room/printer/robot rules, or application launch policy.

- `QuadRenderer` is the single textured triangle rendering core. Its shader, premultiplied blending, inline uploads, aligned reusable triple buffers, capacity growth and GPU completion synchronization serve both games. The allocator and pipeline were extracted from ZombieSwift; synchronization and sprite/atlas facilities incorporate Rocket's improvements.
- `SpriteRenderer` builds stable, ordered batches from `SpriteSnapshot`, performs conservative culling, aspect-fit placement and aspect-fill backgrounds, then submits through `QuadRenderer`. Its DEBUG macOS capture path uses that same core.
- `SpriteTextureLibrary` caches textures and resolves optional caller-selected atlases and additional namespaced atlases. Pass the artwork bundle explicitly when resources are outside the main app bundle. `TextureUpload` handles decoded CGImage upload for either platform.
- `SceneViewport` is the shared top-left coordinate transform for rendering and hit testing. It does not decide which objects are clickable.
- `LineRenderer` retains the original animated Bezier tick algorithm. Its platform-neutral API accepts a texture resolver and tick size. `LineRenderer+UIKit` adapts an injected UIImage loader. Tick asset names are supplied by the client.
- `PreviewRenderer` retains the diagnostic triangle scene on either platform. UIKit-gated `ImageLibrary`, `SpriteImage` and `EffectSprite` retain reusable SwiftUI image/effect integration. Application controls and their artwork stay in the game.

ZombieSwift's `ZombieSwiftApp/Rendering` owns its gameplay snapshot, world/HUD geometry, sprite/effect selection, text and Cooper atlas policy, debug measurements, legacy controls, interaction layers and view configuration. Its `GameplayRenderer` is a command adapter to `QuadRenderer`; it has no independent sprite shader or GPU vertex allocator. The adapter retains existing batching and texture/text caches and calls the package's shared image uploader. Its line wrapper supplies the game image loader.

Rocket owns `RocketScene`, native input views, window/orientation configuration, art, atlas preparation scripts, room reconstruction/tint/shadows, printer animation and robot behavior. It uses `SpriteRenderer` directly. There is no Rocket renderer copy or vendored Legacy directory.

## Usage

```swift
import MetalRack
let renderer = try SpriteRenderer(bundle: .main, atlasResource: "Atlas")
renderer.makeSnapshot = { delta in
    // Advance the application's simulation and return its generic frame.
    scene.snapshot(advancingBy: delta)
}
metalView.device = renderer.device
metalView.delegate = renderer
```

For custom game geometry, create `QuadRenderer(device:)`, call `beginFrame(commandBuffer:)` once, then `encode(texture:vertices:viewportSize:encoder:)` for each ordered batch. Vertex colors and texture pixels must be premultiplied. Use one renderer serially with one command queue, and commit every command buffer passed to `beginFrame`; the completion handler releases the frame slot. `TextureUpload` produces compatible textures. Clients retain responsibility for device identity, render-pass configuration, encoder lifetime and presentation.

## Shader resources

`Resources/QuadShaders.txt` is copied individually to the SwiftPM resource bundle root and read through `Bundle.module`, then compiled with `MTLDevice.makeLibrary(source:)` at runtime. It intentionally is not an automatically compiled `.metal` resource: the offline Metal compiler toolchain is absent in the validation environment. App artwork is loaded from the caller's bundle, independently of the package shader bundle. The diagnostic preview shader is also compiled at runtime.

## Validation

Run `swift test --package-path ../MetalRack` from either game. The tests cover aspect-fit round trips, empty viewports and real GPU readback of premultiplied blending with inline uploads, frame-ring reuse and uploads that grow buffers beyond the initial capacity. Metal must be available; GPU tests fail rather than silently skipping renderer verification.

Run `Tools/verify_rendering.sh` from Rocket for application-scene GPU captures and interaction/animation checks. It links against the actual built package object and supplies SwiftPM's resource bundle directory to the standalone executable. Application builds automatically embed the package resource bundle.

See `../ZombieSwift/Docs/Shared_MetalRack_Migration.md` for the verified build/run matrix and remaining platform limitations.

The shader is copied as a file rather than as a folder named `Resources`, avoiding
an ambiguous bundle layout that fails Xcode iOS code signing. The loader also
accepts the older nested location. This packaging fix changes no rendering APIs,
shader contents or application policy.

## Selection outlines

The MetalRack product includes the Objective-C/C-compatible
`MetalRackImageProcessing` module. `MRCreateOutlineMask` accepts an RGBA8
silhouette and produces a binary white circular dilation minus its solid
pixels, including outlines around holes. Alpha 128 is the solid threshold;
radius is in source pixels. The caller supplies non-overlapping buffers of
`width * height * 4` bytes with positive dimensions and a nonnegative radius.
Input and output use the same row order. Games own selection rules, tint,
logical thickness, scene capture and placement; the shared package owns the
outline pixel operation. The implementation has no Cocos, SoapRack or game
imports. `swift test` checks it against geometric nearest-pixel distances.

## Native scene and UI APIs

`MetalRackScene` supplies native Objective-C scene nodes, sprites, explicit-density
atlases, actions, scheduling, Core Text glyph layout, pointer capture, clipping,
selection outlines and offscreen capture. `MetalRack` supplies their Metal backend
(`SceneRenderer`) and UIKit host (`SceneView`). `MetalRackUI` adds definition-driven
sprites, controls, panels, scrolling, transitions, particles, audio and service
helpers used by Gnomes. These targets contain no Cocos rendering or OpenGL state
emulation. The older `MetalRack` snapshot/quad APIs remain available unchanged.

See [native integration](Docs/Native-Scene-Migration.md) for ownership, coordinate,
lifecycle, resource and validation contracts. Gnomes supplies artwork, fonts,
definitions, UI layout, lighting formulas and simulation. Persisted definition
class names can be mapped explicitly to native classes without retaining an old
scene graph. Original SoapRack sources are not modified by this package.
