import Foundation
import simd

// Each colony has its own random stream. Turning down the plant density
// doesn't reseed the rock field or move the colonies on surviving rocks.
private struct ReefRandom {
    var state: UInt64
    init(_ seed: Int, _ stream: Int) {
        state = UInt64(truncatingIfNeeded: seed) &+ UInt64(truncatingIfNeeded: stream) &* 0x9e3779b97f4a7c15
    }
    mutating func unit() -> Float {
        state &+= 0x9e3779b97f4a7c15
        var z = state
        z = (z ^ (z >> 30)) &* 0xbf58476d1ce4e5b9
        z = (z ^ (z >> 27)) &* 0x94d049bb133111eb
        return Float(UInt32(truncatingIfNeeded: (z ^ (z >> 31)) >> 40)) / 16777216
    }
    mutating func f(_ a: Float, _ b: Float) -> Float { a + (b - a) * unit() }
    mutating func angle() -> Float { f(0, 2 * .pi) }
    mutating func pick(_ colors: [V3]) -> V3 { colors[Int(unit() * Float(colors.count))] }
}

private let upReef = V3(0,1,0)
private func radial(_ a: Float) -> V3 { V3(cos(a),0,sin(a)) }
private func bed(_ x: Float, _ z: Float) -> Float {
    let edge = min(1,max(0,min(5.6-abs(x),2-abs(z))*3))
    let ripple = 0.042*sin(1.76*x+0.42*z)+0.023*cos(3.16*z-1.34*x)+0.015*sin(6.72*x-2.41*z)
    return -2.26 + edge*ripple
}

// A subdivided octahedron avoids a pole seam, even on big, eroded boulders.
private struct ReefHull {
    var points: [V3] = [V3(1,0,0), V3(-1,0,0), V3(0,1,0), V3(0,-1,0), V3(0,0,1), V3(0,0,-1)]
    var faces: [(Int,Int,Int)] = [(2,4,0),(2,1,4),(2,5,1),(2,0,5),(3,0,4),(3,4,1),(3,1,5),(3,5,0)]
    init(_ iterations: Int) {
        for _ in 0..<iterations {
            var table: [Int:Int] = [:]
            func mid(_ a:Int, _ b:Int, _ pts: inout [V3]) -> Int {
                let key = (min(a,b) << 16) | max(a,b)
                if let i = table[key] { return i }
                let i = pts.count
                pts.append(normalize(pts[a] + pts[b]))
                table[key] = i
                return i
            }
            var next: [(Int,Int,Int)] = []
            for (a,b,c) in faces {
                let ab = mid(a,b,&points), bc = mid(b,c,&points), ca = mid(c,a,&points)
                next.append(contentsOf: [(a,ab,ca),(ab,b,bc),(ca,bc,c),(ab,bc,ca)])
            }
            faces = next
        }
    }
}
private let hulls = (0...4).map { ReefHull($0) }

private final class ReefGarden {
    var mesh = Mesh()
    let seed: Int
    var rng: ReefRandom
    let rocks, corals, grass: Float
    var shadows: [(V2,V2)] = []
    init(_ seed:Int,_ rocks:Float,_ corals:Float,_ grass:Float) {
        self.seed = seed
        self.rocks = rocks
        self.corals = corals
        self.grass = grass
        rng = ReefRandom(seed,0)
        mesh.vertices.reserveCapacity(145000)
        mesh.indices.reserveCapacity(750000)
    }
    var count: UInt32 { UInt32(mesh.vertices.count) }
    func vertex(_ p: V3, _ n: V3, _ u: Float, _ v: Float, _ kind:Float, _ rgb: V3) {
        mesh.vertices.append(Vertex(p:p, n:n, uv:V2(u,v), data:V4(rgb,kind)))
    }
    func tri(_ a:UInt32, _ b:UInt32, _ c:UInt32) {
        mesh.indices.append(a)
        mesh.indices.append(b)
        mesh.indices.append(c)
    }
    func quad(_ a:UInt32, _ b:UInt32, _ c:UInt32, _ d:UInt32) {
        tri(a,b,c)
        tri(b,d,c)
    }
    func sand(_ layout:Int) {
        let nx = 152, nz = 54
        let start = count
        for j in 0...nz {
            let v = Float(j) / Float(nz)
            let z:Float = 2-4*v
            for i in 0...nx {
                let u = Float(i) / Float(nx) * 2 - 1
                let x = 5.6*u
                let y = bed(x,z)
                let n = normalize(V3(y - bed(x+0.04,z), 0.04, y - bed(x,z+0.04)))
                var ao:Float = 1
                for (center,invR) in shadows {
                    let delta = (V2(x,z) - center) * invR
                    let d = dot(delta,delta)
                    if d < 4 { ao *= 1 - 0.62 * max(0,1 - 0.25*d) * max(0,1 - 0.25*d) }
                }
                let a = count
                vertex(V3(x,y,z),n,Float(layout),0,0,V3(repeating:max(0.29,ao)))
                if j > 0 && i > 0 {
                    let b = a - UInt32(nx+1)
                    quad(b-1,b,a-1,a)
                }
            }
        }
        assert(count-start == UInt32((nx+1)*(nz+1)))
    }
    // Scaled, warped convex hulls. A short-wavelength cut and random angular
    // fracture are blended with larger strata so the silhouettes vary at both scales.
    @discardableResult
    func rock(_ c:V3, _ r:V3, _ lod:Int, _ color:V3, kind:Float = 1) -> Range<Int> {
        let hull = hulls[lod]
        let base = mesh.vertices.count
        let a = rng.angle(), b = rng.angle(), s = rng.f(-0.42,0.42)
        let rot = rng.f(-0.4,0.4)
        let smooth = kind == 6 || kind == 14
        if c.y - r.y < -2.13 && r.x > 0.085 && kind != 12 {
            shadows.append((V2(c.x,c.z),V2(1,1) / V2(r.x+0.085,r.z+0.085)))
        }
        for d in hull.points {
            let q = V3(dot(d,V3(2.7,4.7,2.8)),dot(d,V3(1.7,-3.3,5.2)),dot(d,V3(5.4,-2.5,-2.8)))
            var p = d
            if !smooth {
                let scale = 1 + 0.125*sin(q.x+a) + 0.11*sin(q.y+b) + 0.065*cos(2*q.z-a)
                let fracture = rng.f(-0.052,0.052)
                p *= scale + fracture + 0.19*(1 - abs(d.y)) * abs(d.y)
                p.x += d.y*s
                p.y = p.y * (1 + 0.15*(1-abs(d.y))) + sin(12*d.y + d.x*3 + b) * 0.048
            } else {
                p *= 1 + 0.044*sin(q.y+b) + 0.025*sin(q.x*2)
            }
            if kind == 10 {
                // Taper the crown, lean towards the light and fracture strata
                // along oblique planes as on weathered slate.
                let layer = d.y*6.2+d.x*2.7+d.z*0.86
                let ledge = floor(layer*2.1)*0.0476-layer*0.1
                p.x = p.x*(0.89-0.33*d.y)+d.y*0.39+ledge*1.87
                p.z *= 0.93-0.22*d.y
                p.y += ledge*0.68 + p.z*0.085
            }
            p *= r
            let world = c + V3(p.x*cos(rot)-p.z*sin(rot),p.y,p.z*cos(rot)+p.x*sin(rot))
            let ao = min(1, max(0.29, 0.74 + 0.35*d.y)) * min(1,0.51+1.4*max(0,world.y-bed(world.x,world.z)))
            let exposure = kind == 14 ? 0.93 : (kind == 12 ? 0.43+0.52*max(d.y,0):ao)
            vertex(world,.zero,d.x,d.y,kind,color * exposure)
        }
        for (ia,ib,ic) in hull.faces {
            let i = base + ia, j = base + ib, k = base + ic
            let p = mesh.vertices[i].p
            let n = cross(mesh.vertices[j].p-p,mesh.vertices[k].p-p)
            mesh.vertices[i].n += n
            mesh.vertices[j].n += n
            mesh.vertices[k].n += n
            tri(UInt32(i),UInt32(j),UInt32(k))
        }
        for i in base..<mesh.vertices.count {
            let outward = normalize((mesh.vertices[i].p - c) / (r*r))
            let n = mesh.vertices[i].n
            mesh.vertices[i].n = length_squared(n) > 1e-14 ? normalize(normalize(n) + outward * 0.19) : outward
        }
        return base..<mesh.vertices.count
    }
    // Rings use a common transverse axis so thin branches don't flip mid-span.
    func tube(_ path:[V3], _ widths:[Float], _ color:V3, _ kind:Float, _ sides:Int, _ phase:Float, _ start:Float = 0) {
        let axis = normalize(path.last! - path[0])
        let right = normalize(cross(axis,abs(axis.z) < 0.85 ? V3(0,0,1) : V3(1,0,0)))
        let dir = cross(axis,right)
        for j in path.indices {
            let t = Float(j)/Float(path.count-1)
            let v = start + (1-start)*t
            let l = max(j-1,0), h = min(j+1,path.count-1)
            let tangent = normalize(path[h]-path[l])
            let slope = (widths[h]-widths[l])/max(0.00001,length(path[h]-path[l]))
            let base = count
            for i in 0..<sides {
                let a = 2 * Float.pi * Float(i) / Float(sides)
                let ray = right*cos(a) + dir*sin(a)
                let n = normalize(ray - tangent * slope)
                vertex(path[j] + ray*widths[j],n,phase,v,kind,color)
                if j > 0 {
                    let u = base + UInt32(i), w = base + UInt32((i+1)%sides)
                    quad(u-UInt32(sides), w-UInt32(sides), u, w)
                }
            }
        }
        let a = count
        vertex(path.last! + axis*widths.last!*0.3,axis,phase,1,kind,color)
        for i in 0..<sides {
            tri(a-UInt32(sides-i),a-UInt32(sides-(i+1)%sides),a)
        }
    }
    func antler(_ p:V3, _ h:Float, _ color:V3) {
        let phase = rng.angle()
        let spread = rng.f(0.76,1.29)
        let rise = rng.f(0.63,1.05)
        let lean = radial(phase)*rng.f(0.03,0.21)
        let trunk = p + upReef*h*0.13
        tube([p-upReef*0.07,trunk,trunk+upReef*h*0.19],[h*0.112,h*0.09,h*0.035],color*0.69,2,6,phase)
        let count = h > 0.74 ? 14 : 9
        for k in 0..<count {
            let d = radial(phase + Float(k)*2.4 + rng.f(-0.24,0.24))
            let outer = sqrt((Float(k)+0.4)/Float(count))
            let start = p + upReef * (h*rng.f(0.03,0.14))
            let base = start + (d*outer*spread*rng.f(0.21,0.33) + upReef*rng.f(0.05,0.15))*h
            let mid = base + (d*outer*spread*0.13+upReef*rise*rng.f(0.12,0.28)+lean*0.33)*h
            let push = radial(rng.angle())*0.088
            let top = mid + (push + lean*0.46 + upReef*rise*(0.32-0.21*outer))*h
            let tip = top + (radial(rng.angle())*0.05 + upReef*0.108)*h
            let tint = color * rng.f(0.78,1.07)
            tube([start,base,mid,top,tip],[0.061*h,0.047*h,0.037*h,0.026*h,0.013*h],tint,2,6,phase)
            for j in 0..<6 {
                let t = Float(j%3) * 0.31 + rng.f(0,0.21)
                let root = j < 3 ? base + (mid-base)*t : mid + (top-mid)*t
                let push = radial(phase + Float(j)*2.4 + Float(k)) * rng.f(0.058,0.146)
                let elbow = root + (push + upReef*rng.f(0.015,0.09))*h
                let end = elbow + (push*0.21 + upReef*rng.f(0.065,0.175))*h
                tube([root,elbow,end],[0.034*h,0.026*h,0.014*h],tint,2,5,phase,0.36)
            }
        }
    }
    func plates(_ p:V3, _ h:Float, _ color:V3) {
        let phase = rng.angle()
        for j in 0..<5 {
            let a = phase + Float(j)*2.39
            let r = h*rng.f(0.31,0.64)
            let center = p + radial(a)*r*0.69 + upReef * (Float(j)*h*0.064)
            let tint = color * rng.f(0.86,1.1)
            let origin = count
            vertex(center,upReef,a,0,3,tint)
            let n:UInt32 = 26
            for k in 1...6 {
                let t = Float(k)/6
                let base = count
                for i in 0..<n {
                    let b = 2*Float.pi*Float(i)/Float(n)
                    let ring = radial(b)
                    let waves = 0.094*sin(5*b+a) + 0.061*cos(9*b-2*a)
                    let dy = 0.19*t*t + t*(0.087*cos(b-a) + 0.65*waves + 0.06*sin(3*b))
                    let q = center + ring*(r*t*(1 + waves)) + upReef*(r*dy)
                    let normal = normalize(upReef - ring * (t*0.4 + waves) - radial(a)*0.09)
                    vertex(q,normal,a,t,3,tint)
                    let u = base + i, w = base + (i+1)%n
                    if k == 1 { tri(origin,w,u) } else { quad(u-n,u,w-n,w) }
                }
            }
        }
    }
    func anemone(_ p:V3, _ h:Float, _ color:V3, compact:Bool) {
        let phase = rng.angle()
        let sweep = radial(phase)*rng.f(0.02,0.22)
        let height = rng.f(0.58,0.95)
        let count = compact ? 62 : (h > 0.72 ? 106 : 70)
        rock(p,V3(0.42,0.137,0.4)*h,2,color*0.65,kind:6)
        for j in 0..<count {
            let a = Float(j)*2.4 + phase
            let t = sqrt(Float(j)/Float(count))
            let out = radial(a)
            let root = p + out*(h*t*0.37)
            let rise = (0.67 - 0.31*t) * height * rng.f(0.71,1.18)
            let d = (out * (0.21*t) + upReef*rise + sweep)*h
            let bend = radial(rng.angle()) * (rng.f(0.043,0.094)*h)
            let roll = radial(rng.angle()) * (rng.f(0.023,0.079)*h)
            let stem = root+d*0.22 + bend*0.24
            let waist = root+d*0.47 + bend
            let neck = root+d*0.76 + bend*0.51
            let head = root+d + roll
            let w = h*rng.f(0.013,0.026)
            let tip = normalize(head-neck)*w
            let path = [root,stem,waist,neck,head-tip*1.56,head-tip*0.54,head]
            tube(path,[w*1.34,w*1.26,w,w*0.83,w*1.15,w*1.02,w*0.41],color*rng.f(0.8,1.08),4,5,a)
        }
    }
    func fan(_ p:V3, _ h:Float, _ color:V3) {
        let across = radial(rng.f(-0.54,0.54)), phase = rng.angle()
        let spread = rng.f(-0.37,0.37)
        let wind = across*rng.f(-0.22,0.22)
        let width = rng.f(0.68,1.06)
        for i in 0..<12 {
            let a = (Float(i)-5.5)*0.19*width + spread + rng.f(-0.054,0.054)
            let d = across*sin(a) + upReef*cos(a)
            let side = across*cos(a) - upReef*sin(a)
            let base = p + (d*0.14+upReef*0.028)*h
            let mid = base + (d*0.21+side*rng.f(-0.073,0.073))*h
            let tip = mid + (d*rng.f(0.36,0.63)+wind)*h
            tube([p,base,mid,tip],[0.028*h,0.018*h,0.011*h,0.005*h],color,7,4,phase)
            for j in 0..<12 {
                let t = Float(j%9)*0.108
                let root = j<9 ? mid + (tip-mid)*t : base + (mid-base)*(t*3+0.14)
                let s = side * (j%2 == 0 ? Float(-1) : Float(1))
                let elbow = root + (s*rng.f(0.035,0.136) + d*0.04)*h
                let end = elbow + (d*rng.f(0.09,0.21) - s*rng.f(-0.043,0.071)+wind*0.21)*h
                tube([root,elbow,end],[h*0.009,h*0.006,h*0.003],color,7,3,phase,0.42)
            }
        }
    }
    func leaves(_ p:V3, _ h:Float, _ blades:Int, broad:Bool) {
        let green = rng.pick([V3(0.22,0.47,0.19),V3(0.39,0.55,0.17),V3(0.13,0.42,0.32),V3(0.22,0.6,0.39),V3(0.5,0.54,0.14)])
        for _ in 0..<blades {
            let a = rng.angle(), out = radial(a)
            let length = h*rng.f(0.39,1.14)
            let root = p + out*rng.f(0,0.135) - upReef*0.05
            let arch = rng.f(0.05,0.53), twist = rng.f(-2.1,2.1)
            let w = broad ? rng.f(0.035,0.07) : rng.f(0.014,0.035)
            let col = green * rng.f(0.68,1.2)
            let steps = broad ? 10 : 6
            for j in 0...steps {
                let t = Float(j)/Float(steps)
                let lift = t - arch*0.52*t*t*t
                let bow = arch*t*t + t*0.08*sin(6*t + a)
                let center = root + (upReef*lift + out*bow)*length
                let side = radial(a + 1.57 + t*twist + 0.2*sin(t*10))
                let n = normalize(cross(side,upReef+out*arch*t*2))
                let width = w*(0.25 + 0.8*sin(.pi*t*0.89))*(1-t*t*t*t*0.98)
                let b = count
                vertex(center-side*width,normalize(n-side*0.37),-1,t,5,col)
                vertex(center+side*width,normalize(n+side*0.37),1,t,5,col)
                if j > 0 { quad(b-2,b-1,b,b+1) }
            }
        }
    }

    // Anchor a coral on the actual displaced hull, not on a bounding ellipsoid.
    func colony(_ point:V3, _ size:Float, _ species:Int, _ region:Int, compact:Bool = false) {
        let cold = region % 2 == 0
        switch species {
        case 0:
            let color = rng.pick(cold
                ? [V3(0.62,0.35,0.86),V3(0.25,0.7,0.74),V3(0.91,0.58,0.75)]
                : [V3(1,0.67,0.33),V3(0.99,0.42,0.3),V3(0.95,0.73,0.6)])
            antler(point,size,color)
        case 1:
            let color = rng.pick(cold
                ? [V3(0.95,0.31,0.35),V3(0.94,0.45,0.25),V3(0.82,0.25,0.42)]
                : [V3(0.91,0.31,0.13),V3(0.86,0.47,0.17),V3(0.84,0.21,0.21)])
            tube([point-upReef*0.07,point+upReef*size*0.35],[size*0.105,size*0.067],color*0.69,2,6,0)
            plates(point,size,color)
        case 2:
            let color = rng.pick([V3(0.79,0.31,0.55),V3(0.64,0.54,0.9),V3(0.34,0.79,0.67),V3(0.72,0.7,0.31)])
            anemone(point,size,color,compact:compact)
        case 3:
            let color = rng.pick([V3(0.94,0.21,0.19),V3(0.92,0.46,0.16),V3(0.86,0.19,0.46)])
            fan(point,size,color)
        default:
            let color = rng.pick([V3(0.72,0.71,0.21),V3(0.25,0.73,0.58),V3(0.68,0.39,0.74),V3(0.84,0.55,0.22)])
            rock(point, V3(0.43,0.42,0.41)*size,3,color,kind:6)
        }
    }
    // Ringed, fluted bark swept along a Catmull-Rom centreline. The frame
    // is transported along the tangent, so the grain follows each bend.
    func timber(_ knots:[V3], _ radius:Float, _ tint:V3, steps:Int, sides:Int) {
        let segments = (knots.count-1)*steps
        var last = knots[0], distance:Float = 0
        var right = V3(0,0,1)
        let phase = rng.angle()
        for i in 0...segments {
            let k = min(i/steps,knots.count-2)
            let u = Float(i-k*steps)/Float(steps), t = Float(i)/Float(segments)
            let a = knots[max(0,k-1)], b = knots[k], c = knots[k+1], d = knots[min(k+2,knots.count-1)]
            let p1 = (c-a)*0.5, p2 = a - b*2.5 + c*2 - d*0.5
            let p3 = (d-a)*0.5 + (b-c)*1.5
            let p = b + u*(p1+u*(p2+u*p3))
            distance += length(p-last)
            last = p
            let tangent = normalize(p1+u*(2*p2+3*u*p3))
            if abs(dot(tangent,right)) > 0.999 {
                right = abs(tangent.y) > 0.8 ? V3(1,0,0) : upReef
            }
            right = normalize(right-tangent*dot(right,tangent))
            let other = cross(tangent,right)
            let size = radius*(0.037 + pow(1-t,1.09))*(1+0.123*sin(distance*12+phase))
            let start = count
            for j in 0...sides {
                let q = Float(j)/Float(sides)
                let angle = q*2*Float.pi + phase + t*2.94 + 0.14*sin(t*7)
                let lobe = 0.19*cos(q*6*Float.pi-2*t) + 0.141*sin(q*10*Float.pi+t*4)
                let r = right*cos(angle) + other*sin(angle)
                let normal = normalize(r + tangent*0.086)
                vertex(p+r*(size*(1+lobe)),normal,q,distance,8,tint*(1+lobe*0.65))
                if i>0 && j>0 {
                    let v = start+UInt32(j), old = v-UInt32(sides+1)
                    quad(old-1,old,v-1,v)
                }
            }
        }
    }

    func driftwood(_ base:V3, _ h:Float, side:Float, planted:Bool = false) {
        let tint = rng.pick([V3(0.43,0.25,0.13),V3(0.35,0.19,0.105),V3(0.5,0.325,0.18)])
        func world(_ x:Float, _ y:Float, _ z:Float) -> V3 { base + V3(x*side,y,z)*h }
        var main = [world(0,-0.07,0),world(-0.06,0.17,0.056),world(0.056,0.31,0.11),
                    world(0.19,0.37,0.084),world(0.27,0.56,0.015),world(0.33,0.68,-0.074),
                    world(0.51,0.73,-0.093),world(0.65,0.86,-0.19),world(0.73,0.9,-0.21)]
        let wobble = rng.angle()
        for i in 1..<main.count {
            let f = Float(i)
            main[i] += V3(0.064*sin(f*1.29+wobble),0.033*sin(f*0.81+wobble),0.057*cos(f*1.43+wobble))*h
        }
        timber(main,0.086*h,tint,steps:5,sides:19)
        for i in 0..<6 {
            let angle = Float(i)*2.4
            let d = radial(angle)
            let ortho = radial(angle+1.57)
            let p = main[1]
            let q = world(0,0.11,0) + d*h*0.19
            let end = world(0,-0.04,0) + d*h*rng.f(0.4,0.67)
            let foot = q + d*h*0.11 + ortho*h*rng.f(-0.12,0.12)
            timber([p,q,foot,end],h*rng.f(0.035,0.078),tint*0.91,steps:4,sides:8)
        }
        for i in 0..<7 {
            let k = i+1
            let p = main[k]
            let sign:Float = i%2 == 0 ? 1 : -1
            let axis = normalize(V3(side*rng.f(0.19,1)*sign, rng.f(0.23,1), rng.f(-0.5,0.34)))
            let span = h*rng.f(0.26,0.57)*(1-Float(i)*0.073)
            let a = p + axis*(span*0.35) + upReef*span*0.095
            let b = a + V3(side*0.21,0.073,rng.f(-0.17,0.18))*span
            let c = b + (axis*0.36+upReef*0.067)*span
            let end = c + (axis*0.13+V3(0.14*side,0.09,0))*span
            let r = h*(0.049-Float(i)*0.0055)
            timber([p,a,b,c,end],r,tint*rng.f(0.83,1.16),steps:4,sides:8)
            for j in 0..<3 {
                let root = [a,b,c][j]
                let v = V3(rng.f(-0.31,0.3),rng.f(0.1,0.35),rng.f(-0.18,0.12))*span
                let elbow = root + (axis*0.17 + upReef*0.06)*span
                timber([root,elbow,elbow+v,elbow+v*1.26+upReef*span*0.105],r*0.34,tint,steps:2,sides:5)
            }
        }
        if planted {
            // Small epiphytes grow directly from the knots on submerged wood.
            for i in [2,3,4,6] {
                let q = main[i]+V3(0,0.019,0.026)*h
                let r = h*(i>3 ? Float(0.039):Float(0.066))
                cushion(q,r,iwagumi:false)
                fern(q,r*2.77,count:11)
            }
        }
    }

    // Folded ribbons with an explicit midrib, rippling edge and arched tips.
    func fern(_ p:V3, _ h:Float, count blades:Int) {
        let col = rng.pick([V3(0.33,0.63,0.14),V3(0.13,0.48,0.19),V3(0.53,0.74,0.17),V3(0.19,0.56,0.27)])
        let phase = rng.angle()
        for i in 0..<blades {
            let angle = Float(i)*2.4+phase
            let d = radial(angle)
            let arch = rng.f(0.2,0.93)
            let length = h*rng.f(0.64,1.11)
            let twist = rng.f(-1.6,1.6)
            let width = min(1.33,h)*rng.f(0.043,0.091)
            let tint = col*rng.f(0.72,1.17)
            let steps = h>0.64 ? 11:7
            for j in 0...steps {
                let t = Float(j)/Float(steps)
                let lift = t*(1-arch*0.58*t*t)
                let bend = t*(arch*(0.36+0.37*t)+0.075*sin(7*t+angle))
                let center = p-upReef*0.033+(d*bend+upReef*lift)*length
                let side = radial(angle+1.57+twist*t)
                let tangent = upReef*(1-1.74*arch*t*t)+d*(arch*(0.36+0.74*t))
                let n = normalize(cross(side,tangent))
                let shape = (0.1+sin(Float.pi*pow(t,1.24)))*(1+0.21*sin(26*t+angle))*(1-0.89*t*t*t*t)
                let w = width*shape
                let base = count
                for k in -1...1 {
                    let u = Float(k)
                    let q = center + side*w*u + n*(abs(u)*w*0.27)
                    vertex(q,normalize(n-side*u*0.41),u,t,9,tint)
                }
                if j>0 {
                    quad(base-3,base-2,base,base+1)
                    quad(base-2,base-1,base+1,base+2)
                }
            }
        }
    }

    // Opposed pairs rotate up each stem; anthocyanin is concentrated at the tip.
    func stems(_ p:V3, _ h:Float, red:Bool, shoots:Int) {
        let pigment = rng.pick(red ? [V3(0.86,0.23,0.095),V3(0.72,0.096,0.14),V3(0.88,0.32,0.105)] :
            [V3(0.47,0.81,0.18),V3(0.71,0.84,0.17),V3(0.23,0.65,0.24)])
        for i in 0..<shoots {
            let a = Float(i)*2.4 + rng.angle()*0.19
            let out = radial(a)
            let root = p+out*rng.f(0.03,0.23)-upReef*0.05
            let length = h*rng.f(0.57,1.05)
            let n = Int(min(22,max(9,length*8.1)))
            let lean = rng.f(0.057,0.284)
            let leaf = min(0.419,0.14+length*0.089)
            let col = pigment*rng.f(0.77,1.13)
            var path:[V3] = []
            for j in 0...n {
                let t = Float(j)/Float(n)
                let bend = out*(lean*t+0.061*sin(6*t+a)) + radial(a+1.57)*t*0.027*sin(t*11+a)
                let stem = root + (bend+upReef*t)*length
                path.append(stem)
                if t<0.13 { continue }
                let shade = col*t + V3(0.27,0.41,0.105)*(1-t)
                for branch in 0..<2 {
                    let b = a+Float(j)*1.48+Float(branch)*Float.pi
                    let side = radial(b+1.57)
                    let dir = radial(b)
                    let scale = leaf*rng.f(0.7,1.08)*(1-0.45*pow(t,8))
                    let tilt = rng.f(0.16,0.84)+0.37*t
                    for k in 0...4 {
                        let v = Float(k)*0.25
                        let lift = v*(tilt-0.41*v)
                        let q = stem+(dir*v+upReef*lift)*scale
                        let w = scale*(0.013+0.246*sin(.pi*v))
                        let normal = normalize(upReef-dir*(tilt-0.82*v))
                        let x = count
                        vertex(q-side*w,normalize(normal+side*0.32),-1,v,11,shade)
                        vertex(q+side*w,normalize(normal-side*0.32),1,v,11,shade)
                        if k>0 { quad(x-2,x-1,x,x+1) }
                    }
                }
            }
            tube(path,[Float](repeating:0.009,count:path.count),V3(0.36,0.41,0.12),13,4,a)
        }
    }

    func cushion(_ p:V3, _ radius:Float, iwagumi:Bool) {
        let tint = rng.pick([V3(0.32,0.56,0.13),V3(0.38,0.62,0.15),V3(0.18,0.47,0.11),V3(0.43,0.66,0.14)])
        let height = radius*rng.f(0.138,0.223)
        rock(p,V3(radius,height,radius*0.85),2,tint,kind:12)
        for i in 0..<Int(240*radius+26) {
            let a = Float(i)*2.4
            let d = radial(a)
            let t = sqrt(rng.unit())
            let root = p + d*radius*t*0.93 + upReef*height*sqrt(1-t*t)*0.8
            let h = rng.f(0.043,iwagumi ? 0.159 : 0.128)
            let normal = radial(a+1.57)
            let tip = root+(d*rng.f(-0.52,0.47)+upReef)*h
            let b = count
            vertex(root-normal*0.009,d,-1,0,5,tint)
            vertex(root+normal*0.009,d,1,0,5,tint)
            vertex(tip,normalize(d+upReef),0,1,5,tint*rng.f(0.88,1.36))
            tri(b,b+1,b+2)
        }
    }

    // Cast a downward ray at each requested XZ coordinate. Only the highest
    // solid rock triangle is a support. Soft colonies never lift other colonies.
    func projectBases(_ bases: inout [V3], onto range: Range<Int>) {
        for i in stride(from:range.lowerBound, to:range.upperBound, by:3) {
            let a = mesh.vertices[Int(mesh.indices[i])]
            guard a.data.w == 1 || a.data.w == 10 else { continue }
            let b = mesh.vertices[Int(mesh.indices[i+1])].p
            let c = mesh.vertices[Int(mesh.indices[i+2])].p
            let low = simd_min(a.p,simd_min(b,c))
            let high = simd_max(a.p,simd_max(b,c))
            let ab = b-a.p, ac = c-a.p
            let det = ab.x*ac.z-ab.z*ac.x
            guard abs(det) > 1e-9 else { continue }
            for k in bases.indices {
                let p = bases[k]
                if p.x < low.x || p.x > high.x || p.z < low.z || p.z > high.z || p.y >= high.y { continue }
                let d = p-a.p
                let u = (d.x*ac.z-d.z*ac.x)/det
                let v = (ab.x*d.z-ab.z*d.x)/det
                if min(u,v) >= -0.00001 && u+v <= 1.00001 {
                    bases[k].y = max(p.y, a.p.y + u*ab.y + v*ac.y)
                }
            }
        }
    }

    func decorate(_ item:Decoration, at base:V3) {
        rng = ReefRandom(item.seed, 35000+item.kind)
        let first = mesh.vertices.count
        // Model at unit scale, then transform once. Resizing preserves the
        // exact branch topology, leaf widths and arrangement of tentacles.
        switch item.kind {
        case 0...4: colony(.zero,1,item.kind,item.seed,compact:true)
        case 5: leaves(.zero,1,28,broad:true)
        case 6:
            let tint = rng.pick([V3(0.39,0.37,0.29),V3(0.49,0.42,0.39),V3(0.44,0.48,0.4)])
            rock(V3(0,0.17,0),V3(0.79,0.59,0.52),3,tint)
        case 7: driftwood(.zero,1.38,side:1)
        case 8: fern(.zero,1,count:21)
        case 9: stems(.zero,1.32,red:true,shoots:6)
        default: return
        }
        let size = Float(item.size)
        let yaw = simd_quatf(angle:Float(item.rotation)*Float.pi/180,axis:upReef)
        let origin = base - upReef*0.014
        for k in first..<mesh.vertices.count {
            let v = mesh.vertices[k]
            mesh.vertices[k].p = origin + yaw.act(v.p)*size
            mesh.vertices[k].n = yaw.act(v.n)
        }
        fit(first)
        if base.y < bed(base.x,base.z)+0.18 {
            let width:Float = item.kind == 6 ? 0.69 : (item.kind == 5 ? 0.2 : 0.34)
            shadows.append((V2(base.x,base.z),V2(repeating:1/(width*size+0.03))))
        }
    }

    func place(_ extras:[Decoration]) {
        guard !extras.isEmpty else { return }
        let objects = extras.prefix(24)
        var bases = objects.map { item -> V3 in
            let x = min(5.25,max(-5.25,Float(item.x))), z = min(1.68,max(-1.68,Float(item.z)))
            return V3(x,bed(x,z),z)
        }
        let boundary = mesh.indices.count
        projectBases(&bases, onto:0..<boundary)
        // Place user rocks first, so the other objects rest on top even if
        // their supporting rock was added later in the editor.
        for i in objects.indices where objects[i].kind == 6 {
            decorate(objects[i],at:bases[i])
        }
        projectBases(&bases, onto:boundary..<mesh.indices.count)
        for i in objects.indices where objects[i].kind != 6 {
            decorate(objects[i],at:bases[i])
        }
    }

    // Compress only the outer few centimetres of the planting envelope.
    // Leaves can brush against a panel without ever piercing or crossing it.
    func fit(_ start:Int) {
        func edge(_ x:Float,_ begin:Float,_ span:Float) -> Float {
            guard x>begin else { return x }
            let offset = x-begin
            return begin + span*offset/(span+offset)
        }
        for i in start..<mesh.vertices.count {
            let v = mesh.vertices[i].p
            let x = copysign(edge(abs(v.x),5.17,0.38),v.x)
            let z = copysign(edge(abs(v.z),1.65,0.30),v.z)
            let y = v.y>0 ? edge(v.y,1.86+Float(Tank.lift),0.33) : -edge(-v.y,2.38,0.14)
            mesh.vertices[i].p = V3(x,y,z)
        }
    }

    func stones(_ layout:Int) {
        guard rocks > 0 else { return }
        // Each group has an inclined main stone and a train of smaller
        // companions, all following the same geological fault line.
        let forest:[(Float,Float,Float,Float)] = [
            (-4.66,-1.16,0.72,1.36),(-3.81,-1.11,0.94,2.07),(-3.04,-1.18,0.68,1.73),
            (-2.46,-0.75,0.69,1.14),(-4.65,0.07,0.55,0.79),(-3.48,0.16,0.57,0.84),
            (-1.79,-0.47,0.49,0.68),(-1.38,0.16,0.35,0.35),(-2.69,0.57,0.47,0.53),
            (4.69,-1.12,0.7,1.44),(3.96,-0.82,0.8,1.51),(3.27,-0.53,0.71,1.11),
            (2.45,-0.78,0.54,0.72),(3.78,0.58,0.57,0.65),(4.81,0.31,0.43,0.58),(2.83,0.35,0.39,0.36)]
        let garden:[(Float,Float,Float,Float)] = [
            (2.19,-0.99,0.94,2.46),(3.54,-0.58,0.71,1.25),(1.13,-0.52,0.66,0.94),
            (2.52,0.26,0.49,0.48),(-2.85,-1.1,0.86,1.33),(-3.78,-0.54,0.45,0.69),(-1.85,-0.18,0.49,0.54)]
        let reef:[(Float,Float,Float,Float)] = [
            (-4.64,-1.1,0.88,1.71),(-3.7,-0.93,0.93,1.31),(-2.56,-0.55,0.71,0.85),(-1.83,0.24,0.4,0.46),
            (-4.32,0.31,0.66,0.73),(-3.05,0.51,0.43,0.41),(4.57,-0.88,0.91,1.31),(3.4,-0.74,0.79,1.02),
            (2.54,0.05,0.54,0.57),(4.31,0.41,0.57,0.65),(3.16,0.51,0.49,0.4)]
        let field = layout == 0 ? forest : (layout == 1 ? garden : reef)
        let mass = sqrt(rocks)
        for (i,(x,z,w,h)) in field.enumerated() {
            rng = ReefRandom(seed,300+i)
            let tint = rng.pick([V3(0.39,0.406,0.397),V3(0.49,0.46,0.43),V3(0.44,0.438,0.4),V3(0.325,0.35,0.36)])
            let marine = layout == 2
            let r = w*mass
            let center = V3(x,bed(x,z)+h*mass*0.36,z)
            let shape = V3(r,h*mass*0.64,r*0.76)
            rock(center,shape,w>0.6 ? 4:3,tint,kind:marine ? 1:10)
            for j in 0..<Int(5*rocks) {
                let d = radial(Float(j)*2.4+Float(i))
                let radius = r*rng.f(0.23,0.55)
                var p = center + d*r*rng.f(0.66,1.11)
                p.y = bed(p.x,p.z)+radius*0.16
                let ratio = rng.f(0.63,1.81)
                rock(p,V3(radius,radius*ratio,radius*0.68),radius>0.24 ? 3:2,tint*rng.f(0.77,1.14),kind:marine ? 1:10)
            }
        }
    }

    func planting(_ layout:Int) {
        guard grass > 0 else { return }
        let marine = layout == 2, japanese = layout == 1
        let count = marine ? 12 : (japanese ? 195:208)
        for i in 0..<Int(Float(count)*grass) {
            rng = ReefRandom(seed,8000+i)
            let x = rng.f(-5.25,5.25), z = rng.f(-1.75,1.46)
            let center = 0.41 - z*0.42 + sin(z*2.9)*0.47
            let width = (japanese ? 0.22 : 1.0) + 0.27*z + rng.f(-0.31,0.26)
            if abs(x-center) < width { continue }
            let p = V3(x,bed(x,z)-0.016,z)
            if marine {
                leaves(p,rng.f(0.37,0.89),12,broad:false)
            } else {
                let r = rng.f(0.17,0.54)
                cushion(p,r,iwagumi:japanese)
                if i%2 == 0 {
                    var start = p + radial(rng.angle()) * r * 0.85
                    start.y = bed(start.x,start.z)-0.016
                    cushion(start,r*0.63,iwagumi:japanese)
                }
                if i%2 == 0 {
                    leaves(p,rng.f(0.19,0.32),10,broad:false)
                }
            }
        }
        if marine { return }
        // Tall stems stay near the rear panel. Alternating hue and plant
        // height makes separate, interlocking groves instead of a hedge.
        if !japanese {
            let groves:[(Float,Float,Float,Bool)] = [
                (-5.12,-1.41,3.42,false),(-4.75,-1.43,3.61,false),(-4.19,-1.58,3.76,true),
                (-3.67,-1.46,3.42,true),(-3.07,-1.46,3.04,false),(-2.47,-1.35,2.69,false),
                (-1.88,-1.41,1.58,true),(-1.02,-1.5,0.75,false),(-4.92,-0.35,2.29,false),
                (4.97,-1.49,3.34,false),(4.33,-1.5,2.76,false),(3.73,-1.57,2.95,true),
                (3.08,-1.39,2.21,true),(2.61,-1.45,1.81,false),(1.98,-1.31,1.31,false),
                (4.87,0.06,1.41,true),(4.67,-0.5,1.88,false),(-2.58,0.09,1.11,true)]
            for (i,(x,z,h,red)) in groves.enumerated() {
                rng = ReefRandom(seed,7100+i)
                let n = Int(grass*6+rng.unit())
                // Let the tall rear stems reach toward the new surface. Small
                // plants, substrate, stones and hand-placed pieces retain scale.
                let shootHeight = h + max(0,h-1.85)*Float(Tank.lift)*0.42
                if n>0 { stems(V3(x,bed(x,z),z),shootHeight,red:red,shoots:n) }
            }
        }
        if !japanese {
            // Tall vallisneria mixed in with the stem plants at the rear.
            for i in 0..<Int(grass*12) {
                rng = ReefRandom(seed,7900+i)
                let side:Float = i%2==0 ? -1 : 1
                let x = side*rng.f(2.84,5.09), z = rng.f(-1.61,-1.11)
                leaves(V3(x,bed(x,z),z),rng.f(2.33,3.81+Float(Tank.lift)*0.7),15,broad:true)
            }
            // The foreground consists of smaller, broad-leaved rosettes.
            for i in 0..<Int(grass*25) {
                rng = ReefRandom(seed,8200+i)
                let side:Float = i%2==0 ? -1 : 1
                let x = side*rng.f(1.82,4.94), z = rng.f(0.58,1.37)
                let h = rng.f(0.36,0.84)
                fern(V3(x,bed(x,z),z),h,count:13)
            }
        }
        for i in 0..<Int(grass*(japanese ? 24:46)) {
            rng = ReefRandom(seed,6800+i)
            let side:Float = i%2 == 0 ? -1 : 1
            let z = rng.f(-1.41,1.28)
            let x = side*rng.f(japanese ? 0.8:1.45,5.12)
            let h = rng.f(0.43,1.21)*max(0.42,0.89-0.33*z)
            let p = V3(x,bed(x,z),z)
            if japanese {
                leaves(p,h*0.52,15,broad:false)
            } else if i%3 == 0 {
                leaves(p,h*1.13,24,broad:true)
            } else {
                fern(p,h,count:14)
            }
        }
        // Epiphytes are projected onto the upper surfaces of crags.
        var anchors:[V3] = []
        for i in 0..<Int((japanese ? 13:28)*grass) {
            rng = ReefRandom(seed,5600+i)
            let x = (i%2 == 0 ? Float(-1):Float(1))*rng.f(1.86,4.97)
            let z = rng.f(-0.82,0.34)
            anchors.append(V3(x,bed(x,z),z))
        }
        projectBases(&anchors,onto:0..<mesh.indices.count)
        for (i,p) in anchors.enumerated() {
            rng = ReefRandom(seed,6300+i)
            let r = rng.f(0.15,0.28)
            cushion(p-upReef*0.012,r,iwagumi:japanese)
            if !japanese { fern(p,r*2.63,count:12) }
        }
    }

    func wood(_ layout:Int) {
        let grove:[(Float,Float,Float,Float)] = [
            (-3.7,-0.12,2.98,1),(4.17,-0.28,1.87,-1),(-4.58,0.06,1.59,-1),
            (2.89,0.16,0.97,-1),(-2.49,0.56,1.17,1),(4.65,0.31,1.42,1)]
        for (i,(x,z,h,side)) in grove.enumerated() {
            rng = ReefRandom(seed,4300+i)
            let amount = min(1,max(0,corals*4-Float(i)))
            if amount<=0 { continue }
            let size = h*(layout == 1 ? 0.31:1)*sqrt(amount)
            driftwood(V3(x,bed(x,z),z),size,side:side,planted:layout==0 && grass>0.26 && size>1.15)
        }
    }

    func colonies() {
        let sites:[(Float,Float,Float,Int)] = [
            (-4.62,-0.94,1.29,3),(-3.59,-0.85,1.17,0),(-2.52,-0.48,1.03,1),(-1.86,0.28,0.83,4),
            (-4.42,0.33,1.22,2),(-3.07,0.52,0.91,1),(4.63,-0.82,1.41,0),(3.59,-0.95,1.31,3),
            (2.45,-0.04,0.93,2),(4.21,0.4,1.11,1),(3.24,0.55,0.78,4),(-3.9,-0.32,0.86,1),
            (-3.37,0.04,0.67,4),(-2.09,-0.18,0.73,0),(3.01,-0.47,0.89,0),(4.37,-0.17,0.73,2),
            (-4.99,0.22,0.7,0),(2.85,0.34,0.76,1),(3.79,0.57,0.71,0),(-3.68,0.82,0.73,2)]
        var bases = sites.map { V3($0.0,bed($0.0,$0.1),$0.1) }
        projectBases(&bases,onto:0..<mesh.indices.count)
        for (i,(_,_,h,k)) in sites.enumerated() {
            rng = ReefRandom(seed,5100+i)
            let t = min(1,max(0,corals*14-Float(i)))
            if t>0 { colony(bases[i]-upReef*0.025,h*sqrt(t),k,i) }
        }
    }

    func build(_ layout:Int, extras:[Decoration]) -> Mesh {
        stones(layout)
        fit(0)
        let start = mesh.vertices.count
        planting(layout)
        if layout == 2 { colonies() } else { wood(layout) }
        fit(start)
        place(extras)
        // Three-dimensional scattered pebbles break the silhouette of the
        // shader's finer gravel grains, especially near the front pane.
        for i in 0..<730 {
            rng = ReefRandom(seed,20000+i)
            let x = rng.f(-5.37,5.37), z = rng.f(-1.82,1.87)
            let w = rng.f(0.013,0.052)*(layout==1 ? 0.64:1)
            let stone = rng.pick([V3(0.76,0.63,0.45),V3(0.45,0.39,0.31),V3(0.9,0.77,0.63)])
            let color = layout == 1 ? stone*0.42 : (layout==2 ? stone*1.18 : stone)
            rock(V3(x,bed(x,z),z),V3(w,w*0.64,w*0.81),1,color,kind:14)
        }
        sand(layout)
        return mesh
    }

}

func makeReef(seed:Int, rocks:Float, corals:Float, grass:Float, layout:Int, extras:[Decoration] = []) -> Mesh {
    ReefGarden(seed,rocks,corals,grass).build(layout,extras:extras)
}

// Low-resolution obstacle field for steering. Update only on scenery rebuilds.
// Flexible blades shouldn't repel fish. The maximum filter expands the solid
// obstacles by a small safety margin and closes gaps between coarse vertices.
struct ReefFloor {
    private static let width = 53, depth = 25
    private var heights: [Float]

    init(_ mesh: Mesh) {
        let w = Self.width, h = Self.depth
        var cells = Array(repeating: Float(-2.34), count: w*h)
        for v in mesh.vertices where v.data.w != 5 && v.data.w != 9 && v.data.w != 11 && v.data.w != 13 {
            let i = Int((v.p.x * 4 + 26).rounded())
            let j = Int((v.p.z * 4 + 10).rounded())
            guard i >= 0, i < w, j >= 0, j < h else { continue }
            let k = j*w+i
            cells[k] = max(cells[k], v.p.y)
        }
        heights = cells
        for j in 1..<(h-1) {
            for i in 1..<(w-1) {
                let k = j*w+i
                for row in [k-w,k,k+w] {
                    heights[k] = max(heights[k], cells[row-1], cells[row], cells[row+1])
                }
            }
        }
    }

    func height(at point: V3) -> Float {
        let w = Self.width
        let x = max(0, min(Float(w-1) - 0.01, point.x*4 + 26))
        let z = max(0, min(Float(Self.depth-1) - 0.01, point.z*4 + 10))
        let k = Int(z)*w + Int(x)
        let u = x - floor(x), v = z - floor(z)
        let a = heights[k] + (heights[k+1]-heights[k])*u
        let b = heights[k+w] + (heights[k+w+1]-heights[k+w])*u
        return a + (b-a)*v
    }
}
