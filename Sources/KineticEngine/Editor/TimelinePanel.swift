import SwiftUI
import simd

struct TimelinePanel: View {
    @EnvironmentObject var scene: KScene
    @State private var selectedTrackPath: String? = nil
    @State private var showCurveEditor: Bool = false
    @State private var selectedKeyframeID: UUID? = nil
    @State private var showRenderQueue: Bool = false

    private var targetID: UUID {
        scene.primarySelectionID ?? KScene.cameraID
    }

    private var targetName: String {
        if targetID == KScene.cameraID {
            return "Camera"
        }
        return scene.entities.first(where: { $0.id == targetID })?.name ?? "No Selection"
    }

    private var trackList: [String] {
        if targetID == KScene.cameraID {
            return [
                "camera.position.x", "camera.position.y", "camera.position.z",
                "camera.target.x", "camera.target.y", "camera.target.z",
                "camera.fovYDegrees"
            ]
        } else if let entity = scene.entities.first(where: { $0.id == targetID }), !entity.isGroup {
            var list = [
                "transform.position.x", "transform.position.y", "transform.position.z",
                "transform.rotationEuler.x", "transform.rotationEuler.y", "transform.rotationEuler.z",
                "transform.scale.x", "transform.scale.y", "transform.scale.z"
            ]
            if entity.light != nil {
                list += ["light.color.x", "light.color.y", "light.color.z", "light.intensity"]
            } else {
                list += ["color.x", "color.y", "color.z", "metallic", "roughness"]
            }
            return list
        }
        return []
    }

    private func displayName(for path: String) -> String {
        switch path {
        case "camera.position.x": return "Cam Position X"
        case "camera.position.y": return "Cam Position Y"
        case "camera.position.z": return "Cam Position Z"
        case "camera.target.x": return "Cam Target X"
        case "camera.target.y": return "Cam Target Y"
        case "camera.target.z": return "Cam Target Z"
        case "camera.fovYDegrees": return "Cam FOV"
        case "transform.position.x": return "Position X"
        case "transform.position.y": return "Position Y"
        case "transform.position.z": return "Position Z"
        case "transform.rotationEuler.x": return "Rotation X"
        case "transform.rotationEuler.y": return "Rotation Y"
        case "transform.rotationEuler.z": return "Rotation Z"
        case "transform.scale.x": return "Scale X"
        case "transform.scale.y": return "Scale Y"
        case "transform.scale.z": return "Scale Z"
        case "color.x": return "Color R"
        case "color.y": return "Color G"
        case "color.z": return "Color B"
        case "metallic": return "Metallic"
        case "roughness": return "Roughness"
        case "light.color.x": return "Light Color R"
        case "light.color.y": return "Light Color G"
        case "light.color.z": return "Light Color B"
        case "light.intensity": return "Light Intensity"
        default: return path
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // 1) Playback & Timeline Toolbar
            TimelineToolbar(showCurveEditor: $showCurveEditor, showRenderQueue: $showRenderQueue)
                .frame(height: 32)
                .background(Color(white: 0.13))
                .overlay(Rectangle().frame(height: 1).foregroundColor(Color(white: 0.05)), alignment: .bottom)

            HSplitView {
                // Left Pane: Track List
                VStack(alignment: .leading, spacing: 0) {
                    Text(targetName)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.accentColor)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(white: 0.09))
                        .overlay(Rectangle().frame(height: 1).foregroundColor(Color(white: 0.05)), alignment: .bottom)

                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(trackList, id: \.self) { path in
                                HStack {
                                    Text(displayName(for: path))
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundColor(selectedTrackPath == path ? .white : .secondary)
                                    Spacer()
                                    
                                    // Add/Remove Keyframe Indicator Button
                                    Button {
                                        toggleKeyframe(for: path)
                                    } label: {
                                        Image(systemName: scene.hasKeyframe(targetID: targetID, propertyPath: path) ? "diamond.fill" : "diamond")
                                            .font(.system(size: 9))
                                            .foregroundColor(scene.hasKeyframe(targetID: targetID, propertyPath: path) ? .accentColor : Color(white: 0.4))
                                    }
                                    .buttonStyle(.plain)
                                    .help("Add/Remove Keyframe at current frame")
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .contentShape(Rectangle())
                                .background(selectedTrackPath == path ? Color(white: 0.18) : Color.clear)
                                .onTapGesture {
                                    selectedTrackPath = path
                                    if let track = scene.animations[targetID]?.tracks[path] {
                                        scene.activeTrackForCurveEditing = track
                                    } else {
                                        scene.activeTrackForCurveEditing = nil
                                    }
                                }
                                Divider().overlay(Color(white: 0.05))
                            }
                        }
                    }
                }
                .frame(minWidth: 160, idealWidth: 180, maxWidth: 220)

                // Right Pane: Keys Scrubber or Curve Editor
                VStack(spacing: 0) {
                    if showCurveEditor, let path = selectedTrackPath {
                        CurveEditorView(targetID: targetID, propertyPath: path, selectedKeyframeID: $selectedKeyframeID)
                    } else {
                        TimelineScrubberGrid(targetID: targetID, trackList: trackList)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .background(Color(white: 0.10))
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showRenderQueue) {
            RenderQueueView(isPresented: $showRenderQueue)
                .environmentObject(scene)
        }
    }

    private func toggleKeyframe(for path: String) {
        if scene.hasKeyframe(targetID: targetID, propertyPath: path) {
            scene.deleteKeyframe(targetID: targetID, propertyPath: path)
        } else {
            let val = getPropertyValue(targetID: targetID, propertyPath: path, scene: scene)
            scene.setKeyframe(targetID: targetID, propertyPath: path, value: val)
        }
    }
}

// MARK: - Toolbar
private struct TimelineToolbar: View {
    @EnvironmentObject var scene: KScene
    @Binding var showCurveEditor: Bool
    @Binding var showRenderQueue: Bool

    var currentFrame: Int {
        Int(round(scene.currentTime * scene.fps))
    }

    var body: some View {
        HStack(spacing: 12) {
            // Playback controls
            HStack(spacing: 8) {
                Button {
                    scene.currentTime = 0.0
                    scene.isPlaying = false
                } label: {
                    Image(systemName: "backward.end.fill")
                }
                .buttonStyle(.plain)
                .help("Reset to frame 0")

                Button {
                    let prev = Double(max(0, currentFrame - 1)) / scene.fps
                    scene.currentTime = prev
                } label: {
                    Image(systemName: "chevron.left")
                }
                .buttonStyle(.plain)
                .help("Previous Frame")

                Button {
                    scene.isPlaying.toggle()
                } label: {
                    Image(systemName: scene.isPlaying ? "pause.fill" : "play.fill")
                        .foregroundColor(scene.isPlaying ? .accentColor : .white)
                }
                .buttonStyle(.plain)
                .help(scene.isPlaying ? "Pause" : "Play")

                Button {
                    let next = Double(currentFrame + 1) / scene.fps
                    if next <= scene.duration {
                        scene.currentTime = next
                    }
                } label: {
                    Image(systemName: "chevron.right")
                }
                .buttonStyle(.plain)
                .help("Next Frame")
            }
            .font(.system(size: 11))

            Divider().frame(height: 14)

            // Auto-key / Loop / Curve Editor toggles
            HStack(spacing: 10) {
                Toggle(isOn: $scene.autoKeyframe) {
                    Image(systemName: "record.circle")
                        .foregroundColor(scene.autoKeyframe ? .red : .secondary)
                }
                .toggleStyle(.button)
                .buttonStyle(.plain)
                .help("Auto-Keyframe Mode")

                Toggle(isOn: $scene.loopEnabled) {
                    Image(systemName: "repeat")
                        .foregroundColor(scene.loopEnabled ? .accentColor : .secondary)
                }
                .toggleStyle(.button)
                .buttonStyle(.plain)
                .help("Loop Playback")

                Toggle(isOn: $showCurveEditor) {
                    Image(systemName: "waveform.path.ecg")
                        .foregroundColor(showCurveEditor ? .accentColor : .secondary)
                }
                .toggleStyle(.button)
                .buttonStyle(.plain)
                .help("Curve Graph Editor")

                Button {
                    showRenderQueue = true
                } label: {
                    Image(systemName: "video")
                        .foregroundColor(showRenderQueue ? .accentColor : .secondary)
                }
                .buttonStyle(.plain)
                .help("Render Sequence...")
            }

            Spacer()

            // Time & Frame indicator
            HStack(spacing: 8) {
                Text(String(format: "Frame: %d / %d", currentFrame, Int(scene.duration * scene.fps)))
                    .font(.system(size: 10, design: .monospaced))
                Text(String(format: "(%.2fs / %.1fs)", scene.currentTime, scene.duration))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(.secondary)
            }

            Divider().frame(height: 14)

            // Duration and FPS setting fields
            HStack(spacing: 4) {
                Text("FPS:")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                Picker("", selection: $scene.fps) {
                    Text("12").tag(12.0)
                    Text("24").tag(24.0)
                    Text("30").tag(30.0)
                    Text("60").tag(60.0)
                }
                .labelsHidden()
                .controlSize(.small)
                .fixedSize()
                .disabled(scene.isPlaying)

                Text("Duration:")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                    .padding(.leading, 6)
                
                TextField("", value: $scene.duration, format: .number)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
                    .frame(width: 45)
                    .disabled(scene.isPlaying)
            }
        }
        .padding(.horizontal, 10)
    }
}

// MARK: - Scrubber & Keyframe Grid
private struct TimelineScrubberGrid: View {
    @EnvironmentObject var scene: KScene
    let targetID: UUID
    let trackList: [String]

    var totalFrames: Int {
        Int(scene.duration * scene.fps)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Scrubber Ruler Bar
            GeometryReader { geo in
                let w = geo.size.width
                let step = w / CGFloat(totalFrames)

                ZStack(alignment: .leading) {
                    Color(white: 0.11)
                        .onTapGesture { loc in
                            let t = Double(loc.x / w) * scene.duration
                            scene.currentTime = max(0, min(scene.duration, t))
                        }
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { val in
                                    let t = Double(val.location.x / w) * scene.duration
                                    scene.currentTime = max(0, min(scene.duration, t))
                                }
                        )

                    // Draw frame tick marks
                    Path { path in
                        for i in 0...totalFrames {
                            let x = CGFloat(i) * step
                            if i % Int(scene.fps) == 0 {
                                path.move(to: CGPoint(x: x, y: 4))
                                path.addLine(to: CGPoint(x: x, y: 18))
                            } else if i % 5 == 0 {
                                path.move(to: CGPoint(x: x, y: 10))
                                path.addLine(to: CGPoint(x: x, y: 18))
                            }
                        }
                    }
                    .stroke(Color(white: 0.25), lineWidth: 1)

                    // Draw text labels
                    ForEach(0...Int(scene.duration), id: \.self) { sec in
                        let frameIdx = sec * Int(scene.fps)
                        let x = CGFloat(frameIdx) * step
                        Text("\(frameIdx)")
                            .font(.system(size: 8, design: .monospaced))
                            .foregroundColor(.secondary)
                            .position(x: x + 8, y: 8)
                    }

                    // Playhead Line
                    let playheadX = CGFloat(scene.currentTime / scene.duration) * w
                    Rectangle()
                        .fill(Color.red)
                        .frame(width: 2)
                        .overlay(
                            PolygonShape(sides: 3)
                                .fill(Color.red)
                                .frame(width: 10, height: 10)
                                .rotationEffect(.degrees(180))
                                .position(x: 1, y: 0)
                        )
                        .position(x: playheadX, y: geo.size.height / 2)
                }
            }
            .frame(height: 22)
            .overlay(Rectangle().frame(height: 1).foregroundColor(Color(white: 0.05)), alignment: .bottom)

            // Keys Grid
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(trackList, id: \.self) { path in
                        GeometryReader { geo in
                            let w = geo.size.width
                            ZStack(alignment: .leading) {
                                Color(white: 0.08)

                                // Subtle center line
                                Rectangle()
                                    .fill(Color(white: 0.15))
                                    .frame(height: 1)

                                // Draw Keyframe Diamonds
                                if let track = scene.animations[targetID]?.tracks[path] {
                                    ForEach(track.keyframes) { kf in
                                        let x = CGFloat(kf.time / scene.duration) * w
                                        Image(systemName: "diamond.fill")
                                            .font(.system(size: 8))
                                            .foregroundColor(.accentColor)
                                            .position(x: x, y: geo.size.height / 2)
                                            .gesture(
                                                DragGesture()
                                                    .onChanged { val in
                                                        let newX = val.location.x
                                                        let rawTime = Double(newX / w) * scene.duration
                                                        let snappedFrame = round(rawTime * scene.fps)
                                                        let snappedTime = max(0, min(scene.duration, snappedFrame / scene.fps))
                                                        
                                                        // Update keyframe time (in place, ensure no duplicate times)
                                                        if var anim = scene.animations[targetID], var tk = anim.tracks[path] {
                                                            if let idx = tk.keyframes.firstIndex(where: { $0.id == kf.id }) {
                                                                // Verify that target slot is empty
                                                                if !tk.keyframes.contains(where: { $0.id != kf.id && abs($0.time - snappedTime) < 0.001 }) {
                                                                    tk.keyframes[idx].time = snappedTime
                                                                    tk.sortKeyframes()
                                                                    anim.tracks[path] = tk
                                                                    scene.animations[targetID] = anim
                                                                }
                                                            }
                                                        }
                                                    }
                                            )
                                    }
                                }
                            }
                        }
                        .frame(height: 20)
                        Divider().overlay(Color(white: 0.05))
                    }
                }
            }
        }
    }
}

// MARK: - Bezier Curve Editor Graph
private struct CurveEditorView: View {
    @EnvironmentObject var scene: KScene
    let targetID: UUID
    let propertyPath: String
    @Binding var selectedKeyframeID: UUID?

    var body: some View {
        VStack(spacing: 0) {
            // Keyframe Interpolation Control Bar
            HStack(spacing: 12) {
                if let kf = getSelectedKeyframe() {
                    Text("Keyframe Interpolation:")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.secondary)
                    
                    Picker("", selection: Binding(
                        get: { kf.interpolation },
                        set: { setInterpolation($0) }
                    )) {
                        Text("Step").tag(InterpolationType.step)
                        Text("Linear").tag(InterpolationType.linear)
                        Text("Bezier").tag(InterpolationType.bezier)
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .fixedSize()

                    if kf.interpolation == .bezier {
                        Text("Tangents: drag handles directly on the graph")
                            .font(.system(size: 9))
                            .foregroundColor(.secondary)
                    }
                    
                    Spacer()
                    
                    Button {
                        deleteSelectedKeyframe()
                    } label: {
                        Label("Delete Key", systemImage: "trash")
                            .font(.system(size: 10))
                    }
                    .buttonStyle(.borderless)
                    .foregroundColor(.red)
                } else {
                    Text("Select a keyframe on the graph to edit interpolation and tangents.")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                    Spacer()
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Color(white: 0.09))
            .overlay(Rectangle().frame(height: 1).foregroundColor(Color(white: 0.05)), alignment: .bottom)

            // Curve Graph Canvas
            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                let pad: CGFloat = 30
                
                if let track = scene.animations[targetID]?.tracks[propertyPath], !track.keyframes.isEmpty {
                    // Calculate Y boundaries based on keyframe values
                    let values = track.keyframes.map { $0.value }
                    let minVal = values.min() ?? -1.0
                    let maxVal = values.max() ?? 1.0
                    let range = max(0.1, maxVal - minVal)
                    let yMin = minVal - range * 0.2
                    let yMax = maxVal + range * 0.2
                    
                    // Coordinate Mapping Helpers
                    let mapX = { (time: Double) -> CGFloat in
                        return CGFloat(time / scene.duration) * (w - pad * 2) + pad
                    }
                    let unmapX = { (screenX: CGFloat) -> Double in
                        return Double((screenX - pad) / (w - pad * 2)) * scene.duration
                    }
                    let mapY = { (value: Float) -> CGFloat in
                        let ratio = CGFloat(value - yMin) / CGFloat(yMax - yMin)
                        return h - (ratio * (h - pad * 2) + pad) // Invert Y for screen coordinates
                    }
                    let unmapY = { (screenY: CGFloat) -> Float in
                        let ratio = (h - screenY - pad) / (h - pad * 2)
                        return Float(ratio) * (yMax - yMin) + yMin
                    }

                    ZStack {
                        // Background lines
                        Path { path in
                            // Zero line if visible
                            if yMin < 0 && yMax > 0 {
                                let y0 = mapY(0)
                                path.move(to: CGPoint(x: pad, y: y0))
                                path.addLine(to: CGPoint(x: w - pad, y: y0))
                            }
                        }
                        .stroke(Color(white: 0.16), lineWidth: 1)
                        
                        // Time Playhead line
                        let playheadX = mapX(scene.currentTime)
                        Path { path in
                            path.move(to: CGPoint(x: playheadX, y: 0))
                            path.addLine(to: CGPoint(x: playheadX, y: h))
                        }
                        .stroke(Color.red.opacity(0.6), lineWidth: 1.5)

                        // 1) Draw the curve itself
                        Path { path in
                            let sorted = track.keyframes.sorted { $0.time < $1.time }
                            
                            // Flat line prefix
                            if let first = sorted.first {
                                path.move(to: CGPoint(x: pad, y: mapY(first.value)))
                                path.addLine(to: CGPoint(x: mapX(first.time), y: mapY(first.value)))
                            }
                            
                            // Segments
                            for i in 0..<(sorted.count - 1) {
                                let kA = sorted[i]
                                let kB = sorted[i+1]
                                let pA = CGPoint(x: mapX(kA.time), y: mapY(kA.value))
                                let pB = CGPoint(x: mapX(kB.time), y: mapY(kB.value))
                                
                                switch kA.interpolation {
                                case .step:
                                    path.addLine(to: CGPoint(x: pB.x, y: pA.y))
                                    path.addLine(to: pB)
                                case .linear:
                                    path.addLine(to: pB)
                                case .bezier:
                                    // Map tangent coordinates relative to keyframe screen coordinates
                                    let c1 = CGPoint(
                                        x: mapX(kA.time + Double(max(0.0, kA.outTangent.x))),
                                        y: mapY(kA.value + kA.outTangent.y)
                                    )
                                    let c2 = CGPoint(
                                        x: mapX(kB.time + Double(min(0.0, kB.inTangent.x))),
                                        y: mapY(kB.value + kB.inTangent.y)
                                    )
                                    path.addCurve(to: pB, control1: c1, control2: c2)
                                }
                            }
                            
                            // Flat line suffix
                            if let last = sorted.last {
                                path.addLine(to: CGPoint(x: w - pad, y: mapY(last.value)))
                            }
                        }
                        .stroke(Color.accentColor, lineWidth: 2)

                        // 2) Draw tangent handles for the selected keyframe
                        if let selectedID = selectedKeyframeID, let kf = track.keyframes.first(where: { $0.id == selectedID }) {
                            let kfX = mapX(kf.time)
                            let kfY = mapY(kf.value)
                            
                            if kf.interpolation == .bezier {
                                // In tangent handle
                                let inX = mapX(kf.time + Double(kf.inTangent.x))
                                let inY = mapY(kf.value + kf.inTangent.y)
                                Path { p in
                                    p.move(to: CGPoint(x: kfX, y: kfY))
                                    p.addLine(to: CGPoint(x: inX, y: inY))
                                }
                                .stroke(Color.secondary, lineWidth: 1)
                                
                                Circle()
                                    .fill(Color.secondary)
                                    .frame(width: 8, height: 8)
                                    .position(x: inX, y: inY)
                                    .gesture(
                                        DragGesture()
                                            .onChanged { val in
                                                let dragT = unmapX(val.location.x) - kf.time
                                                let dragV = unmapY(val.location.y) - kf.value
                                                updateTangents(kfID: kf.id, inTan: SIMD2<Float>(Float(min(0.0, dragT)), dragV), outTan: nil)
                                            }
                                    )
                                
                                // Out tangent handle
                                let outX = mapX(kf.time + Double(kf.outTangent.x))
                                let outY = mapY(kf.value + kf.outTangent.y)
                                Path { p in
                                    p.move(to: CGPoint(x: kfX, y: kfY))
                                    p.addLine(to: CGPoint(x: outX, y: outY))
                                }
                                .stroke(Color.secondary, lineWidth: 1)
                                
                                Circle()
                                    .fill(Color.secondary)
                                    .frame(width: 8, height: 8)
                                    .position(x: outX, y: outY)
                                    .gesture(
                                        DragGesture()
                                            .onChanged { val in
                                                let dragT = unmapX(val.location.x) - kf.time
                                                let dragV = unmapY(val.location.y) - kf.value
                                                updateTangents(kfID: kf.id, inTan: nil, outTan: SIMD2<Float>(Float(max(0.0, dragT)), dragV))
                                            }
                                    )
                            }
                        }

                        // 3) Draw Keyframe Dots
                        ForEach(track.keyframes) { kf in
                            let x = mapX(kf.time)
                            let y = mapY(kf.value)
                            
                            Circle()
                                .fill(selectedKeyframeID == kf.id ? Color.white : Color.accentColor)
                                .frame(width: 8, height: 8)
                                .position(x: x, y: y)
                                .onTapGesture {
                                    selectedKeyframeID = kf.id
                                    scene.currentTime = kf.time
                                }
                                .gesture(
                                    DragGesture()
                                        .onChanged { val in
                                            selectedKeyframeID = kf.id
                                            let newT = unmapX(val.location.x)
                                            let newV = unmapY(val.location.y)
                                            let snappedFrame = round(newT * scene.fps)
                                            let snappedTime = max(0, min(scene.duration, snappedFrame / scene.fps))
                                            
                                            updateKeyframePos(kfID: kf.id, time: snappedTime, value: newV)
                                        }
                                )
                        }
                    }
                } else {
                    Text("No curve data to show. Add keyframes first.")
                        .foregroundColor(.secondary)
                        .font(.system(size: 11))
                        .position(x: w/2, y: h/2)
                }
            }
        }
    }

    private func getSelectedKeyframe() -> Keyframe? {
        guard let selectedID = selectedKeyframeID,
              let track = scene.animations[targetID]?.tracks[propertyPath] else { return nil }
        return track.keyframes.first { $0.id == selectedID }
    }

    private func setInterpolation(_ interp: InterpolationType) {
        guard let selectedID = selectedKeyframeID,
              var anim = scene.animations[targetID],
              var track = anim.tracks[propertyPath] else { return }
        if let idx = track.keyframes.firstIndex(where: { $0.id == selectedID }) {
            track.keyframes[idx].interpolation = interp
            anim.tracks[propertyPath] = track
            scene.animations[targetID] = anim
            scene.objectWillChange.send()
        }
    }

    private func deleteSelectedKeyframe() {
        guard let selectedID = selectedKeyframeID,
              var anim = scene.animations[targetID],
              var track = anim.tracks[propertyPath] else { return }
        track.keyframes.removeAll { $0.id == selectedID }
        anim.tracks[propertyPath] = track
        scene.animations[targetID] = anim
        selectedKeyframeID = nil
        scene.objectWillChange.send()
    }

    private func updateKeyframePos(kfID: UUID, time: Double, value: Float) {
        guard var anim = scene.animations[targetID],
              var track = anim.tracks[propertyPath] else { return }
        if let idx = track.keyframes.firstIndex(where: { $0.id == kfID }) {
            // Enforce keyframe order bounds and uniqueness
            let targetCollision = track.keyframes.contains(where: { $0.id != kfID && abs($0.time - time) < 0.001 })
            if !targetCollision {
                track.keyframes[idx].time = time
            }
            track.keyframes[idx].value = value
            track.sortKeyframes()
            anim.tracks[propertyPath] = track
            scene.animations[targetID] = anim
            scene.objectWillChange.send()
        }
    }

    private func updateTangents(kfID: UUID, inTan: SIMD2<Float>?, outTan: SIMD2<Float>?) {
        guard var anim = scene.animations[targetID],
              var track = anim.tracks[propertyPath] else { return }
        if let idx = track.keyframes.firstIndex(where: { $0.id == kfID }) {
            if let it = inTan {
                track.keyframes[idx].inTangent = it
            }
            if let ot = outTan {
                track.keyframes[idx].outTangent = ot
            }
            anim.tracks[propertyPath] = track
            scene.animations[targetID] = anim
            scene.objectWillChange.send()
        }
    }
}

// Helper values resolver
private func getPropertyValue(targetID: UUID, propertyPath: String, scene: KScene) -> Float {
    if targetID == KScene.cameraID {
        switch propertyPath {
        case "camera.position.x": return scene.camera.position.x
        case "camera.position.y": return scene.camera.position.y
        case "camera.position.z": return scene.camera.position.z
        case "camera.target.x": return scene.camera.target.x
        case "camera.target.y": return scene.camera.target.y
        case "camera.target.z": return scene.camera.target.z
        case "camera.fovYDegrees": return scene.camera.fovYDegrees
        default: return 0.0
        }
    } else if let entity = scene.entities.first(where: { $0.id == targetID }) {
        switch propertyPath {
        case "transform.position.x": return entity.transform.position.x
        case "transform.position.y": return entity.transform.position.y
        case "transform.position.z": return entity.transform.position.z
        case "transform.rotationEuler.x": return entity.transform.rotationEuler.x
        case "transform.rotationEuler.y": return entity.transform.rotationEuler.y
        case "transform.rotationEuler.z": return entity.transform.rotationEuler.z
        case "transform.scale.x": return entity.transform.scale.x
        case "transform.scale.y": return entity.transform.scale.y
        case "transform.scale.z": return entity.transform.scale.z
        case "color.x": return entity.color.x
        case "color.y": return entity.color.y
        case "color.z": return entity.color.z
        case "metallic": return entity.metallic
        case "roughness": return entity.roughness
        case "light.color.x": return entity.light?.color.x ?? 1.0
        case "light.color.y": return entity.light?.color.y ?? 1.0
        case "light.color.z": return entity.light?.color.z ?? 1.0
        case "light.intensity": return entity.light?.intensity ?? 1.0
        default: return 0.0
        }
    }
    return 0.0
}

// Shape helper for drawing scrubber playhead arrow
struct PolygonShape: Shape {
    let sides: Int

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let c = CGPoint(x: rect.width / 2, y: rect.height / 2)
        let r = rect.width / 2
        let extraAngle = CGFloat.pi / 2
        
        for i in 0..<sides {
            let angle = CGFloat(i) * (2 * CGFloat.pi / CGFloat(sides)) + extraAngle
            let p = CGPoint(x: c.x + r * cos(angle), y: c.y + r * sin(angle))
            if i == 0 {
                path.move(to: p)
            } else {
                path.addLine(to: p)
            }
        }
        path.closeSubpath()
        return path
    }
}
