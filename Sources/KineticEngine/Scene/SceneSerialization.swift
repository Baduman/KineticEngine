import Foundation
import simd

struct VertexDTO: Codable {
    var px: Float, py: Float, pz: Float
    var nx: Float, ny: Float, nz: Float
}

struct MeshAssetDTO: Codable {
    var id: UUID
    var name: String
    var vertices: [VertexDTO]
    var indices: [UInt16]
    var boundsMin: SIMD3<Float>?
    var boundsMax: SIMD3<Float>?
}

/// On-disk representation of a scene. Versioned so future changes can migrate.
struct SceneDTO: Codable {
    var version: Int = 1
    var entities: [EntityDTO]
    var camera: CameraDTO
    var clearColor: SIMD4<Float>
    var assets: [UUID: MeshAssetDTO]?
    var animations: [UUID: EntityAnimation]?
    
    // Post-processing DTO settings
    var postProcessEnabled: Bool?
    var vignetteIntensity: Float?
    var bloomEnabled: Bool?
    var bloomIntensity: Float?
    var bloomThreshold: Float?
    var saturation: Float?
    var contrast: Float?
    var brightness: Float?
    var lift: SIMD3<Float>?
    var gamma: SIMD3<Float>?
    var gain: SIMD3<Float>?
    var aspectOverlay: Int?
    var showSafeFrame: Bool?
    var lutName: String?
    var lutDataSize: Int?
    var lutPixels: [Float]?
}

struct EntityDTO: Codable {
    var name: String
    var transform: Transform
    var color: SIMD3<Float>
    var meshKind: MeshKind
    var isVisible: Bool = true
    var parentID: UUID? = nil
    var isGroup: Bool = false
    var light: KLight? = nil
    var metallic: Float? = 0.0
    var roughness: Float? = 0.5
}

struct CameraDTO: Codable {
    var position: SIMD3<Float>
    var target: SIMD3<Float>
    var up: SIMD3<Float>
    var fovYDegrees: Float
    var nearZ: Float
    var farZ: Float
}

extension KScene {
    /// Snapshot the scene to a DTO suitable for JSON encoding.
    func toDTO() -> SceneDTO {
        SceneDTO(
            entities: entities.map { e in
                EntityDTO(
                    name: e.name,
                    transform: e.transform,
                    color: e.color,
                    meshKind: e.meshKind,
                    isVisible: e.isVisible,
                    parentID: e.parentID,
                    isGroup: e.isGroup,
                    light: e.light,
                    metallic: e.metallic,
                    roughness: e.roughness
                )
            },
            camera: CameraDTO(
                position: camera.position,
                target: camera.target,
                up: camera.up,
                fovYDegrees: camera.fovYDegrees,
                nearZ: camera.nearZ,
                farZ: camera.farZ
            ),
            clearColor: clearColor,
            assets: assets,
            animations: animations,
            
            postProcessEnabled: postProcessEnabled,
            vignetteIntensity: vignetteIntensity,
            bloomEnabled: bloomEnabled,
            bloomIntensity: bloomIntensity,
            bloomThreshold: bloomThreshold,
            saturation: saturation,
            contrast: contrast,
            brightness: brightness,
            lift: lift,
            gamma: gamma,
            gain: gain,
            aspectOverlay: aspectOverlay,
            showSafeFrame: showSafeFrame,
            lutName: lutName,
            lutDataSize: lutDataSize,
            lutPixels: lutPixels
        )
    }

    /// Replace current contents with the data in the DTO.
    func loadDTO(_ dto: SceneDTO) {
        // Clear existing
        selectedEntityIDs.removeAll()
        primarySelectionID = nil
        entities.removeAll()
        assets.removeAll()

        // Restore camera
        camera.position = dto.camera.position
        camera.target = dto.camera.target
        camera.up = dto.camera.up
        camera.fovYDegrees = dto.camera.fovYDegrees
        camera.nearZ = dto.camera.nearZ
        camera.farZ = dto.camera.farZ

        clearColor = dto.clearColor
        
        // Restore custom assets
        assets = dto.assets ?? [:]
        animations = dto.animations ?? [:]

        // Restore post-processing
        postProcessEnabled = dto.postProcessEnabled ?? true
        vignetteIntensity = dto.vignetteIntensity ?? 0.4
        bloomEnabled = dto.bloomEnabled ?? true
        bloomIntensity = dto.bloomIntensity ?? 0.5
        bloomThreshold = dto.bloomThreshold ?? 1.0
        saturation = dto.saturation ?? 1.0
        contrast = dto.contrast ?? 1.0
        brightness = dto.brightness ?? 1.0
        lift = dto.lift ?? .zero
        gamma = dto.gamma ?? SIMD3<Float>(1, 1, 1)
        gain = dto.gain ?? SIMD3<Float>(1, 1, 1)
        aspectOverlay = dto.aspectOverlay ?? 0
        showSafeFrame = dto.showSafeFrame ?? false
        lutName = dto.lutName ?? "None"
        lutDataSize = dto.lutDataSize ?? 0
        lutPixels = dto.lutPixels ?? []

        // Restore entities
        for ed in dto.entities {
            let entity = Entity(
                name: ed.name,
                transform: ed.transform,
                color: ed.color,
                meshKind: ed.meshKind,
                isVisible: ed.isVisible,
                parentID: ed.parentID,
                isGroup: ed.isGroup,
                light: ed.light,
                metallic: ed.metallic ?? 0.0,
                roughness: ed.roughness ?? 0.5
            )
            observe(entity)
            entities.append(entity)
        }
        if let first = entities.first {
            primarySelectionID = first.id
            selectedEntityIDs = [first.id]
        }
        objectWillChange.send()
    }

    // MARK: - File I/O

    func save(to url: URL) throws {
        let dto = toDTO()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(dto)
        try data.write(to: url, options: .atomic)
    }

    func load(from url: URL) throws {
        let data = try Data(contentsOf: url)
        let dto = try JSONDecoder().decode(SceneDTO.self, from: data)
        loadDTO(dto)
    }
}
