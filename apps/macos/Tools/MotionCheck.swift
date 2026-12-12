import Foundation
import simd

// Track the actual centers emitted by the simulation, including any last-minute
// corrections made by the renderer. Mesh level changes are excluded from matching.
@main struct MotionCheck {
    static func main() {
        let frames = 1800
        for preset in 0...3 {
            let s=Settings().scene(preset)
            let school=School()
            school.floorMap=ReefFloor(makeReef(seed:s.seed,rocks:Float(s.rocks),corals:Float(s.corals),grass:Float(s.grass),layout:s.layout,extras:s.extras))
            func states(_ dt:Float)->[FishTransform] {
                school.update(s,dt:dt).flatMap { $0 }.sorted { a,b in
                    a.params.x != b.params.x ? a.params.x < b.params.x : a.params.z < b.params.z
                }
            }
            var previous=states(0)
            var velocities = [V3](repeating:.zero,count:previous.count)
            var speeds=[Float](), turns=[Float](), jumps=[Float](), snaps=[Float]()
            func position(_ f:FishTransform) -> V3 {
                let t=f.model.columns.3
                return V3(t.x,t.y,t.z)
            }
            for frame in 1...frames {
                let curr=states(1/30)
                for i in curr.indices {
                    let v=(position(curr[i])-position(previous[i]))*30
                    let length = simd_length(curr[i].model.columns.0)
                    let axis=normalize(curr[i].model.columns.0)
                    let last=normalize(previous[i].model.columns.0)
                    let turn=acos(min(1, max(-1,dot(axis,last))))*180/Float.pi
                    precondition(v.x.isFinite && v.y.isFinite && v.z.isFinite && turn.isFinite)
                    speeds.append(simd_length(v)/length)
                    jumps.append(abs(v.y)/30)
                    turns.append(turn)
                    if frame>1 { snaps.append(simd_length(v-velocities[i])) }
                    velocities[i]=v
                }
                previous=curr
            }
            let paused=states(0)
            for i in paused.indices {
                precondition(previous[i].model == paused[i].model && previous[i].motion == paused[i].motion && previous[i].params == paused[i].params && previous[i].gait == paused[i].gait)
            }
            precondition(jumps.max()! < 0.04 && snaps.max()! < 0.30, "Abrupt pose correction")
            func metrics(_ values:[Float])->String {
                let sorted=values.sorted()
                return [0.5,0.99,1].map { String(format:"%.4f", sorted[Int($0*Double(sorted.count-1))]) }.joined(separator:" / ")
            }
            print("Preset \(preset), \(frames) frames at 30fps, median / p99 / peak")
            print("Speed BL/s \(metrics(speeds)) • Turn °/frame \(metrics(turns))")
            print("Y step \(metrics(jumps)) • ∆velocity \(metrics(snaps))")
        }
    }
}
