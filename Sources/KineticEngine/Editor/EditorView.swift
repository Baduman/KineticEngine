import SwiftUI
import simd

struct EditorView: View {
    @EnvironmentObject var scene: KScene
    @State private var autoRotate: Bool = false
    @State private var showGrid: Bool = true

    var body: some View {
        HSplitView {
            HierarchyPanel()
                .frame(minWidth: 200, idealWidth: 240, maxWidth: 320)

            VSplitView {
                VStack(spacing: 0) {
                    ViewportToolbar(autoRotate: $autoRotate, showGrid: $showGrid)
                    ZStack(alignment: .bottomTrailing) {
                        ViewportView(autoRotate: $autoRotate, showGrid: $showGrid)
                            .background(Color.black)
                        CameraGizmoView(camera: scene.camera)
                            .padding(12)
                    }
                    .frame(minWidth: 400, minHeight: 200)
                }

                TimelinePanel()
                    .frame(minHeight: 150, idealHeight: 200, maxHeight: 400)
            }

            InspectorPanel()
                .frame(minWidth: 260, idealWidth: 300, maxWidth: 380)
        }
        .background(Color(white: 0.10))
        .preferredColorScheme(.dark)
    }
}

private struct ViewportToolbar: View {
    @Binding var autoRotate: Bool
    @Binding var showGrid: Bool
    @EnvironmentObject var scene: KScene

    var body: some View {
        HStack(spacing: 12) {
            Text("VIEWPORT")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.secondary)
                .tracking(1.5)
            Text("drag: orbit · shift+drag / right-drag: pan · scroll: zoom")
                .font(.system(size: 10, design: .monospaced))
                .foregroundColor(Color(white: 0.45))
            Spacer()
            Button {
                resetCamera()
            } label: {
                Label("Reset", systemImage: "scope")
            }
            .buttonStyle(.borderless)
            .controlSize(.small)
            .help("Reset camera to default position")

            Button {
                NotificationCenter.default.post(name: .init("ExportViewportFrame"), object: nil)
            } label: {
                Label("Render Export", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(.borderless)
            .controlSize(.small)
            .help("Export the current viewport to a high-quality PNG image")

            Toggle("Grid", isOn: $showGrid)
                .toggleStyle(.switch)
                .controlSize(.small)
            Toggle("Wire", isOn: $scene.isWireframe)
                .toggleStyle(.switch)
                .controlSize(.small)
            Toggle("X-Ray", isOn: $scene.isXRay)
                .toggleStyle(.switch)
                .controlSize(.small)
            Toggle("Auto-Rotate", isOn: $autoRotate)
                .toggleStyle(.switch)
                .controlSize(.small)
            Text("\(scene.entities.count) entity")
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color(white: 0.13))
        .overlay(Rectangle().frame(height: 1).foregroundColor(Color(white: 0.05)), alignment: .bottom)
    }

    private func resetCamera() {
        scene.camera.position = SIMD3<Float>(0, 1.5, 4)
        scene.camera.target = SIMD3<Float>(0, 0, 0)
        scene.camera.up = SIMD3<Float>(0, 1, 0)
        scene.camera.fovYDegrees = 60
    }
}
