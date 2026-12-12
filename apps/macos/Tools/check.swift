import Foundation
import simd

@main struct Checks {
    static func main() throws {
        let shell = Tank.shell
        precondition(abs(2*shell.x / (shell.z-shell.y) - 16.0/9.0) < 1e-6)
        precondition(Tank.waterRange.upperBound < Tank.top && Tank.lightRange.lowerBound > Tank.top)
        for id in 0...4 {
            let saved = Settings().scene(id)
            let decoded = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(saved)).validated()
            precondition(saved == decoded)
            var old = try JSONSerialization.jsonObject(with:JSONEncoder().encode(saved)) as! [String:Any]
            old.removeValue(forKey:"formatVersion")
            old["level"] = 2.23
            var lamps = old["lamps"] as! [[String:Any]]
            for i in lamps.indices { lamps[i]["y"] = saved.lamps[i].y - Tank.lift }
            old["lamps"] = lamps
            let from21 = try Settings.decode(JSONSerialization.data(withJSONObject:old))
            precondition(from21 == saved)
            let reloaded = try Settings.decode(JSONEncoder().encode(from21))
            precondition(reloaded == from21, "Imported heights must only move once")
            for key in ["roomLight","roomBlur","roomMotion"] { old.removeValue(forKey:key) }
            let migrated = try Settings.decode(JSONSerialization.data(withJSONObject:old))
            precondition(saved == migrated)
            old["roomMotion"]=1.2
            precondition((try? Settings.decode(JSONSerialization.data(withJSONObject:old))) == nil)
        }
        var s = Settings()
        s.counts[2] = 17
        precondition((try? s.validated()) == nil)
        s = Settings()
        s.lamps = (0..<6).map { Lamp(x:Double($0)-2.5, y:Tank.lightRange.upperBound) }
        check(makeFixture(s.lamps))
        _ = try s.validated()
        s.lamps.append(Lamp())
        precondition((try? s.validated()) == nil)
        s.lamps=[]
        check(makeFixture(s.lamps))
        s.extras = (0..<24).map {
            Decoration(kind:$0%10, x:Double($0%7)-3, z:Double($0/7)-1.5, size:1, rotation:15, seed:100+$0)
        }
        _ = try s.validated()
        let reef = makeReef(seed:s.seed,rocks:1,corals:1,grass:1,layout:0,extras:s.extras)
        check(reef)
        for k in 0..<16 {
            for low in [false,true] {
                let m=makeFish(k,low:low)
                check(m)
                let xs=m.vertices.map { $0.p.x }
                precondition(abs(xs.max()!-0.5)<0.001 && abs(xs.min()!+0.5)<0.001)
            }
        }
        let school=School()
        school.floorMap=ReefFloor(reef)
        for i in 0..<3600 {
            if i == 2400 {
                s.counts=Array(repeating:16,count:16)
                s.sizes=Array(repeating:1.6,count:16)
                s.speed=2; s.level=Tank.waterRange.lowerBound
            }
            let state=school.update(s,dt:1/30)
            precondition(state.reduce(0, { $0 + $1.count }) == s.counts.reduce(0,+))
            for group in state {
                for f in group {
                    let p=f.model.columns.3
                    precondition(abs(p.x)<5.6 && p.y < Float(s.level) && p.y > -2.26 && abs(p.z)<2)
                    precondition(f.model.determinant>0)
                }
            }
        }
        s.counts=Array(repeating:0,count:16)
        precondition(school.update(s,dt:1/30).allSatisfy { $0.isEmpty })
        print("PASS 16:9 glass, 2.0 and 2.1 migration, settings round trip and validation, 24 decorations, 6 lamps, 32 fish meshes, 3600 simulation ticks, 0/22/256 fish")
    }
    static func check(_ m:Mesh) {
        precondition(!m.vertices.isEmpty && m.indices.count%3 == 0)
        for v in m.vertices {
            precondition(length(v.p).isFinite && length(v.data).isFinite)
            precondition(abs(length(v.n)-1)<0.002)
        }
        for i in m.indices { precondition(i < m.vertices.count) }
    }
}
