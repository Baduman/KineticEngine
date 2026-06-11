import Foundation
import Combine
import simd

final class KScene: ObservableObject {
    @Published var entities: [Entity] = []
    @Published var selectedEntityIDs: Set<UUID> = []
    @Published var camera: Camera = Camera()
    @Published var clearColor: SIMD4<Float> = SIMD4<Float>(0.07, 0.08, 0.10, 1.0)
    
    // Editor Modes
    @Published var isXRay: Bool = false
    @Published var isWireframe: Bool = false
    @Published var snapToGrid: Bool = false
    @Published var snapStep: Float = 0.5

    /// The "primary" selection used by the inspector — the last entity
    /// selected, or the only one if there's a single selection.
    @Published var primarySelectionID: UUID?

    // Milestone 3 custom assets
    @Published var assets: [UUID: MeshAssetDTO] = [:]

    // Milestone 4 Timeline & Animation properties
    static let cameraID = UUID(uuidString: "ca7eca7e-ca7e-ca7e-ca7e-ca7eca7eca7e")!
    @Published var currentTime: Double = 0.0
    @Published var duration: Double = 10.0
    @Published var fps: Double = 24.0
    @Published var isPlaying: Bool = false
    @Published var autoKeyframe: Bool = false
    @Published var loopEnabled: Bool = true
    @Published var animations: [UUID: EntityAnimation] = [:]
    @Published var activeTrackForCurveEditing: AnimationTrack? = nil

    // Milestone 5 Post-processing settings
    @Published var postProcessEnabled: Bool = true
    @Published var vignetteIntensity: Float = 0.4
    @Published var bloomEnabled: Bool = true
    @Published var bloomIntensity: Float = 0.5
    @Published var bloomThreshold: Float = 1.0
    @Published var saturation: Float = 1.0
    @Published var contrast: Float = 1.0
    @Published var brightness: Float = 1.0
    @Published var lift: SIMD3<Float> = .zero
    @Published var gamma: SIMD3<Float> = SIMD3<Float>(1.0, 1.0, 1.0)
    @Published var gain: SIMD3<Float> = SIMD3<Float>(1.0, 1.0, 1.0)
    @Published var aspectOverlay: Int = 0 // 0: Off, 1: 2.39:1, 2: 1.85:1, 3: 1:1
    @Published var showSafeFrame: Bool = false
    @Published var lutName: String = "None"
    var lutDataSize: Int = 0
    var lutPixels: [Float] = []
    weak var activeRenderer: Renderer?

    // Forward changes from nested ObservableObjects so SwiftUI/Renderer observe them.
    private var cancellables: Set<AnyCancellable> = []

    init() {
        camera.objectWillChange
            .sink { [weak self] in self?.objectWillChange.send() }
            .store(in: &cancellables)
    }

    func add(_ entity: Entity) {
        observe(entity)
        entities.append(entity)
        if selectedEntityIDs.isEmpty {
            select(entity.id)
        }
    }

    func addLight(type: KLight.LightType) {
        let n = entities.filter { $0.light != nil }.count
        let lightEntity = Entity(
            name: "\(type == .directional ? "Dir" : "Point") Light \(n + 1)",
            transform: Transform(
                position: SIMD3<Float>(0, 2.5, 0),
                rotationEuler: type == .directional ? SIMD3<Float>(-0.6, 0.5, 0) : .zero
            ),
            color: SIMD3<Float>(1.0, 0.95, 0.85),
            meshKind: .sphere,
            isVisible: true,
            parentID: nil,
            isGroup: false,
            light: KLight(type: type, color: SIMD3<Float>(1, 1, 1), intensity: 1.0)
        )
        add(lightEntity)
        select(lightEntity.id)
    }

    func addCustomMesh(vertices: [Vertex], indices: [UInt16], name: String, boundsMin: SIMD3<Float>, boundsMax: SIMD3<Float>) {
        let assetID = UUID()
        let vertexDTOs = vertices.map { VertexDTO(px: $0.position.x, py: $0.position.y, pz: $0.position.z, nx: $0.normal.x, ny: $0.normal.y, nz: $0.normal.z) }
        let assetDTO = MeshAssetDTO(id: assetID, name: name, vertices: vertexDTOs, indices: indices, boundsMin: boundsMin, boundsMax: boundsMax)
        assets[assetID] = assetDTO

        let entity = Entity(
            name: name,
            transform: Transform(),
            color: SIMD3<Float>(0.85, 0.85, 0.9),
            meshKind: .custom(assetID: assetID, displayName: name)
        )
        add(entity)
        select(entity.id)
    }

    func select(_ id: UUID, additive: Bool = false) {
        if additive {
            if selectedEntityIDs.contains(id) {
                selectedEntityIDs.remove(id)
                if primarySelectionID == id {
                    primarySelectionID = selectedEntityIDs.first
                }
            } else {
                selectedEntityIDs.insert(id)
                primarySelectionID = id
            }
        } else {
            selectedEntityIDs = [id]
            primarySelectionID = id
        }
    }

    func isEntityEffectivelyVisible(_ entity: Entity) -> Bool {
        if !entity.isVisible { return false }
        var parent = entity.parentID
        while let pId = parent {
            if let p = entities.first(where: { $0.id == pId }) {
                if !p.isVisible { return false }
                parent = p.parentID
            } else {
                break
            }
        }
        return true
    }

    func groupSelected() {
        let selected = entities.filter { selectedEntityIDs.contains($0.id) }
        guard !selected.isEmpty else { return }

        let n = entities.filter { $0.isGroup }.count
        let group = Entity(
            name: "Group \(n + 1)",
            transform: Transform(),
            color: SIMD3<Float>(0.5, 0.5, 0.5),
            meshKind: .cube,
            isVisible: true,
            parentID: nil,
            isGroup: true
        )

        // Find a common parent if any, or default to nil
        let firstParent = selected.first?.parentID
        let allHaveSameParent = selected.allSatisfy { $0.parentID == firstParent }
        if allHaveSameParent {
            group.parentID = firstParent
        }

        observe(group)
        entities.append(group)

        for item in selected {
            item.parentID = group.id
        }

        selectedEntityIDs = [group.id]
        primarySelectionID = group.id
        objectWillChange.send()
    }

    func ungroupSelected() {
        let selectedGroups = entities.filter { selectedEntityIDs.contains($0.id) && $0.isGroup }
        guard !selectedGroups.isEmpty else { return }

        for group in selectedGroups {
            let children = entities.filter { $0.parentID == group.id }
            for child in children {
                child.parentID = group.parentID
            }
            entities.removeAll { $0.id == group.id }
            selectedEntityIDs.remove(group.id)
        }
        primarySelectionID = entities.first?.id
        if let pid = primarySelectionID { selectedEntityIDs = [pid] }
        objectWillChange.send()
    }

    func deleteSelected() {
        guard !selectedEntityIDs.isEmpty else { return }

        var toDelete = Set<UUID>()
        func collectRecursiveChildren(of parentID: UUID) {
            let children = entities.filter { $0.parentID == parentID }
            for child in children {
                if !toDelete.contains(child.id) {
                    toDelete.insert(child.id)
                    if child.isGroup {
                        collectRecursiveChildren(of: child.id)
                    }
                }
            }
        }

        for id in selectedEntityIDs {
            toDelete.insert(id)
            if let entity = entities.first(where: { $0.id == id }), entity.isGroup {
                collectRecursiveChildren(of: id)
            }
        }

        entities.removeAll { toDelete.contains($0.id) }
        selectedEntityIDs.removeAll()
        primarySelectionID = entities.first?.id
        if let pid = primarySelectionID { selectedEntityIDs = [pid] }
    }

    func duplicateSelected() {
        let selected = entities.filter { selectedEntityIDs.contains($0.id) }
        guard !selected.isEmpty else { return }

        var idMap: [UUID: UUID] = [:]
        var duplicatedEntities: [Entity] = []

        var toDuplicate = Set<UUID>()
        func collectChildren(of parentID: UUID) {
            let children = entities.filter { $0.parentID == parentID }
            for child in children {
                if !toDuplicate.contains(child.id) {
                    toDuplicate.insert(child.id)
                    if child.isGroup {
                        collectChildren(of: child.id)
                    }
                }
            }
        }
        for src in selected {
            toDuplicate.insert(src.id)
            if src.isGroup {
                collectChildren(of: src.id)
            }
        }

        let sortedToDuplicate = entities.filter { toDuplicate.contains($0.id) }
        for src in sortedToDuplicate {
            let copy = Entity(
                name: src.name + " Copy",
                transform: Transform(
                    position: src.transform.position + SIMD3<Float>(0.5, 0, 0.5),
                    rotationEuler: src.transform.rotationEuler,
                    scale: src.transform.scale
                ),
                color: src.color,
                meshKind: src.meshKind,
                isVisible: src.isVisible,
                parentID: src.parentID,
                isGroup: src.isGroup,
                light: src.light,
                metallic: src.metallic,
                roughness: src.roughness
            )
            idMap[src.id] = copy.id
            duplicatedEntities.append(copy)
        }

        for copy in duplicatedEntities {
            if let oldParent = copy.parentID, let newParent = idMap[oldParent] {
                copy.parentID = newParent
            }
            observe(copy)
            entities.append(copy)
        }

        let newSelectionIDs = Set(selected.compactMap { idMap[$0.id] })
        selectedEntityIDs = newSelectionIDs
        primarySelectionID = newSelectionIDs.first
        objectWillChange.send()
    }

    var primaryEntity: Entity? {
        guard let id = primarySelectionID else { return nil }
        return entities.first { $0.id == id }
    }

    func evaluateScene(at time: Double) {
        for (targetID, entityAnim) in animations {
            if targetID == KScene.cameraID {
                var pos = camera.position
                var tgt = camera.target
                var fov = camera.fovYDegrees
                
                if let tx = entityAnim.tracks["camera.position.x"] { pos.x = tx.evaluate(at: time, defaultValue: pos.x) }
                if let ty = entityAnim.tracks["camera.position.y"] { pos.y = ty.evaluate(at: time, defaultValue: pos.y) }
                if let tz = entityAnim.tracks["camera.position.z"] { pos.z = tz.evaluate(at: time, defaultValue: pos.z) }
                
                if let tx = entityAnim.tracks["camera.target.x"] { tgt.x = tx.evaluate(at: time, defaultValue: tgt.x) }
                if let ty = entityAnim.tracks["camera.target.y"] { tgt.y = ty.evaluate(at: time, defaultValue: tgt.y) }
                if let tz = entityAnim.tracks["camera.target.z"] { tgt.z = tz.evaluate(at: time, defaultValue: tgt.z) }
                
                if let tf = entityAnim.tracks["camera.fovYDegrees"] { fov = tf.evaluate(at: time, defaultValue: fov) }
                
                camera.position = pos
                camera.target = tgt
                camera.fovYDegrees = fov
            } else if let entity = entities.first(where: { $0.id == targetID }) {
                var pos = entity.transform.position
                var rot = entity.transform.rotationEuler
                var scl = entity.transform.scale
                var col = entity.color
                var met = entity.metallic
                var rgh = entity.roughness
                
                if let tx = entityAnim.tracks["transform.position.x"] { pos.x = tx.evaluate(at: time, defaultValue: pos.x) }
                if let ty = entityAnim.tracks["transform.position.y"] { pos.y = ty.evaluate(at: time, defaultValue: pos.y) }
                if let tz = entityAnim.tracks["transform.position.z"] { pos.z = tz.evaluate(at: time, defaultValue: pos.z) }
                
                if let tx = entityAnim.tracks["transform.rotationEuler.x"] { rot.x = tx.evaluate(at: time, defaultValue: rot.x) }
                if let ty = entityAnim.tracks["transform.rotationEuler.y"] { rot.y = ty.evaluate(at: time, defaultValue: rot.y) }
                if let tz = entityAnim.tracks["transform.rotationEuler.z"] { rot.z = tz.evaluate(at: time, defaultValue: rot.z) }
                
                if let tx = entityAnim.tracks["transform.scale.x"] { scl.x = tx.evaluate(at: time, defaultValue: scl.x) }
                if let ty = entityAnim.tracks["transform.scale.y"] { scl.y = ty.evaluate(at: time, defaultValue: scl.y) }
                if let tz = entityAnim.tracks["transform.scale.z"] { scl.z = tz.evaluate(at: time, defaultValue: scl.z) }
                
                if let tc = entityAnim.tracks["color.x"] { col.x = tc.evaluate(at: time, defaultValue: col.x) }
                if let tc = entityAnim.tracks["color.y"] { col.y = tc.evaluate(at: time, defaultValue: col.y) }
                if let tc = entityAnim.tracks["color.z"] { col.z = tc.evaluate(at: time, defaultValue: col.z) }
                
                if let tm = entityAnim.tracks["metallic"] { met = tm.evaluate(at: time, defaultValue: met) }
                if let tr = entityAnim.tracks["roughness"] { rgh = tr.evaluate(at: time, defaultValue: rgh) }
                
                entity.transform.position = pos
                entity.transform.rotationEuler = rot
                entity.transform.scale = scl
                entity.color = col
                entity.metallic = met
                entity.roughness = rgh
                
                if var light = entity.light {
                    var lcol = light.color
                    var lint = light.intensity
                    if let tc = entityAnim.tracks["light.color.x"] { lcol.x = tc.evaluate(at: time, defaultValue: lcol.x) }
                    if let tc = entityAnim.tracks["light.color.y"] { lcol.y = tc.evaluate(at: time, defaultValue: lcol.y) }
                    if let tc = entityAnim.tracks["light.color.z"] { lcol.z = tc.evaluate(at: time, defaultValue: lcol.z) }
                    if let ti = entityAnim.tracks["light.intensity"] { lint = ti.evaluate(at: time, defaultValue: lint) }
                    light.color = lcol
                    light.intensity = lint
                    entity.light = light
                }
            }
        }
    }

    func setKeyframe(targetID: UUID, propertyPath: String, value: Float) {
        let snappedTime = Double(round(currentTime * fps)) / fps
        
        var entityAnim = animations[targetID] ?? EntityAnimation(targetID: targetID)
        var track = entityAnim.tracks[propertyPath] ?? AnimationTrack(propertyPath: propertyPath)
        
        if let idx = track.keyframes.firstIndex(where: { abs($0.time - snappedTime) < 0.001 }) {
            track.keyframes[idx].value = value
        } else {
            let kf = Keyframe(time: snappedTime, value: value)
            track.keyframes.append(kf)
        }
        
        track.sortKeyframes()
        entityAnim.tracks[propertyPath] = track
        animations[targetID] = entityAnim
        
        if activeTrackForCurveEditing?.propertyPath == propertyPath && activeTrackForCurveEditing?.id == track.id {
            activeTrackForCurveEditing = track
        }
        
        objectWillChange.send()
    }

    func hasKeyframe(targetID: UUID, propertyPath: String) -> Bool {
        let snappedTime = Double(round(currentTime * fps)) / fps
        guard let anim = animations[targetID], let track = anim.tracks[propertyPath] else { return false }
        return track.keyframes.contains(where: { abs($0.time - snappedTime) < 0.001 })
    }
    
    func deleteKeyframe(targetID: UUID, propertyPath: String) {
        let snappedTime = Double(round(currentTime * fps)) / fps
        guard var anim = animations[targetID], var track = anim.tracks[propertyPath] else { return }
        track.keyframes.removeAll(where: { abs($0.time - snappedTime) < 0.001 })
        
        if track.keyframes.isEmpty {
            anim.tracks.removeValue(forKey: propertyPath)
        } else {
            anim.tracks[propertyPath] = track
        }
        
        if anim.tracks.isEmpty {
            animations.removeValue(forKey: targetID)
        } else {
            animations[targetID] = anim
        }
        
        if activeTrackForCurveEditing?.propertyPath == propertyPath && activeTrackForCurveEditing?.id == track.id {
            activeTrackForCurveEditing = track.keyframes.isEmpty ? nil : track
        }
        
        objectWillChange.send()
    }

    func observe(_ entity: Entity) {
        entity.objectWillChange
            .sink { [weak self] in self?.objectWillChange.send() }
            .store(in: &cancellables)
    }

    func loadLUT(from url: URL) throws {
        let (size, pixels) = try LUTParser.parse(url: url)
        self.lutDataSize = size
        self.lutPixels = pixels
        self.lutName = url.lastPathComponent
        objectWillChange.send()
    }
    
    func clearLUT() {
        self.lutDataSize = 0
        self.lutPixels = []
        self.lutName = "None"
        objectWillChange.send()
    }

    func worldMatrix(for entity: Entity) -> float4x4 {
        var matrix = entity.transform.matrix
        var parentID = entity.parentID
        while let pId = parentID {
            if let parent = entities.first(where: { $0.id == pId }) {
                matrix = parent.transform.matrix * matrix
                parentID = parent.parentID
            } else {
                break
            }
        }
        return matrix
    }
    
    func worldPosition(for entity: Entity) -> SIMD3<Float> {
        let m = worldMatrix(for: entity)
        return SIMD3<Float>(m.columns.3.x, m.columns.3.y, m.columns.3.z)
    }
    
    func isDescendant(_ possibleDescendantID: UUID, of ancestorID: UUID) -> Bool {
        var currentParentID = entities.first(where: { $0.id == possibleDescendantID })?.parentID
        while let pId = currentParentID {
            if pId == ancestorID {
                return true
            }
            currentParentID = entities.first(where: { $0.id == pId })?.parentID
        }
        return false
    }

    static func demoScene() -> KScene {
        let s = KScene()
        let cube = Entity(
            name: "Cube",
            transform: Transform(position: SIMD3<Float>(0, 0, 0)),
            color: SIMD3<Float>(0.30, 0.65, 1.0)
        )
        s.add(cube)
        return s
    }
}
