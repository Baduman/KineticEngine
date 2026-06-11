import Foundation
import simd

enum RayPicker {
    /// Cast a ray from the screen point and return the nearest entity hit, if any.
    ///
    /// - Parameters:
    ///   - ndcX: normalized device X in -1...1 (left to right).
    ///   - ndcY: normalized device Y in -1...1 (bottom to top).
    ///   - scene: scene to test against.
    /// - Returns: the hit entity and ray distance, or nil.
    static func pick(ndcX: Float, ndcY: Float, aspect: Float, scene: KScene) -> Entity? {
        let camera = scene.camera
        let viewProj = camera.projectionMatrix(aspect: aspect) * camera.viewMatrix()
        let invVP = viewProj.inverse

        let nearH = invVP * SIMD4<Float>(ndcX, ndcY, 0, 1)
        let farH  = invVP * SIMD4<Float>(ndcX, ndcY, 1, 1)
        guard nearH.w != 0, farH.w != 0 else { return nil }

        let nearW = SIMD3<Float>(nearH.x, nearH.y, nearH.z) / nearH.w
        let farW  = SIMD3<Float>(farH.x,  farH.y,  farH.z)  / farH.w

        let rayOriginWorld = nearW
        let rayDirWorld    = simd_normalize(farW - nearW)

        var closest: (t: Float, entity: Entity)? = nil

        for entity in scene.entities {
            guard entity.isVisible else { continue }
            let invModel = scene.worldMatrix(for: entity).inverse
            let oH = invModel * SIMD4<Float>(rayOriginWorld, 1)
            let dH = invModel * SIMD4<Float>(rayDirWorld, 0)
            let oLocal = SIMD3<Float>(oH.x, oH.y, oH.z)
            let dLocal = SIMD3<Float>(dH.x, dH.y, dH.z)
            // Direction can be non-unit after non-uniform scaling — slab test is OK
            // with non-unit direction because t scales with it; we compare relative
            // distances along the same ray, so it's still consistent per-entity.
            // To keep distances comparable across entities, normalize and rescale t.
            let lenLocal = simd_length(dLocal)
            guard lenLocal > 0 else { continue }
            let dLocalN = dLocal / lenLocal

            let bounds: AABB
            switch entity.meshKind {
            case .custom(let assetID, _):
                if let asset = scene.assets[assetID], let bMin = asset.boundsMin, let bMax = asset.boundsMax {
                    bounds = AABB(min: bMin, max: bMax)
                } else {
                    bounds = entity.meshKind.localBounds
                }
            default:
                bounds = entity.meshKind.localBounds
            }

            if let tLocal = MathUtil.rayAABB(
                origin: oLocal,
                direction: dLocalN,
                box: bounds
            ) {
                // Convert local-space t back to world distance.
                let tWorld = tLocal / lenLocal
                if closest == nil || tWorld < closest!.t {
                    closest = (tWorld, entity)
                }
            }
        }

        return closest?.entity
    }
}
