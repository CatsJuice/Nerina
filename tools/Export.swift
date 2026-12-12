import Foundation
import simd

// Little endian, planar half-float attributes for a lossless topology with
// small transfers. Delta-coded triangle indices are decoded once on load.
struct Writer {
    var bytes = Data()
    mutating func put(_ v: UInt32) {
        var n = v.littleEndian
        withUnsafeBytes(of:&n) { bytes.append(contentsOf:$0) }
    }
    mutating func mesh(_ m: Mesh) {
        let count = m.vertices.count
        put(UInt32(count))
        put(UInt32(m.indices.count))
        var fields = [UInt16](repeating:0,count:count*12)
        for (i,v) in m.vertices.enumerated() {
            let values = [v.p.x,v.p.y,v.p.z,v.n.x,v.n.y,v.n.z,v.uv.x,v.uv.y,v.data.x,v.data.y,v.data.z,v.data.w]
            for j in 0..<12 {
                let value=Float16(values[j])
                precondition(value.isFinite)
                fields[j*count+i]=value.bitPattern.littleEndian
            }
        }
        fields.withUnsafeBytes { bytes.append(contentsOf:$0) }
        var last:UInt32 = 0
        for i in m.indices {
            put(i &- last)
            last=i
        }
    }
    func save(_ name:String) throws {
        try bytes.write(to:URL(fileURLWithPath:"build/"+name+".bin"),options:.atomic)
    }
}

@main struct Export {
    static func main() throws {
        var fish=Writer()
        for kind in 0..<16 { fish.mesh(makeFish(kind,low:false)) }
        try fish.save("fish")
        var scenes = [Settings]()
        for i in 0...4 {
            var s=Settings().scene(i)
            // Stable identifiers keep repeated builds byte-for-byte identical.
            for j in s.lamps.indices { s.lamps[j].id=UUID(uuidString:"fcbfface-3191-4752-a11f-0000000000\(i)\(j)")! }
            for j in s.extras.indices { s.extras[j].id=UUID(uuidString:"87aaba39-bb3c-4322-a236-0000000000\(i)\(j)")! }
            scenes.append(s)
            let scape=makeReef(seed:s.seed,rocks:Float(s.rocks),corals:Float(s.corals),grass:Float(s.grass),layout:s.layout,extras:s.extras)
            var wr=Writer()
            wr.mesh(scape)
            wr.mesh(makeFixture(s.lamps))
            let f=ReefFloor(scape)
            for z in 0..<25 {
                for x in 0..<53 { wr.put(f.height(at:V3(Float(x-26)/4,0,Float(z-10)/4)).bitPattern) }
            }
            try wr.save("tank-\(i)")
        }
        let encoder=JSONEncoder()
        encoder.outputFormatting=[.sortedKeys,.prettyPrinted]
        try encoder.encode(scenes).write(to:URL(fileURLWithPath:"apps/web/assets/presets.json"),options:.atomic)
    }
}
