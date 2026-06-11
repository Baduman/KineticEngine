import Foundation
import simd

final class Camera: ObservableObject {
    @Published var position: SIMD3<Float> = SIMD3<Float>(0, 1.5, 4)
    @Published var target: SIMD3<Float> = SIMD3<Float>(0, 0, 0)
    @Published var up: SIMD3<Float> = SIMD3<Float>(0, 1, 0)
    @Published var fovYDegrees: Float = 60
    @Published var nearZ: Float = 0.1
    @Published var farZ: Float = 100

    func viewMatrix() -> float4x4 {
        MathUtil.lookAt(eye: position, center: target, up: up)
    }

    func projectionMatrix(aspect: Float) -> float4x4 {
        MathUtil.perspective(fovYRadians: fovYDegrees * .pi / 180, aspect: aspect, near: nearZ, far: farZ)
    }

    // MARK: - Interactive controls

    /// Orbit camera around `target` using spherical deltas (radians).
    func orbit(deltaAzimuth: Float, deltaElevation: Float) {
        let offset = position - target
        let radius = simd_length(offset)
        guard radius > 0.0001 else { return }

        var azimuth = atan2(offset.x, offset.z)
        var elevation = asin(simd_clamp(offset.y / radius, -1, 1))

        azimuth += deltaAzimuth
        let limit: Float = .pi / 2 - 0.01
        elevation = simd_clamp(elevation + deltaElevation, -limit, limit)

        let ce = cos(elevation), se = sin(elevation)
        let ca = cos(azimuth),   sa = sin(azimuth)
        let newOffset = SIMD3<Float>(radius * ce * sa, radius * se, radius * ce * ca)
        position = target + newOffset
    }

    /// Pan camera and target in screen-space.
    func pan(deltaX: Float, deltaY: Float) {
        let forward = simd_normalize(target - position)
        let right = simd_normalize(simd_cross(forward, up))
        let camUp = simd_cross(right, forward)
        let offset = right * (-deltaX) + camUp * deltaY
        position += offset
        target += offset
    }

    /// Dolly toward/away from target. `delta > 0` zooms in.
    func dolly(_ delta: Float) {
        let dir = target - position
        let dist = simd_length(dir)
        guard dist > 0.0001 else { return }
        let newDist = max(0.1, min(500, dist * (1 - delta)))
        position = target - simd_normalize(dir) * newDist
    }

    func frustumPlanes(aspect: Float) -> [SIMD4<Float>] {
        let viewM = viewMatrix()
        let projM = projectionMatrix(aspect: aspect)
        let vp = projM * viewM
        
        let c0 = vp.columns.0
        let c1 = vp.columns.1
        let c2 = vp.columns.2
        let c3 = vp.columns.3
        
        let left   = c3 + c0
        let right  = c3 - c0
        let bottom = c3 + c1
        let top    = c3 - c1
        let near   = c2
        let far    = c3 - c2
        
        var planes = [left, right, bottom, top, near, far]
        
        for i in 0..<planes.count {
            let p = planes[i]
            let len = simd_length(SIMD3<Float>(p.x, p.y, p.z))
            if len > 0.0001 {
                planes[i] = p / len
            }
        }
        
        return planes
    }
    
    func intersectsFrustum(planes: [SIMD4<Float>], center: SIMD3<Float>, radius: Float) -> Bool {
        for plane in planes {
            let dist = plane.x * center.x + plane.y * center.y + plane.z * center.z + plane.w
            if dist < -radius {
                return false
            }
        }
        return true
    }
}
