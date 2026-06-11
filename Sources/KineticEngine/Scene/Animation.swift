import Foundation
import simd

enum InterpolationType: String, Codable, CaseIterable {
    case step
    case linear
    case bezier
}

struct Keyframe: Codable, Equatable, Identifiable {
    var id = UUID()
    var time: Double // in seconds
    var value: Float
    var interpolation: InterpolationType = .linear
    
    // Tangents represent (timeOffset, valueOffset) relative to keyframe.
    // inTangent: timeOffset <= 0
    // outTangent: timeOffset >= 0
    var inTangent: SIMD2<Float> = SIMD2<Float>(-0.2, 0.0)
    var outTangent: SIMD2<Float> = SIMD2<Float>(0.2, 0.0)
}

struct AnimationTrack: Codable, Equatable, Identifiable {
    var id = UUID()
    var propertyPath: String // e.g. "transform.position.x"
    var keyframes: [Keyframe] = []
    
    mutating func sortKeyframes() {
        keyframes.sort { $0.time < $1.time }
    }
    
    func evaluate(at time: Double, defaultValue: Float) -> Float {
        if keyframes.isEmpty {
            return defaultValue
        }
        
        let sorted = keyframes.sorted { $0.time < $1.time }
        
        if let first = sorted.first, time <= first.time {
            return first.value
        }
        if let last = sorted.last, time >= last.time {
            return last.value
        }
        
        for i in 0..<(sorted.count - 1) {
            let kA = sorted[i]
            let kB = sorted[i+1]
            if time >= kA.time && time <= kB.time {
                let duration = kB.time - kA.time
                guard duration > 0.0001 else { return kA.value }
                let t = (time - kA.time) / duration
                
                switch kA.interpolation {
                case .step:
                    return kA.value
                case .linear:
                    return kA.value + Float(t) * (kB.value - kA.value)
                case .bezier:
                    return evaluateBezier(t: t, kA: kA, kB: kB, duration: duration)
                }
            }
        }
        
        return defaultValue
    }
    
    private func evaluateBezier(t: Double, kA: Keyframe, kB: Keyframe, duration: Double) -> Float {
        let p0x = 0.0
        let p1x = Double(max(0.0, kA.outTangent.x))
        let p2x = Double(min(Float(duration), Float(duration) + kB.inTangent.x))
        let p3x = duration
        
        let p0y = Double(kA.value)
        let p1y = Double(kA.value + kA.outTangent.y)
        let p2y = Double(kB.value + kB.inTangent.y)
        let p3y = Double(kB.value)
        
        let targetX = t * duration
        let s = solveForS(targetX: targetX, p0x: p0x, p1x: p1x, p2x: p2x, p3x: p3x)
        
        let oneMinusS = 1.0 - s
        let y = oneMinusS * oneMinusS * oneMinusS * p0y +
                3.0 * oneMinusS * oneMinusS * s * p1y +
                3.0 * oneMinusS * s * s * p2y +
                s * s * s * p3y
        return Float(y)
    }
    
    private func solveForS(targetX: Double, p0x: Double, p1x: Double, p2x: Double, p3x: Double) -> Double {
        var low = 0.0
        var high = 1.0
        for _ in 0..<16 {
            let mid = (low + high) / 2.0
            let x = sampleBezierX(s: mid, p0x: p0x, p1x: p1x, p2x: p2x, p3x: p3x)
            if x < targetX {
                low = mid
            } else {
                high = mid
            }
        }
        return (low + high) / 2.0
    }
    
    private func sampleBezierX(s: Double, p0x: Double, p1x: Double, p2x: Double, p3x: Double) -> Double {
        let oneMinusS = 1.0 - s
        return oneMinusS * oneMinusS * oneMinusS * p0x +
               3.0 * oneMinusS * oneMinusS * s * p1x +
               3.0 * oneMinusS * s * s * p2x +
               s * s * s * p3x
    }
}

struct EntityAnimation: Codable, Equatable {
    var targetID: UUID
    var tracks: [String: AnimationTrack] = [:]
}
