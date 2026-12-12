import Foundation
import simd

typealias V2 = SIMD2<Float>
typealias V3 = SIMD3<Float>
typealias V4 = SIMD4<Float>

struct Vertex {
    var p: V3
    var n: V3
    var uv: V2
    var data: V4
}

struct Mesh {
    var vertices: [Vertex] = []
    var indices: [UInt32] = []
}

// Outside dimensions of the glass only. The plinth and light rail sit outside
// this rectangle. Keep the footprint fixed so placements and fish keep scale.
enum Tank {
    static let aspect = 16.0 / 9.0
    static let width = 11.37
    static let depth = 4.17
    static let bottom = -2.65
    static let height = width / aspect
    static let top = bottom + height
    static let lift = top - 2.54   // delta from the rim in Nerina 2.0 and 2.1
    static let rail = top + 1.38
    static let waterRange = (1.50 + lift)...(2.39 + lift)
    static let lightRange = (2.85 + lift)...(3.50 + lift)
    static let shell = V4(Float(width/2),Float(bottom),Float(top),Float(depth/2))
}
