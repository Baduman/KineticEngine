import Foundation
import Metal
import simd

struct Vertex {
    var position: SIMD3<Float>
    var normal: SIMD3<Float>
}

final class Mesh {
    let vertexBuffer: MTLBuffer
    let indexBuffer: MTLBuffer
    let indexCount: Int

    init(vertices: [Vertex], indices: [UInt16], device: MTLDevice) {
        guard let vb = device.makeBuffer(bytes: vertices,
                                         length: MemoryLayout<Vertex>.stride * vertices.count,
                                         options: [.storageModeShared]) else {
            fatalError("Failed to allocate vertex buffer")
        }
        guard let ib = device.makeBuffer(bytes: indices,
                                         length: MemoryLayout<UInt16>.size * indices.count,
                                         options: [.storageModeShared]) else {
            fatalError("Failed to allocate index buffer")
        }
        self.vertexBuffer = vb
        self.indexBuffer = ib
        self.indexCount = indices.count
    }

    static func make(_ kind: MeshKind, device: MTLDevice) -> Mesh {
        switch kind {
        case .cube:     return cube(device: device)
        case .sphere:   return sphere(device: device)
        case .plane:    return plane(device: device)
        case .cylinder: return cylinder(device: device)
        case .custom:   return cube(device: device)
        }
    }

    static func cube(device: MTLDevice) -> Mesh {
        // 24 vertices (4 per face) so each face has its own normal — flat shading.
        let positions: [SIMD3<Float>] = [
            // +X
            SIMD3( 0.5,-0.5,-0.5), SIMD3( 0.5, 0.5,-0.5), SIMD3( 0.5, 0.5, 0.5), SIMD3( 0.5,-0.5, 0.5),
            // -X
            SIMD3(-0.5,-0.5, 0.5), SIMD3(-0.5, 0.5, 0.5), SIMD3(-0.5, 0.5,-0.5), SIMD3(-0.5,-0.5,-0.5),
            // +Y
            SIMD3(-0.5, 0.5,-0.5), SIMD3(-0.5, 0.5, 0.5), SIMD3( 0.5, 0.5, 0.5), SIMD3( 0.5, 0.5,-0.5),
            // -Y
            SIMD3(-0.5,-0.5, 0.5), SIMD3(-0.5,-0.5,-0.5), SIMD3( 0.5,-0.5,-0.5), SIMD3( 0.5,-0.5, 0.5),
            // +Z
            SIMD3(-0.5,-0.5, 0.5), SIMD3( 0.5,-0.5, 0.5), SIMD3( 0.5, 0.5, 0.5), SIMD3(-0.5, 0.5, 0.5),
            // -Z
            SIMD3( 0.5,-0.5,-0.5), SIMD3(-0.5,-0.5,-0.5), SIMD3(-0.5, 0.5,-0.5), SIMD3( 0.5, 0.5,-0.5),
        ]
        let normals: [SIMD3<Float>] = [
            SIMD3( 1, 0, 0), SIMD3(-1, 0, 0),
            SIMD3( 0, 1, 0), SIMD3( 0,-1, 0),
            SIMD3( 0, 0, 1), SIMD3( 0, 0,-1),
        ]
        var vertices: [Vertex] = []
        for face in 0..<6 {
            let n = normals[face]
            for i in 0..<4 {
                vertices.append(Vertex(position: positions[face * 4 + i], normal: n))
            }
        }
        var indices: [UInt16] = []
        for face in 0..<6 {
            let b = UInt16(face * 4)
            indices += [b, b+1, b+2, b, b+2, b+3]
        }
        return Mesh(vertices: vertices, indices: indices, device: device)
    }

    /// UV sphere, radius 0.5, smooth-shaded.
    static func sphere(device: MTLDevice, latitudeBands: Int = 16, longitudeBands: Int = 32) -> Mesh {
        var vertices: [Vertex] = []
        for lat in 0...latitudeBands {
            let theta = Float(lat) * .pi / Float(latitudeBands)
            let sinT = sin(theta), cosT = cos(theta)
            for lon in 0...longitudeBands {
                let phi = Float(lon) * 2 * .pi / Float(longitudeBands)
                let sinP = sin(phi), cosP = cos(phi)
                let n = SIMD3<Float>(cosP * sinT, cosT, sinP * sinT)
                vertices.append(Vertex(position: n * 0.5, normal: n))
            }
        }
        var indices: [UInt16] = []
        let stride = longitudeBands + 1
        for lat in 0..<latitudeBands {
            for lon in 0..<longitudeBands {
                let a = UInt16(lat * stride + lon)
                let b = UInt16(lat * stride + lon + 1)
                let c = UInt16((lat + 1) * stride + lon)
                let d = UInt16((lat + 1) * stride + lon + 1)
                indices += [a, c, b, b, c, d]
            }
        }
        return Mesh(vertices: vertices, indices: indices, device: device)
    }

    /// 1x1 plane on the XZ ground plane (y = 0), normal pointing +Y.
    static func plane(device: MTLDevice, size: Float = 1.0) -> Mesh {
        let h = size * 0.5
        let n = SIMD3<Float>(0, 1, 0)
        let vertices: [Vertex] = [
            Vertex(position: SIMD3(-h, 0, -h), normal: n),
            Vertex(position: SIMD3( h, 0, -h), normal: n),
            Vertex(position: SIMD3( h, 0,  h), normal: n),
            Vertex(position: SIMD3(-h, 0,  h), normal: n),
        ]
        let indices: [UInt16] = [0, 3, 2, 0, 2, 1]
        return Mesh(vertices: vertices, indices: indices, device: device)
    }

    /// Cylinder along the Y axis: radius 0.5, height 1.0. Smooth side normals, flat caps.
    static func cylinder(device: MTLDevice, segments: Int = 32) -> Mesh {
        var vertices: [Vertex] = []
        var indices: [UInt16] = []
        let r: Float = 0.5
        let halfH: Float = 0.5

        // Side ring (duplicated top/bottom rings for smooth side normals).
        // First the side vertices, then caps.
        let sideStart = UInt16(vertices.count)
        for i in 0...segments {
            let a = Float(i) * 2 * .pi / Float(segments)
            let cosA = cos(a), sinA = sin(a)
            let n = SIMD3<Float>(cosA, 0, sinA)
            // bottom
            vertices.append(Vertex(position: SIMD3(r * cosA, -halfH, r * sinA), normal: n))
            // top
            vertices.append(Vertex(position: SIMD3(r * cosA,  halfH, r * sinA), normal: n))
        }
        for i in 0..<segments {
            let b = sideStart + UInt16(i * 2)
            let t = b + 1
            let bn = b + 2
            let tn = b + 3
            indices += [b, t, tn, b, tn, bn]
        }

        // Top cap (normal +Y)
        let topCenterIndex = UInt16(vertices.count)
        vertices.append(Vertex(position: SIMD3(0,  halfH, 0), normal: SIMD3(0, 1, 0)))
        let topRingStart = UInt16(vertices.count)
        for i in 0...segments {
            let a = Float(i) * 2 * .pi / Float(segments)
            vertices.append(Vertex(
                position: SIMD3(r * cos(a), halfH, r * sin(a)),
                normal: SIMD3(0, 1, 0)
            ))
        }
        for i in 0..<segments {
            indices += [topCenterIndex, topRingStart + UInt16(i), topRingStart + UInt16(i + 1)]
        }

        // Bottom cap (normal -Y)
        let bottomCenterIndex = UInt16(vertices.count)
        vertices.append(Vertex(position: SIMD3(0, -halfH, 0), normal: SIMD3(0, -1, 0)))
        let bottomRingStart = UInt16(vertices.count)
        for i in 0...segments {
            let a = Float(i) * 2 * .pi / Float(segments)
            vertices.append(Vertex(
                position: SIMD3(r * cos(a), -halfH, r * sin(a)),
                normal: SIMD3(0, -1, 0)
            ))
        }
        for i in 0..<segments {
            indices += [bottomCenterIndex, bottomRingStart + UInt16(i + 1), bottomRingStart + UInt16(i)]
        }

        return Mesh(vertices: vertices, indices: indices, device: device)
    }
}

/// Lazily-built cache of GPU mesh resources keyed by MeshKind.
final class MeshRegistry {
    private let device: MTLDevice
    private var cache: [MeshKind: Mesh] = [:]

    init(device: MTLDevice) {
        self.device = device
    }

    func mesh(for kind: MeshKind, scene: KScene?) -> Mesh {
        if let m = cache[kind] { return m }
        
        switch kind {
        case .cube, .sphere, .plane, .cylinder:
            let m = Mesh.make(kind, device: device)
            cache[kind] = m
            return m
        case .custom(let assetID, _):
            if let scene = scene, let asset = scene.assets[assetID] {
                let vertices = asset.vertices.map { v in
                    Vertex(
                        position: SIMD3<Float>(v.px, v.py, v.pz),
                        normal: SIMD3<Float>(v.nx, v.ny, v.nz)
                    )
                }
                let m = Mesh(vertices: vertices, indices: asset.indices, device: device)
                cache[kind] = m
                return m
            } else {
                let m = Mesh.cube(device: device)
                cache[kind] = m
                return m
            }
        }
    }
}
