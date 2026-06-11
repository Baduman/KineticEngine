import AppKit
import MetalKit
import simd

/// MTKView subclass that translates mouse/trackpad input into camera commands.
///
/// Controls:
/// - Left drag                → orbit
/// - Shift + left drag        → pan
/// - Right drag               → pan
/// - Scroll / two-finger swipe → dolly
final class InteractiveMTKView: MTKView {
    weak var camera: Camera?
    weak var scene: KScene?

    var orbitSensitivity: Float = 0.0025
    var panSensitivity: Float = 0.005
    var zoomSensitivity: Float = 0.04

    /// Pixels of drag tolerated before a mouse-up no longer counts as a click.
    private let clickDragThreshold: CGFloat = 4

    private var dragDistance: CGFloat = 0
    private var clickStartPoint: CGPoint?

    private var rightDragDistance: CGFloat = 0
    private var rightClickStartPoint: CGPoint?

    override var acceptsFirstResponder: Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            NotificationCenter.default.addObserver(self, selector: #selector(handleFocusNotification), name: .init("FocusCameraOnSelected"), object: nil)
        } else {
            NotificationCenter.default.removeObserver(self)
        }
    }

    @objc private func handleFocusNotification() {
        focusOnSelected()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.activeInKeyWindow, .mouseMoved, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        clickStartPoint = convert(event.locationInWindow, from: nil)
        dragDistance = 0
    }

    override func mouseUp(with event: NSEvent) {
        defer {
            clickStartPoint = nil
            dragDistance = 0
        }
        guard dragDistance < clickDragThreshold else { return }
        let local = convert(event.locationInWindow, from: nil)
        performPick(at: local, additive: event.modifierFlags.contains(.shift))
    }

    override func mouseDragged(with event: NSEvent) {
        guard let camera = camera else { return }
        let dx = Float(event.deltaX)
        let dy = Float(event.deltaY)
        dragDistance += abs(CGFloat(dx)) + abs(CGFloat(dy))

        if event.modifierFlags.contains(.shift) {
            // Pan: dragging right moves view right -> world should appear to move left
            camera.pan(
                deltaX: -dx * panSensitivity * scaledDistance(camera),
                deltaY:  dy * panSensitivity * scaledDistance(camera)
            )
        } else {
            // Orbit
            camera.orbit(
                deltaAzimuth:   -dx * orbitSensitivity,
                deltaElevation: -dy * orbitSensitivity
            )
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        rightClickStartPoint = convert(event.locationInWindow, from: nil)
        rightDragDistance = 0
    }

    override func rightMouseUp(with event: NSEvent) {
        defer {
            rightClickStartPoint = nil
            rightDragDistance = 0
        }
        guard rightDragDistance < clickDragThreshold else { return }
        let local = convert(event.locationInWindow, from: nil)
        showViewportContextMenu(at: local, with: event)
    }

    override func rightMouseDragged(with event: NSEvent) {
        guard let camera = camera else { return }
        let dx = Float(event.deltaX)
        let dy = Float(event.deltaY)
        rightDragDistance += abs(CGFloat(dx)) + abs(CGFloat(dy))
        camera.pan(
            deltaX: -dx * panSensitivity * scaledDistance(camera),
            deltaY:  dy * panSensitivity * scaledDistance(camera)
        )
    }

    override func scrollWheel(with event: NSEvent) {
        guard let camera = camera else { return }
        // Trackpad emits hasPreciseScrollingDeltas; mouse wheel emits coarse units.
        let raw = Float(event.scrollingDeltaY)
        let delta = event.hasPreciseScrollingDeltas ? raw * 0.01 : raw * 0.1
        camera.dolly(delta * zoomSensitivity)
    }

    override func keyDown(with event: NSEvent) {
        if event.charactersIgnoringModifiers == "f" || event.charactersIgnoringModifiers == "F" {
            focusOnSelected()
        } else {
            super.keyDown(with: event)
        }
    }

    /// Scale pan speed proportionally to current camera distance so panning feels
    /// consistent regardless of zoom level.
    private func scaledDistance(_ camera: Camera) -> Float {
        let d = simd_length(camera.target - camera.position)
        return max(0.5, d)
    }

    private func performPick(at point: CGPoint, additive: Bool) {
        guard let scene = scene else { return }
        let size = bounds.size
        guard size.width > 0, size.height > 0 else { return }

        // NSView origin is bottom-left; Metal NDC Y is up. point.y is already
        // measured from the bottom for AppKit views.
        let ndcX = Float((point.x / size.width) * 2 - 1)
        let ndcY = Float((point.y / size.height) * 2 - 1)
        let aspect = Float(size.width / size.height)

        if let hit = RayPicker.pick(ndcX: ndcX, ndcY: ndcY, aspect: aspect, scene: scene) {
            scene.select(hit.id, additive: additive)
        } else if !additive {
            // Click on empty space deselects.
            scene.selectedEntityIDs.removeAll()
            scene.primarySelectionID = nil
        }
    }

    private func showViewportContextMenu(at point: CGPoint, with event: NSEvent) {
        guard let scene = scene else { return }
        let size = bounds.size
        guard size.width > 0, size.height > 0 else { return }

        let ndcX = Float((point.x / size.width) * 2 - 1)
        let ndcY = Float((point.y / size.height) * 2 - 1)
        let aspect = Float(size.width / size.height)

        if let hit = RayPicker.pick(ndcX: ndcX, ndcY: ndcY, aspect: aspect, scene: scene) {
            scene.select(hit.id)
            
            let menu = NSMenu()
            menu.addItem(NSMenuItem(title: "Rename '\(hit.name)'", action: #selector(contextMenuRename), keyEquivalent: ""))
            menu.addItem(NSMenuItem(title: "Duplicate", action: #selector(contextMenuDuplicate), keyEquivalent: ""))
            menu.addItem(NSMenuItem(title: "Delete", action: #selector(contextMenuDelete), keyEquivalent: ""))
            menu.addItem(NSMenuItem.separator())
            menu.addItem(NSMenuItem(title: hit.isVisible ? "Hide" : "Show", action: #selector(contextMenuToggleVisibility), keyEquivalent: ""))
            menu.addItem(NSMenuItem(title: "Focus Camera (F)", action: #selector(contextMenuFocus), keyEquivalent: ""))
            
            NSMenu.popUpContextMenu(menu, with: event, for: self)
        }
    }

    @objc private func contextMenuRename() {
        if let primaryID = scene?.primarySelectionID {
            NotificationCenter.default.post(name: .init("StartInlineRename"), object: primaryID)
        }
    }

    @objc private func contextMenuDuplicate() {
        scene?.duplicateSelected()
    }

    @objc private func contextMenuDelete() {
        scene?.deleteSelected()
    }

    @objc private func contextMenuToggleVisibility() {
        scene?.primaryEntity?.isVisible.toggle()
    }

    @objc private func contextMenuFocus() {
        focusOnSelected()
    }

    private func focusOnSelected() {
        guard let camera = camera, let scene = scene, let entity = scene.primaryEntity else { return }
        
        let newTarget = scene.worldPosition(for: entity)
        let dir = camera.position - camera.target
        let dirLen = simd_length(dir)
        let dirNorm = dirLen > 0.0001 ? dir / dirLen : SIMD3<Float>(0, 0.3, 0.95)
        
        let bounds: AABB
        switch entity.meshKind {
        case .custom(let assetID, _):
            if let asset = scene.assets[assetID], let bMin = asset.boundsMin, let bMax = asset.boundsMax {
                bounds = AABB(min: bMin, max: bMax)
            } else {
                bounds = entity.meshKind.localBounds
            }
        default:
            bounds = entity.meshKind.localBounds
        }
        
        let localSize = bounds.max - bounds.min
        let worldSize = localSize * entity.transform.scale
        let radius = simd_length(worldSize) * 0.5
        let distance = max(1.5, radius * 2.5)
        
        camera.target = newTarget
        camera.position = newTarget + dirNorm * distance
        scene.objectWillChange.send()
    }
}
