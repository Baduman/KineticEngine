import Foundation
import simd

struct KLight: Codable, Equatable {
    enum LightType: String, Codable {
        case directional
        case point
    }
    var type: LightType = .directional
    var color: SIMD3<Float> = SIMD3<Float>(1.0, 1.0, 1.0)
    var intensity: Float = 1.0
}

final class Entity: Identifiable, ObservableObject {
    let id = UUID()
    @Published var name: String
    @Published var transform: Transform
    @Published var color: SIMD3<Float>
    @Published var meshKind: MeshKind
    @Published var isVisible: Bool
    @Published var parentID: UUID?
    @Published var isGroup: Bool
    
    // Milestone 3 Additions
    @Published var light: KLight?
    @Published var metallic: Float
    @Published var roughness: Float

    init(name: String,
         transform: Transform = Transform(),
         color: SIMD3<Float> = SIMD3<Float>(0.85, 0.85, 0.9),
         meshKind: MeshKind = .cube,
         isVisible: Bool = true,
         parentID: UUID? = nil,
         isGroup: Bool = false,
         light: KLight? = nil,
         metallic: Float = 0.0,
         roughness: Float = 0.5) {
        self.name = name
        self.transform = transform
        self.color = color
        self.meshKind = meshKind
        self.isVisible = isVisible
        self.parentID = parentID
        self.isGroup = isGroup
        self.light = light
        self.metallic = metallic
        self.roughness = roughness
    }
}

enum MeshKind: Codable, Equatable, Hashable, Identifiable {
    case cube
    case sphere
    case plane
    case cylinder
    case custom(assetID: UUID, displayName: String)

    var id: String {
        switch self {
        case .cube:     return "cube"
        case .sphere:   return "sphere"
        case .plane:    return "plane"
        case .cylinder: return "cylinder"
        case .custom(let assetID, _): return "custom-\(assetID.uuidString)"
        }
    }

    static var primitives: [MeshKind] {
        [.cube, .sphere, .plane, .cylinder]
    }

    var displayName: String {
        switch self {
        case .cube:     return "Cube"
        case .sphere:   return "Sphere"
        case .plane:    return "Plane"
        case .cylinder: return "Cylinder"
        case .custom(_, let name): return name
        }
    }

    var symbolName: String {
        switch self {
        case .cube:     return "cube.fill"
        case .sphere:   return "circle.fill"
        case .plane:    return "rectangle.fill"
        case .cylinder: return "cylinder.fill"
        case .custom:   return "shippingbox.fill"
        }
    }

    var localBounds: AABB {
        switch self {
        case .cube, .sphere, .cylinder:
            return AABB.unit
        case .plane:
            return AABB(
                min: SIMD3<Float>(-0.5, -0.02, -0.5),
                max: SIMD3<Float>( 0.5,  0.02,  0.5)
            )
        case .custom:
            return AABB.unit
        }
    }

    enum CodingKeys: String, CodingKey {
        case type
        case assetID
        case displayName
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(String.self, forKey: .type)
        switch type {
        case "cube": self = .cube
        case "sphere": self = .sphere
        case "plane": self = .plane
        case "cylinder": self = .cylinder
        case "custom":
            let assetID = try container.decode(UUID.self, forKey: .assetID)
            let displayName = try container.decode(String.self, forKey: .displayName)
            self = .custom(assetID: assetID, displayName: displayName)
        default:
            throw DecodingError.dataCorruptedError(forKey: .type, in: container, debugDescription: "Unknown mesh type")
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .cube:
            try container.encode("cube", forKey: .type)
        case .sphere:
            try container.encode("sphere", forKey: .type)
        case .plane:
            try container.encode("plane", forKey: .type)
        case .cylinder:
            try container.encode("cylinder", forKey: .type)
        case .custom(let assetID, let displayName):
            try container.encode("custom", forKey: .type)
            try container.encode(assetID, forKey: .assetID)
            try container.encode(displayName, forKey: .displayName)
        }
    }
}
