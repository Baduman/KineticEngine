import Foundation
import simd

enum GLTFParser {
    struct GLTFJSON: Decodable {
        let accessors: [GLTFAccessor]?
        let bufferViews: [GLTFBufferView]?
        let buffers: [GLTFBuffer]?
        let meshes: [GLTFMesh]?
    }

    struct GLTFAccessor: Decodable {
        let bufferView: Int?
        let byteOffset: Int?
        let componentType: Int
        let count: Int
        let type: String
    }

    struct GLTFBufferView: Decodable {
        let buffer: Int
        let byteOffset: Int?
        let byteLength: Int
        let byteStride: Int?
    }

    struct GLTFBuffer: Decodable {
        let byteLength: Int
        let uri: String?
    }

    struct GLTFMesh: Decodable {
        let name: String?
        let primitives: [GLTFPrimitive]
    }

    struct GLTFPrimitive: Decodable {
        let attributes: [String: Int]
        let indices: Int?
    }

    private static func resolveBuffer(uri: String?, relativeTo baseURL: URL) -> Data? {
        guard let uri = uri else { return nil }
        if uri.hasPrefix("data:") {
            guard let commaIndex = uri.firstIndex(of: ",") else { return nil }
            let base64String = String(uri[uri.index(after: commaIndex)...])
            return Data(base64Encoded: base64String)
        } else {
            let url = baseURL.deletingLastPathComponent().appendingPathComponent(uri)
            return try? Data(contentsOf: url)
        }
    }

    static func parse(from url: URL) throws -> (vertices: [Vertex], indices: [UInt16], name: String, boundsMin: SIMD3<Float>, boundsMax: SIMD3<Float>) {
        let data = try Data(contentsOf: url)
        let json = try JSONDecoder().decode(GLTFJSON.self, from: data)

        guard let meshes = json.meshes, let firstMesh = meshes.first, let primitive = firstMesh.primitives.first else {
            throw NSError(domain: "GLTFParser", code: 1, userInfo: [NSLocalizedDescriptionKey: "No meshes found in glTF file"])
        }

        var bufferDatas: [Data] = []
        if let buffers = json.buffers {
            for buf in buffers {
                if let resolved = resolveBuffer(uri: buf.uri, relativeTo: url) {
                    bufferDatas.append(resolved)
                } else {
                    throw NSError(domain: "GLTFParser", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to resolve buffer uri: \(buf.uri ?? "nil")"])
                }
            }
        }

        func readAccessor<T>(_ index: Int, componentSize: Int, transform: (UnsafeRawBufferPointer, Int) -> T) -> [T] {
            guard let accessors = json.accessors, index < accessors.count else { return [] }
            let accessor = accessors[index]
            guard let bufferViews = json.bufferViews, let bvIdx = accessor.bufferView, bvIdx < bufferViews.count else { return [] }
            let bv = bufferViews[bvIdx]

            let bufferData = bufferDatas[bv.buffer]
            let bvOffset = bv.byteOffset ?? 0
            let accOffset = accessor.byteOffset ?? 0
            let totalOffset = bvOffset + accOffset

            let stride = bv.byteStride ?? componentSize

            var results: [T] = []
            bufferData.withUnsafeBytes { rawBytes in
                for i in 0..<accessor.count {
                    let elementOffset = totalOffset + (i * stride)
                    guard elementOffset + componentSize <= bufferData.count else { break }
                    let slice = UnsafeRawBufferPointer(start: rawBytes.baseAddress?.advanced(by: elementOffset), count: componentSize)
                    results.append(transform(slice, accessor.componentType))
                }
            }
            return results
        }

        guard let posAccessorIdx = primitive.attributes["POSITION"] else {
            throw NSError(domain: "GLTFParser", code: 3, userInfo: [NSLocalizedDescriptionKey: "POSITION attribute missing"])
        }
        let positions = readAccessor(posAccessorIdx, componentSize: 12) { slice, _ -> SIMD3<Float> in
            let x = slice.load(fromByteOffset: 0, as: Float.self)
            let y = slice.load(fromByteOffset: 4, as: Float.self)
            let z = slice.load(fromByteOffset: 8, as: Float.self)
            return SIMD3<Float>(x, y, z)
        }

        var normals: [SIMD3<Float>] = []
        if let normAccessorIdx = primitive.attributes["NORMAL"] {
            normals = readAccessor(normAccessorIdx, componentSize: 12) { slice, _ -> SIMD3<Float> in
                let x = slice.load(fromByteOffset: 0, as: Float.self)
                let y = slice.load(fromByteOffset: 4, as: Float.self)
                let z = slice.load(fromByteOffset: 8, as: Float.self)
                return SIMD3<Float>(x, y, z)
            }
        } else {
            normals = Array(repeating: SIMD3<Float>(0, 1, 0), count: positions.count)
        }

        var indices: [UInt16] = []
        if let indicesAccessorIdx = primitive.indices, let accessors = json.accessors, indicesAccessorIdx < accessors.count {
            let accessor = accessors[indicesAccessorIdx]
            let size: Int
            if accessor.componentType == 5125 { // UInt32
                size = 4
            } else if accessor.componentType == 5123 { // UInt16
                size = 2
            } else { // UInt8
                size = 1
            }
            indices = readAccessor(indicesAccessorIdx, componentSize: size) { slice, compType -> UInt16 in
                if compType == 5123 { // unsigned short
                    return slice.load(as: UInt16.self)
                } else if compType == 5125 { // unsigned int
                    return UInt16(slice.load(as: UInt32.self) & 0xFFFF)
                } else if compType == 5121 { // unsigned byte
                    return UInt16(slice.load(as: UInt8.self))
                }
                return 0
            }
        } else {
            indices = (0..<UInt16(positions.count)).map { $0 }
        }

        var vertices: [Vertex] = []
        for i in 0..<positions.count {
            vertices.append(Vertex(position: positions[i], normal: normals.indices.contains(i) ? normals[i] : SIMD3<Float>(0, 1, 0)))
        }

        // Calculate bounding box min/max
        var minX = Float.infinity, minY = Float.infinity, minZ = Float.infinity
        var maxX = -Float.infinity, maxY = -Float.infinity, maxZ = -Float.infinity
        for p in positions {
            minX = min(minX, p.x); minY = min(minY, p.y); minZ = min(minZ, p.z)
            maxX = max(maxX, p.x); maxY = max(maxY, p.y); maxZ = max(maxZ, p.z)
        }
        let boundsMin = SIMD3<Float>(minX == .infinity ? -0.5 : minX, minY == .infinity ? -0.5 : minY, minZ == .infinity ? -0.5 : minZ)
        let boundsMax = SIMD3<Float>(maxX == -.infinity ? 0.5 : maxX, maxY == -.infinity ? 0.5 : maxY, maxZ == -.infinity ? 0.5 : maxZ)

        return (vertices, indices, firstMesh.name ?? "glTF Mesh", boundsMin, boundsMax)
    }
}
