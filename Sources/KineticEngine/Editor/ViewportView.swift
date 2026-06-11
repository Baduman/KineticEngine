import SwiftUI
import MetalKit

struct ViewportView: NSViewRepresentable {
    @EnvironmentObject var scene: KScene
    @Binding var autoRotate: Bool
    @Binding var showGrid: Bool

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> MTKView {
        let view = InteractiveMTKView()
        view.device = MTLCreateSystemDefaultDevice()
        view.preferredFramesPerSecond = 60
        view.enableSetNeedsDisplay = false
        view.isPaused = false
        view.framebufferOnly = true
        view.layer?.isOpaque = true
        view.camera = scene.camera
        view.scene = scene

        let renderer = Renderer(mtkView: view, scene: scene)
        context.coordinator.renderer = renderer
        view.delegate = renderer
        renderer?.autoRotate = autoRotate
        renderer?.showGrid = showGrid
        return view
    }

    func updateNSView(_ nsView: MTKView, context: Context) {
        context.coordinator.renderer?.scene = scene
        context.coordinator.renderer?.autoRotate = autoRotate
        context.coordinator.renderer?.showGrid = showGrid
        if let interactive = nsView as? InteractiveMTKView {
            interactive.camera = scene.camera
            interactive.scene = scene
        }
    }

    final class Coordinator {
        var renderer: Renderer?
    }
}
