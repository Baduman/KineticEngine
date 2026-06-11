import SwiftUI
import simd

/// Blender/Maya-style navigation gizmo. Displays the world XYZ axes as they
/// appear in the current camera frame, and lets the user:
/// - Click an axis end to snap the camera to look along that axis.
/// - Drag inside the gizmo to orbit the camera continuously.
struct CameraGizmoView: View {
    @ObservedObject var camera: Camera

    private let size: CGFloat = 110
    private let axisRadius: CGFloat = 36   // axis endpoint distance from center
    private let knobRadius: CGFloat = 11

    var body: some View {
        ZStack {
            // Background disk (subtle so it doesn't compete with the viewport)
            Circle()
                .fill(Color.black.opacity(0.35))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.07), lineWidth: 1))

            Canvas { ctx, canvasSize in
                drawGizmo(ctx: ctx, canvasSize: canvasSize)
            }
            .allowsHitTesting(false) // hit testing handled by overlay buttons below
            .padding(6)

            // Hit areas for axis snapping (overlay on top of canvas)
            ForEach(orderedKnobs(), id: \.id) { knob in
                Button {
                    snapCamera(toDirection: knob.worldDir)
                } label: {
                    Color.clear
                        .frame(width: knobRadius * 2 + 6, height: knobRadius * 2 + 6)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .position(x: size / 2 + knob.screen.x,
                          y: size / 2 + knob.screen.y)
            }
        }
        .frame(width: size, height: size)
        .gesture(
            DragGesture(minimumDistance: 2)
                .onChanged { value in
                    // Drag = orbit. Sensitivity tuned to feel like grabbing the gizmo.
                    let dx = Float(value.translation.width  - lastDragTranslationRef.width)
                    let dy = Float(value.translation.height - lastDragTranslationRef.height)
                    lastDragTranslationRef = value.translation
                    camera.orbit(deltaAzimuth: -dx * 0.01, deltaElevation: -dy * 0.01)
                }
                .onEnded { _ in
                    lastDragTranslationRef = .zero
                }
        )
    }

    // MARK: - Drag state (workaround for SwiftUI gesture statelessness here)

    @State private var lastDragTranslationRef: CGSize = .zero

    // MARK: - Geometry helpers

    private struct Knob: Identifiable {
        let id: String
        let worldDir: SIMD3<Float>     // unit vector in world space
        let screen: CGPoint            // 2D position relative to gizmo center
        let depth: Float               // camera-space Z (smaller = nearer)
        let label: String
        let color: Color
        let isPositive: Bool
    }

    private func computeKnobs() -> [Knob] {
        // viewMatrix transforms world -> camera. Its upper 3x3 gives us how
        // world direction vectors project into camera space.
        let v = camera.viewMatrix()
        let basis = float3x3(
            SIMD3<Float>(v.columns.0.x, v.columns.0.y, v.columns.0.z),
            SIMD3<Float>(v.columns.1.x, v.columns.1.y, v.columns.1.z),
            SIMD3<Float>(v.columns.2.x, v.columns.2.y, v.columns.2.z)
        )

        let axes: [(SIMD3<Float>, String, Color, Bool)] = [
            (SIMD3( 1, 0, 0), "X",  Color(red: 0.95, green: 0.30, blue: 0.35), true),
            (SIMD3(-1, 0, 0), "-X", Color(red: 0.95, green: 0.30, blue: 0.35), false),
            (SIMD3( 0, 1, 0), "Y",  Color(red: 0.45, green: 0.90, blue: 0.45), true),
            (SIMD3( 0,-1, 0), "-Y", Color(red: 0.45, green: 0.90, blue: 0.45), false),
            (SIMD3( 0, 0, 1), "Z",  Color(red: 0.35, green: 0.55, blue: 0.95), true),
            (SIMD3( 0, 0,-1), "-Z", Color(red: 0.35, green: 0.55, blue: 0.95), false),
        ]

        return axes.map { (dir, label, color, isPositive) -> Knob in
            let cam = basis * dir
            // Screen Y is inverted from camera Y (camera +Y is up, screen +y is down).
            let screen = CGPoint(
                x: CGFloat(cam.x) * axisRadius,
                y: CGFloat(-cam.y) * axisRadius
            )
            return Knob(
                id: label,
                worldDir: dir,
                screen: screen,
                depth: cam.z,
                label: label,
                color: color,
                isPositive: isPositive
            )
        }
    }

    /// Knobs sorted from far to near so near ones render on top.
    private func orderedKnobs() -> [Knob] {
        computeKnobs().sorted { $0.depth < $1.depth }
    }

    // MARK: - Drawing

    private func drawGizmo(ctx: GraphicsContext, canvasSize: CGSize) {
        let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
        let knobs = orderedKnobs()

        // Draw axis lines first (only positive halves, from center to knob).
        for knob in knobs where knob.isPositive {
            let p = CGPoint(x: center.x + knob.screen.x, y: center.y + knob.screen.y)
            var line = Path()
            line.move(to: center)
            line.addLine(to: p)
            let opacity = lineOpacity(forDepth: knob.depth)
            ctx.stroke(line, with: .color(knob.color.opacity(opacity)), lineWidth: 2.5)
        }

        // Draw knobs (depth-sorted: far first).
        for knob in knobs {
            let p = CGPoint(x: center.x + knob.screen.x, y: center.y + knob.screen.y)
            let r = knobRadius
            let circle = Path(ellipseIn: CGRect(
                x: p.x - r, y: p.y - r, width: r * 2, height: r * 2
            ))
            if knob.isPositive {
                ctx.fill(circle, with: .color(knob.color))
                ctx.stroke(circle, with: .color(.white.opacity(0.18)), lineWidth: 1)
                // Label
                let text = Text(knob.label)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                ctx.draw(text, at: p)
            } else {
                // Hollow ring for negative halves
                ctx.fill(circle, with: .color(Color.black.opacity(0.55)))
                ctx.stroke(circle, with: .color(knob.color.opacity(0.85)), lineWidth: 1.5)
            }
        }
    }

    private func lineOpacity(forDepth z: Float) -> Double {
        // Subtle depth cue: lines pointing away dim slightly.
        let t = (Double(z) + 1) * 0.5 // map [-1,1] to [0,1]
        return 0.55 + 0.45 * (1 - t)
    }

    // MARK: - Snap behaviour

    private func snapCamera(toDirection worldDir: SIMD3<Float>) {
        // Place camera so it looks toward target FROM the chosen direction.
        let dist = simd_length(camera.position - camera.target)
        let safeDist = max(0.5, dist)
        let dir = simd_normalize(worldDir)
        camera.position = camera.target + dir * safeDist
        // Avoid up-vector singularity when looking straight up/down.
        if abs(dir.y) > 0.999 {
            camera.up = SIMD3<Float>(0, 0, dir.y > 0 ? -1 : 1)
        } else {
            camera.up = SIMD3<Float>(0, 1, 0)
        }
    }
}
