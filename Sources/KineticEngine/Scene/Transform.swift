import Foundation
import simd

struct Transform: Equatable, Codable {
    var position: SIMD3<Float> = .zero
    var rotationEuler: SIMD3<Float> = .zero // radians, XYZ order
    var scale: SIMD3<Float> = SIMD3<Float>(1, 1, 1)

    var matrix: float4x4 {
        let t = MathUtil.translation(position)
        let rx = MathUtil.rotationX(rotationEuler.x)
        let ry = MathUtil.rotationY(rotationEuler.y)
        let rz = MathUtil.rotationZ(rotationEuler.z)
        let s = MathUtil.scale(scale)
        return t * (ry * rx * rz) * s
    }
}
