import Foundation
import Metal
import simd

struct LineVertex {
    var position: SIMD3<Float>
    var color: SIMD3<Float>
}

/// Static line geometry: ground grid on XZ plane + world XYZ axes.
final class GridMesh {
    let vertexBuffer: MTLBuffer
    let vertexCount: Int

    init(device: MTLDevice, halfExtent: Int = 10, axisLength: Float = 4.0) {
        var vertices: [LineVertex] = []

        let majorColor = SIMD3<Float>(0.30, 0.30, 0.34)
        let minorColor = SIMD3<Float>(0.18, 0.18, 0.21)
        let limit = Float(halfExtent)

        // Lines parallel to X axis (varying Z)
        for i in -halfExtent...halfExtent {
            let z = Float(i)
            let isMajor = (i == 0) || (i % 5 == 0)
            // World X axis itself is drawn separately (red), skip the i==0 line on X-direction (z==0).
            if i == 0 { continue }
            let c = isMajor ? majorColor : minorColor
            vertices.append(LineVertex(position: SIMD3(-limit, 0, z), color: c))
            vertices.append(LineVertex(position: SIMD3( limit, 0, z), color: c))
        }
        // Lines parallel to Z axis (varying X)
        for i in -halfExtent...halfExtent {
            let x = Float(i)
            let isMajor = (i == 0) || (i % 5 == 0)
            if i == 0 { continue }
            let c = isMajor ? majorColor : minorColor
            vertices.append(LineVertex(position: SIMD3(x, 0, -limit), color: c))
            vertices.append(LineVertex(position: SIMD3(x, 0,  limit), color: c))
        }

        // World axes (only positive halves so origin reads cleanly).
        let xColor = SIMD3<Float>(0.95, 0.30, 0.35)
        let yColor = SIMD3<Float>(0.45, 0.90, 0.45)
        let zColor = SIMD3<Float>(0.35, 0.55, 0.95)
        // X axis: full length both sides for the ground reference
        vertices.append(LineVertex(position: SIMD3(-axisLength, 0, 0), color: xColor * 0.5))
        vertices.append(LineVertex(position: SIMD3( axisLength, 0, 0), color: xColor))
        // Z axis: full length both sides
        vertices.append(LineVertex(position: SIMD3(0, 0, -axisLength), color: zColor * 0.5))
        vertices.append(LineVertex(position: SIMD3(0, 0,  axisLength), color: zColor))
        // Y axis: from origin upward only
        vertices.append(LineVertex(position: SIMD3(0, 0, 0),           color: yColor * 0.6))
        vertices.append(LineVertex(position: SIMD3(0, axisLength, 0),  color: yColor))

        guard let vb = device.makeBuffer(
            bytes: vertices,
            length: MemoryLayout<LineVertex>.stride * vertices.count,
            options: [.storageModeShared]
        ) else {
            fatalError("Failed to allocate grid vertex buffer")
        }
        self.vertexBuffer = vb
        self.vertexCount = vertices.count
    }
}
