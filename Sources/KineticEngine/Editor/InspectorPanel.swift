import SwiftUI
import simd
import UniformTypeIdentifiers

struct InspectorPanel: View {
    @EnvironmentObject var scene: KScene

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("INSPECTOR")
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(1.5)
                    .foregroundColor(.secondary)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(white: 0.13))

            Divider().overlay(Color(white: 0.05))

            ScrollView {
                if scene.selectedEntityIDs.count > 1 {
                    Text("\(scene.selectedEntityIDs.count) entities selected")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 12)
                        .padding(.top, 12)
                }
                if let entity = scene.primaryEntity {
                    EntityInspector(entity: entity)
                } else {
                    Text("No entity selected")
                        .foregroundColor(.secondary)
                        .font(.system(size: 12))
                        .padding()
                }

                Divider().overlay(Color(white: 0.05)).padding(.vertical, 8)

                CameraInspector(camera: scene.camera)

                Divider().overlay(Color(white: 0.05)).padding(.vertical, 8)

                GridSettingsInspector()

                Divider().overlay(Color(white: 0.05)).padding(.vertical, 8)

                SceneSettingsInspector()

                Divider().overlay(Color(white: 0.05)).padding(.vertical, 8)

                PostProcessSettingsInspector()
            }

        }
        .background(Color(white: 0.11))
    }
}

private struct EntityInspector: View {
    @ObservedObject var entity: Entity
    @EnvironmentObject var scene: KScene

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("ENTITY")
            TextField("Name", text: $entity.name)
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
            
            HStack {
                Text("Parent")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                Spacer()
                Picker("", selection: Binding(
                    get: { entity.parentID },
                    set: { val in
                        entity.parentID = val
                        scene.objectWillChange.send()
                    }
                )) {
                    Text("None").tag(UUID?.none)
                    ForEach(scene.entities.filter { $0.id != entity.id && !scene.isDescendant($0.id, of: entity.id) }) { other in
                        Text(other.name).tag(UUID?.some(other.id))
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 140)
            }
            
            if !entity.isGroup && entity.light == nil {
                HStack {
                    Text("Mesh")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                    Spacer()
                    
                    Picker("", selection: $entity.meshKind) {
                        Section("Primitives") {
                            ForEach(MeshKind.primitives, id: \.self) { kind in
                                Text(kind.displayName).tag(kind)
                            }
                        }
                        if !scene.assets.isEmpty {
                            Section("Imported") {
                                ForEach(Array(scene.assets.values).sorted(by: { $0.name < $1.name }), id: \.id) { asset in
                                    Text(asset.name).tag(MeshKind.custom(assetID: asset.id, displayName: asset.name))
                                }
                            }
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(width: 140)
                }
            }

            sectionLabel("TRANSFORM")
            VectorField(
                label: "Position", vector: $entity.transform.position, range: -10...10, step: 0.1, snapEnabled: true,
                targetID: entity.id, xPath: "transform.position.x", yPath: "transform.position.y", zPath: "transform.position.z"
            )
            VectorField(
                label: "Rotation", vector: $entity.transform.rotationEuler, range: -6.28...6.28, step: 0.05,
                targetID: entity.id, xPath: "transform.rotationEuler.x", yPath: "transform.rotationEuler.y", zPath: "transform.rotationEuler.z"
            )
            
            if entity.light == nil {
                VectorField(
                    label: "Scale",    vector: $entity.transform.scale,         range: 0.05...5,  step: 0.05,
                    targetID: entity.id, xPath: "transform.scale.x", yPath: "transform.scale.y", zPath: "transform.scale.z"
                )
            }

            if let light = entity.light {
                sectionLabel("LIGHT SOURCE")
                
                HStack {
                    Text("Type")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                    Spacer()
                    Picker("", selection: Binding(
                        get: { light.type },
                        set: { entity.light?.type = $0 }
                    )) {
                        Text("Directional").tag(KLight.LightType.directional)
                        Text("Point").tag(KLight.LightType.point)
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .fixedSize()
                }

                ColorField(
                    label: "Color", color: Binding(
                        get: { light.color },
                        set: { entity.light?.color = $0 }
                    ),
                    targetID: entity.id, rPath: "light.color.x", gPath: "light.color.y", bPath: "light.color.z"
                )

                ScalarField(
                    label: "Intensity", value: Binding(
                        get: { light.intensity },
                        set: { entity.light?.intensity = $0 }
                    ), range: 0.1...15.0, step: 0.1,
                    targetID: entity.id, path: "light.intensity"
                )
                
            } else if !entity.isGroup {
                sectionLabel("MATERIAL (PBR)")
                ColorField(
                    label: "Base Color", color: $entity.color,
                    targetID: entity.id, rPath: "color.x", gPath: "color.y", bPath: "color.z"
                )
                ScalarField(
                    label: "Metallic", value: $entity.metallic, range: 0.0...1.0, step: 0.05,
                    targetID: entity.id, path: "metallic"
                )
                ScalarField(
                    label: "Roughness", value: $entity.roughness, range: 0.0...1.0, step: 0.05,
                    targetID: entity.id, path: "roughness"
                )
            }
        }
        .padding(12)
    }

    @ViewBuilder
    private func sectionLabel(_ s: String) -> some View {
        Text(s)
            .font(.system(size: 10, weight: .semibold))
            .tracking(1.5)
            .foregroundColor(.secondary)
            .padding(.top, 6)
    }
}

private struct CameraInspector: View {
    @ObservedObject var camera: Camera

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("CAMERA")
                .font(.system(size: 10, weight: .semibold))
                .tracking(1.5)
                .foregroundColor(.secondary)

            VectorField(
                label: "Position", vector: $camera.position, range: -20...20, step: 0.1,
                targetID: KScene.cameraID, xPath: "camera.position.x", yPath: "camera.position.y", zPath: "camera.position.z"
            )
            VectorField(
                label: "Target",   vector: $camera.target,   range: -20...20, step: 0.1,
                targetID: KScene.cameraID, xPath: "camera.target.x", yPath: "camera.target.y", zPath: "camera.target.z"
            )
            ScalarField(
                label: "FOV°", value: $camera.fovYDegrees, range: 10...120, step: 1,
                targetID: KScene.cameraID, path: "camera.fovYDegrees"
            )
            ScalarField(label: "Near", value: $camera.nearZ, range: 0.01...10, step: 0.05)
            ScalarField(label: "Far",  value: $camera.farZ,  range: 5...500,   step: 1)
        }
        .padding(12)
    }
}

private struct GridSettingsInspector: View {
    @EnvironmentObject var scene: KScene

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("GRID & SNAPPING")
                .font(.system(size: 10, weight: .semibold))
                .tracking(1.5)
                .foregroundColor(.secondary)

            Toggle("Snap to Grid", isOn: $scene.snapToGrid)
                .toggleStyle(.switch)
                .controlSize(.small)

            HStack {
                Text("Snap Step")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                Spacer()
                Picker("", selection: $scene.snapStep) {
                    Text("0.1").tag(Float(0.1))
                    Text("0.25").tag(Float(0.25))
                    Text("0.5").tag(Float(0.5))
                    Text("1.0").tag(Float(1.0))
                }
                .labelsHidden()
                .controlSize(.small)
                .fixedSize()
                .disabled(!scene.snapToGrid)
            }
        }
        .padding(12)
    }
}

private struct VectorField: View {
    @EnvironmentObject var scene: KScene
    let label: String
    @Binding var vector: SIMD3<Float>
    let range: ClosedRange<Float>
    let step: Float
    var snapEnabled: Bool = false

    // Keyframing
    var targetID: UUID? = nil
    var xPath: String? = nil
    var yPath: String? = nil
    var zPath: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                Spacer()
                if let targetID = targetID, let xp = xPath, let yp = yPath, let zp = zPath {
                    Button {
                        toggleVectorKeyframes(targetID: targetID, xp: xp, yp: yp, zp: zp)
                    } label: {
                        Image(systemName: isKeyframed(targetID: targetID, xp: xp, yp: yp, zp: zp) ? "diamond.fill" : "diamond")
                            .font(.system(size: 9))
                            .foregroundColor(isKeyframed(targetID: targetID, xp: xp, yp: yp, zp: zp) ? .accentColor : Color(white: 0.4))
                    }
                    .buttonStyle(.plain)
                    .help("Keyframe channels")
                }
            }
            HStack(spacing: 6) {
                axisField("X", value: Binding(
                    get: { vector.x },
                    set: { val in
                        if snapEnabled && scene.snapToGrid {
                            let step = scene.snapStep
                            vector.x = round(val / step) * step
                        } else {
                            vector.x = val
                        }
                    }
                ))
                axisField("Y", value: Binding(
                    get: { vector.y },
                    set: { val in
                        if snapEnabled && scene.snapToGrid {
                            let step = scene.snapStep
                            vector.y = round(val / step) * step
                        } else {
                            vector.y = val
                        }
                    }
                ))
                axisField("Z", value: Binding(
                    get: { vector.z },
                    set: { val in
                        if snapEnabled && scene.snapToGrid {
                            let step = scene.snapStep
                            vector.z = round(val / step) * step
                        } else {
                            vector.z = val
                        }
                    }
                ))
            }
        }
        .onChange(of: vector) { newVal in
            if scene.autoKeyframe, let targetID = targetID, let xp = xPath, let yp = yPath, let zp = zPath {
                scene.setKeyframe(targetID: targetID, propertyPath: xp, value: newVal.x)
                scene.setKeyframe(targetID: targetID, propertyPath: yp, value: newVal.y)
                scene.setKeyframe(targetID: targetID, propertyPath: zp, value: newVal.z)
            }
        }
    }

    private func isKeyframed(targetID: UUID, xp: String, yp: String, zp: String) -> Bool {
        scene.hasKeyframe(targetID: targetID, propertyPath: xp) ||
        scene.hasKeyframe(targetID: targetID, propertyPath: yp) ||
        scene.hasKeyframe(targetID: targetID, propertyPath: zp)
    }
    
    private func toggleVectorKeyframes(targetID: UUID, xp: String, yp: String, zp: String) {
        if isKeyframed(targetID: targetID, xp: xp, yp: yp, zp: zp) {
            scene.deleteKeyframe(targetID: targetID, propertyPath: xp)
            scene.deleteKeyframe(targetID: targetID, propertyPath: yp)
            scene.deleteKeyframe(targetID: targetID, propertyPath: zp)
        } else {
            scene.setKeyframe(targetID: targetID, propertyPath: xp, value: vector.x)
            scene.setKeyframe(targetID: targetID, propertyPath: yp, value: vector.y)
            scene.setKeyframe(targetID: targetID, propertyPath: zp, value: vector.z)
        }
    }

    private func axisField(_ axis: String, value: Binding<Float>) -> some View {
        HStack(spacing: 2) {
            Text(axis)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundColor(.accentColor)
                .frame(width: 12)
            TextField("", value: value, format: .number.precision(.fractionLength(2)))
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
                .frame(maxWidth: .infinity)
        }
    }
}

private struct ScalarField: View {
    @EnvironmentObject var scene: KScene
    let label: String
    @Binding var value: Float
    let range: ClosedRange<Float>
    let step: Float

    // Keyframing
    var targetID: UUID? = nil
    var path: String? = nil

    var body: some View {
        HStack {
            Text(label)
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .frame(width: 60, alignment: .leading)
            
            if let targetID = targetID, let path = path {
                Button {
                    if scene.hasKeyframe(targetID: targetID, propertyPath: path) {
                        scene.deleteKeyframe(targetID: targetID, propertyPath: path)
                    } else {
                        scene.setKeyframe(targetID: targetID, propertyPath: path, value: value)
                    }
                } label: {
                    Image(systemName: scene.hasKeyframe(targetID: targetID, propertyPath: path) ? "diamond.fill" : "diamond")
                        .font(.system(size: 9))
                        .foregroundColor(scene.hasKeyframe(targetID: targetID, propertyPath: path) ? .accentColor : Color(white: 0.4))
                }
                .buttonStyle(.plain)
                .help("Keyframe property")
            }
            
            Slider(value: $value, in: range)
            TextField("", value: $value, format: .number.precision(.fractionLength(2)))
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
                .frame(width: 60)
        }
        .onChange(of: value) { newVal in
            if scene.autoKeyframe, let targetID = targetID, let path = path {
                scene.setKeyframe(targetID: targetID, propertyPath: path, value: newVal)
            }
        }
    }
}

private struct ColorField: View {
    @EnvironmentObject var scene: KScene
    let label: String
    @Binding var color: SIMD3<Float>

    // Keyframing
    var targetID: UUID? = nil
    var rPath: String? = nil
    var gPath: String? = nil
    var bPath: String? = nil

    var body: some View {
        HStack {
            Text(label)
                .font(.system(size: 11))
                .foregroundColor(.secondary)
            
            if let targetID = targetID, let rp = rPath, let gp = gPath, let bp = bPath {
                Button {
                    toggleColorKeyframes(targetID: targetID, rp: rp, gp: gp, bp: bp)
                } label: {
                    Image(systemName: isColorKeyframed(targetID: targetID, rp: rp, gp: gp, bp: bp) ? "diamond.fill" : "diamond")
                        .font(.system(size: 9))
                        .foregroundColor(isColorKeyframed(targetID: targetID, rp: rp, gp: gp, bp: bp) ? .accentColor : Color(white: 0.4))
                }
                .buttonStyle(.plain)
                .help("Keyframe color")
            }
            
            Spacer()
            ColorPicker("", selection: Binding(
                get: { Color(red: Double(color.x), green: Double(color.y), blue: Double(color.z)) },
                set: { newColor in
                    let cg = NSColor(newColor).usingColorSpace(.sRGB) ?? .white
                    color = SIMD3<Float>(Float(cg.redComponent), Float(cg.greenComponent), Float(cg.blueComponent))
                }
            ))
            .labelsHidden()
        }
        .onChange(of: color) { newVal in
            if scene.autoKeyframe, let targetID = targetID, let rp = rPath, let gp = gPath, let bp = bPath {
                scene.setKeyframe(targetID: targetID, propertyPath: rp, value: newVal.x)
                scene.setKeyframe(targetID: targetID, propertyPath: gp, value: newVal.y)
                scene.setKeyframe(targetID: targetID, propertyPath: bp, value: newVal.z)
            }
        }
    }

    private func isColorKeyframed(targetID: UUID, rp: String, gp: String, bp: String) -> Bool {
        scene.hasKeyframe(targetID: targetID, propertyPath: rp) ||
        scene.hasKeyframe(targetID: targetID, propertyPath: gp) ||
        scene.hasKeyframe(targetID: targetID, propertyPath: bp)
    }
    
    private func toggleColorKeyframes(targetID: UUID, rp: String, gp: String, bp: String) {
        if isColorKeyframed(targetID: targetID, rp: rp, gp: gp, bp: bp) {
            scene.deleteKeyframe(targetID: targetID, propertyPath: rp)
            scene.deleteKeyframe(targetID: targetID, propertyPath: gp)
            scene.deleteKeyframe(targetID: targetID, propertyPath: bp)
        } else {
            scene.setKeyframe(targetID: targetID, propertyPath: rp, value: color.x)
            scene.setKeyframe(targetID: targetID, propertyPath: gp, value: color.y)
            scene.setKeyframe(targetID: targetID, propertyPath: bp, value: color.z)
        }
    }
}

private struct SceneSettingsInspector: View {
    @EnvironmentObject var scene: KScene

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("SCENE SETTINGS")
                .font(.system(size: 10, weight: .semibold))
                .tracking(1.5)
                .foregroundColor(.secondary)

            ColorField(label: "Clear Color", color: Binding(
                get: { SIMD3<Float>(scene.clearColor.x, scene.clearColor.y, scene.clearColor.z) },
                set: { val in
                    scene.clearColor = SIMD4<Float>(val.x, val.y, val.z, 1.0)
                }
            ))
        }
        .padding(12)
    }
}

private struct PostProcessSettingsInspector: View {
    @EnvironmentObject var scene: KScene

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("POST PROCESS & CINE LOOK")
                .font(.system(size: 10, weight: .semibold))
                .tracking(1.5)
                .foregroundColor(.secondary)

            Toggle("Enable Post Processing", isOn: $scene.postProcessEnabled)
                .toggleStyle(.switch)
                .controlSize(.small)

            if scene.postProcessEnabled {
                Group {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("VIGNETTE & BLOOM")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.secondary)
                            .padding(.top, 4)
                        
                        ScalarField(label: "Vignette", value: $scene.vignetteIntensity, range: 0.0...1.0, step: 0.05)
                        
                        Toggle("Enable Bloom", isOn: $scene.bloomEnabled)
                            .toggleStyle(.switch)
                            .controlSize(.small)
                        
                        if scene.bloomEnabled {
                            ScalarField(label: "Intensity", value: $scene.bloomIntensity, range: 0.0...3.0, step: 0.1)
                            ScalarField(label: "Threshold", value: $scene.bloomThreshold, range: 0.1...3.0, step: 0.1)
                        }
                    }
                    
                    Divider().overlay(Color(white: 0.05))

                    VStack(alignment: .leading, spacing: 6) {
                        Text("COLOR GRADING")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.secondary)
                            .padding(.top, 4)

                        ScalarField(label: "Saturation", value: $scene.saturation, range: 0.0...2.0, step: 0.05)
                        ScalarField(label: "Contrast", value: $scene.contrast, range: 0.5...2.0, step: 0.05)
                        ScalarField(label: "Brightness", value: $scene.brightness, range: 0.5...2.0, step: 0.05)
                        
                        ColorField(label: "Lift", color: $scene.lift)
                        ColorField(label: "Gamma", color: $scene.gamma)
                        ColorField(label: "Gain", color: $scene.gain)
                    }

                    Divider().overlay(Color(white: 0.05))

                    VStack(alignment: .leading, spacing: 6) {
                        Text("3D LUT")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.secondary)
                            .padding(.top, 4)

                        HStack {
                            Text("Active:")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                            Text(scene.lutName)
                                .font(.system(size: 11, weight: .semibold))
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                        }

                        HStack {
                            Button("Load .cube...") {
                                selectLutFile()
                            }
                            .controlSize(.small)

                            if scene.lutName != "None" {
                                Button("Clear") {
                                    scene.clearLUT()
                                }
                                .controlSize(.small)
                            }
                        }
                    }

                    Divider().overlay(Color(white: 0.05))

                    VStack(alignment: .leading, spacing: 6) {
                        Text("CINEMATIC OVERLAYS")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.secondary)
                            .padding(.top, 4)

                        HStack {
                            Text("Aspect Mask")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                            Spacer()
                            Picker("", selection: $scene.aspectOverlay) {
                                Text("Off").tag(0)
                                Text("2.39:1 Cinema").tag(1)
                                Text("1.85:1 Flat").tag(2)
                                Text("1:1 Square").tag(3)
                            }
                            .labelsHidden()
                            .controlSize(.small)
                            .fixedSize()
                        }

                        Toggle("Show Safe Frames", isOn: $scene.showSafeFrame)
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }
                }
            }
        }
        .padding(12)
    }

    private func selectLutFile() {
        let panel = NSOpenPanel()
        if let cubeType = UTType(filenameExtension: "cube") {
            panel.allowedContentTypes = [cubeType]
        }
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try scene.loadLUT(from: url)
            } catch {
                print("Failed to load LUT: \(error)")
            }
        }
    }
}

