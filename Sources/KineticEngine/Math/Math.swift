import simd

struct AABB {
    var min: SIMD3<Float>
    var max: SIMD3<Float>

    static let unit = AABB(min: SIMD3(-0.5, -0.5, -0.5), max: SIMD3(0.5, 0.5, 0.5))

    var corners: [SIMD3<Float>] {
        [
            SIMD3(min.x, min.y, min.z),
            SIMD3(max.x, min.y, min.z),
            SIMD3(max.x, max.y, min.z),
            SIMD3(min.x, max.y, min.z),
            SIMD3(min.x, min.y, max.z),
            SIMD3(max.x, min.y, max.z),
            SIMD3(max.x, max.y, max.z),
            SIMD3(min.x, max.y, max.z),
        ]
    }

    /// Indices into `corners` that form the 12 edges of the box.
    static let edgeIndices: [(Int, Int)] = [
        (0,1),(1,2),(2,3),(3,0),
        (4,5),(5,6),(6,7),(7,4),
        (0,4),(1,5),(2,6),(3,7)
    ]
}

enum MathUtil {
    static func perspective(fovYRadians: Float, aspect: Float, near: Float, far: Float) -> float4x4 {
        let ys = 1 / tan(fovYRadians * 0.5)
        let xs = ys / aspect
        let zs = far / (near - far)
        return float4x4(columns: (
            SIMD4<Float>(xs, 0,  0,           0),
            SIMD4<Float>(0,  ys, 0,           0),
            SIMD4<Float>(0,  0,  zs,         -1),
            SIMD4<Float>(0,  0,  zs * near,   0)
        ))
    }

    static func lookAt(eye: SIMD3<Float>, center: SIMD3<Float>, up: SIMD3<Float>) -> float4x4 {
        let z = simd_normalize(eye - center)
        let x = simd_normalize(simd_cross(up, z))
        let y = simd_cross(z, x)
        let t = SIMD3<Float>(-simd_dot(x, eye), -simd_dot(y, eye), -simd_dot(z, eye))
        return float4x4(columns: (
            SIMD4<Float>(x.x, y.x, z.x, 0),
            SIMD4<Float>(x.y, y.y, z.y, 0),
            SIMD4<Float>(x.z, y.z, z.z, 0),
            SIMD4<Float>(t.x, t.y, t.z, 1)
        ))
    }

    static func translation(_ t: SIMD3<Float>) -> float4x4 {
        var m = matrix_identity_float4x4
        m.columns.3 = SIMD4<Float>(t.x, t.y, t.z, 1)
        return m
    }

    static func scale(_ s: SIMD3<Float>) -> float4x4 {
        return float4x4(diagonal: SIMD4<Float>(s.x, s.y, s.z, 1))
    }

    static func rotationX(_ a: Float) -> float4x4 {
        let c = cos(a), s = sin(a)
        return float4x4(columns: (
            SIMD4<Float>(1, 0, 0, 0),
            SIMD4<Float>(0, c, s, 0),
            SIMD4<Float>(0,-s, c, 0),
            SIMD4<Float>(0, 0, 0, 1)
        ))
    }

    static func rotationY(_ a: Float) -> float4x4 {
        let c = cos(a), s = sin(a)
        return float4x4(columns: (
            SIMD4<Float>(c, 0,-s, 0),
            SIMD4<Float>(0, 1, 0, 0),
            SIMD4<Float>(s, 0, c, 0),
            SIMD4<Float>(0, 0, 0, 1)
        ))
    }

    static func rotationZ(_ a: Float) -> float4x4 {
        let c = cos(a), s = sin(a)
        return float4x4(columns: (
            SIMD4<Float>( c, s, 0, 0),
            SIMD4<Float>(-s, c, 0, 0),
            SIMD4<Float>( 0, 0, 1, 0),
            SIMD4<Float>( 0, 0, 0, 1)
        ))
    }

    /// Ray-AABB intersection (slab method). Returns nearest positive t, or nil if no hit.
    static func rayAABB(origin: SIMD3<Float>, direction: SIMD3<Float>, box: AABB) -> Float? {
        var tmin: Float = -.infinity
        var tmax: Float =  .infinity
        let bMin = box.min, bMax = box.max
        for i in 0..<3 {
            let o = origin[i]
            let d = direction[i]
            if abs(d) < 1e-7 {
                if o < bMin[i] || o > bMax[i] { return nil }
            } else {
                let t1 = (bMin[i] - o) / d
                let t2 = (bMax[i] - o) / d
                tmin = Swift.max(tmin, Swift.min(t1, t2))
                tmax = Swift.min(tmax, Swift.max(t1, t2))
                if tmax < tmin { return nil }
            }
        }
        if tmin > 0 { return tmin }
        if tmax > 0 { return tmax }
        return nil
    }
}
