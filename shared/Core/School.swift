import Foundation
import simd

struct FishTransform {
    var model: simd_float4x4
    var params: V4   // species, unwrapped caudal phase, skin seed, tail amplitude
    var motion: V4   // yaw rate, delayed yaw rate, pitch rate, pectoral phase
    var gait: V4 = .zero // speed in lengths/s, braking, temperament, turn intention
}

private func saturateFish(_ a: Float) -> Float { min(1,max(0,a)) }
private func easeFish(_ a: Float) -> Float {
    let b = saturateFish(a)
    return b*b*(3-2*b)
}
private func limitFish(_ x: Float, _ magnitude: Float) -> Float {
    min(magnitude,max(-magnitude,x))
}
private func filtered(_ a:Float, _ b:Float, _ rate:Float, _ dt:Float) -> Float {
    a + (b-a)*(1-exp(-rate*dt))
}

// The anchor positions are authored for a waterline at 2.23. Distribute
// the added headroom progressively, keeping benthic fish near the substrate.
// Only near-surface swimmers track most of the live water-level adjustment.
private func swimmingHeight(_ reference:Float, level:Double, offset:Double) -> Float {
    let rise = Float(Tank.lift)*easeFish((reference+1.17)/2.42)
    let surface = Float(level-(2.23+Tank.lift))*easeFish((reference-0.08)/1.26)
    let adjustment = Float(offset)*(1.38+Float(Tank.lift)*0.25)
    return reference + rise + surface + adjustment
}

// Distance, depth, clearance, agility, tendency to settle, burst intensity,
// schooling and typical tail-beat frequency. Speeds are in tank units/s.
private struct Species {
    let length, speed, depth, height, agility, hover, burst, school, hz: Float
    init(_ length:Float,_ speed:Float,_ depth:Float,_ height:Float,_ agility:Float,
         _ hover:Float,_ burst:Float,_ school:Float,_ hz:Float) {
        self.length=length; self.speed=speed; self.depth=depth; self.height=height
        self.agility=agility; self.hover=hover; self.burst=burst; self.school=school; self.hz=hz
    }
}
private let traits: [Species] = [
    Species(1.02,0.55,-0.50,0.30,2.28,0.42,0.76,0.38,1.80), // ocellaris
    Species(1.46,0.82, 0.50,0.31,1.75,0.08,0.57,0.68,1.19),
    Species(1.13,0.74, 0.05,0.39,1.88,0.16,0.57,0.58,1.33),
    Species(1.68,0.59, 0.28,0.36,1.51,0.20,0.37,0.28,1.02),
    Species(1.21,0.64, 0.65,0.61,1.78,0.18,0.53,0.47,1.30),
    Species(0.54,0.83, 1.05,0.27,2.89,0.15,0.84,1.18,2.44),
    Species(1.04,0.63,-0.65,0.33,2.16,0.36,0.63,0.34,1.74),
    Species(0.83,0.38,-0.90,0.36,2.07,0.67,0.83,0.86,1.62),
    Species(1.87,0.73,-0.32,0.26,1.45,0.08,0.49,0.53,1.12), // koi
    Species(1.23,0.48,-0.18,0.36,1.74,0.32,0.55,0.48,1.37),
    Species(0.64,0.88, 0.89,0.25,3.09,0.19,0.92,1.37,2.58), // neon tetra
    Species(1.18,0.45, 0.34,0.69,1.69,0.49,0.47,0.48,1.06), // angelfish
    Species(1.23,0.40, 0.06,0.44,1.58,0.53,0.44,0.50,0.99), // discus
    Species(0.78,0.76,-0.53,0.27,2.96,0.39,1.00,0.47,2.34),
    Species(1.25,0.37, 0.38,0.39,1.91,0.61,0.68,0.11,1.31), // betta
    Species(0.63,0.92, 1.18,0.22,3.23,0.06,0.93,1.24,2.72)
]

// Every individual owns a reproducible stream so adding fish never restarts
// the existing animals' decisions or synchronises their tails.
private struct FishRandom {
    var state: UInt64
    mutating func next() -> Float {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Float(state >> 40)/16777216
    }
    mutating func signed() -> Float { next()*2-1 }
}

private enum Stroke { case cruise, kick, glide, station }

private struct Swimmer {
    let kind, index: Int
    let size, bias, character, rate: Float
    var random: FishRandom
    var position: V3
    var velocity = V3.zero
    var heading: Float
    var pitch: Float
    var phase: Double
    var breathing: Double
    var speed: Float
    var stroke = Stroke.cruise
    var timeLeft: Float
    var cruise: Float = 1
    var drive: Float = 0.61
    var braking: Float = 0
    var wander: Float = 0
    var altitude: Float = 0
    var goalY: Float = 0
    var pitchRate: Float = 0
    var turn: Float = 0
    var steering: Float = 0
    var turnHistory: Float = 0
    var delayedTurn: Float = 0
    var bank: Float = 0
    var bankRate: Float = 0
    var commitment: Float = 0
    var escape = V3.zero
    var turnSign: Float = 0
    var floorAhead: Float = -2.26
    var ceiling: Float = 2
    var radius: Float = 0.5

    mutating func chooseStroke(_ species: Species) {
        switch stroke {
        case .kick:
            stroke = .glide
            timeLeft = 0.27+random.next()*(0.26+0.64*species.burst)
        case .glide, .cruise:
            let choice = random.next()
            if choice < species.hover*(0.66+0.51*character) {
                stroke = .station
                timeLeft = 0.44 + random.next()*(0.66+1.86*species.hover)
            } else if choice > 1-species.burst*0.57 {
                stroke = .kick
                timeLeft = 0.19 + 0.41*random.next()
            } else {
                stroke = .cruise
                timeLeft = 0.63+random.next()*(2.05-0.79*species.burst)
            }
        case .station:
            stroke = .kick
            timeLeft = 0.24 + 0.45*random.next()
        }
        cruise = 0.82 + 0.39*random.next()
        wander = random.signed()*(0.32+0.49*species.burst)
        altitude = random.signed()*(0.46+0.26*character)
    }
}

private struct Neighbors {
    var separation = V3.zero
    var center = V3.zero
    var alignment = V3.zero
    var weight:Float = 0
}

final class School {
    var floorMap: ReefFloor?
    private var fish: [Swimmer] = []
    private var neighbors: [Neighbors] = []
    private var lengths: [Float] = []
    private var lastSeed = -1
    private var lastCounts: [Int] = []
    private var perception: Float = 0

    private func spawn(_ s: Settings) {
        // A balanced initial composition. As soon as time advances the fish steer freely.
        let starts: [[V3]] = [
            [V3(1.22,-0.78,2), V3(2.35,-1.16,1.55), V3(-3.13,0.18,-0.66),V3(-1.78,-1.12,0.62)],
            [V3(-1.81,1.15,1.12), V3(3.58,-0.15,-0.48)],
            [V3(2.16,0.65,0.4), V3(-3.12,-1.12,0.42),V3(0.04,0.24,1.13)],
            [V3(-0.89,-0.16,1.24)],
            [V3(3.85,1.48,-0.63),V3(-3.44,0.04,0.27)],
            [V3(-0.22,1.86,-0.7),V3(0.55,1.51,-0.52),V3(1.35,1.84,-0.99),V3(0.72,2.1,0.36),
             V3(1.43,1.39,0.1),V3(-0.23,1.13,-0.8),V3(-1.17,1.98,-0.48),V3(-0.62,1.55,-0.35),V3(-2.25,2.04,-0.27),V3(2.3,1.78,0.82),V3(-1.38,1.66,0.54),V3(0.38,0.96,-0.99)],
            [V3(-3.98,1.31,0.82),V3(3.52,-1.24,0.62)],
            [V3(-1.26,-1.33,-0.33), V3(-0.26,-1.13,0.29),V3(1.08,-1.29,-0.05),V3(1.95,-0.76,0.34),V3(0.58,-0.61,-0.55)],
            [V3(-1.86,-0.38,0.67),V3(2.92,0.58,0.43)],
            [V3(-3.58,0.78,0.52),V3(2.55,-0.66,1.11),V3(-0.12,0.78,0.73)],
            [V3(-1.7,1.27,0.35),V3(-0.96,1.44,0.53),V3(-0.31,1.18,0.42),V3(0.43,1.48,0.04),
             V3(0.89,1.07,0.12),V3(1.57,1.44,0.64),V3(1.12,1.68,0.07),V3(0.15,0.88,1.1),V3(1.79,0.85,0.23),V3(2.37,1.22,-0.32)],
            [V3(-2.38,0.44,1.32),V3(-3.65,0.89,0.85),V3(3.91,0.15,0.64)],
            [V3(1.66,-0.17,1.12),V3(2.95,0.39,1.25)],
            [V3(-0.96,-0.71,1.29),V3(-0.1,-0.99,0.77),V3(0.63,-0.55,1.17),V3(-1.37,-1.22,1.3)],
            [V3(-0.54,0.15,1.23)],
            [V3(3.19,1.36,0.33),V3(3.95,1.3,0.66),V3(4.56,0.97,0.42),V3(-1,1.58,0.73),V3(-1.79,1.39,0.75),V3(0.16,1.27,0.65),V3(0.65,1.47,0.84),V3(1.31,1.58,0.82),V3(-0.53,1.23,0.77)]
        ]
        var next = [Swimmer]()
        for k in 0..<16 {
            let species = traits[k]
            for j in 0..<s.counts[k] {
                if lastSeed == s.seed, let old = fish.first(where: { $0.kind == k && $0.index == j }) {
                    next.append(old)
                    continue
                }
                var rng = FishRandom(state:UInt64(s.seed) &+ UInt64(k*37+j+91) &* 0x9e3779b97f4a7c15)
                var p = V3(rng.signed()*4.37, species.depth+rng.signed()*0.89, rng.signed()*1.15+0.23)
                var facing = p.x < 0
                if j < starts[k].count {
                    p = starts[k][j]
                    facing = k == 5 || k == 10 || p.x < 0
                    if k == 9 && j > 0 { facing.toggle() }
                    if (k == 3 || k == 0 && j == 1 || k == 2 && j == 0) && s.layout==0 { facing.toggle() }
                }
                let head = (facing ? Float(0):Float.pi) + rng.signed()*0.28
                let size: Float = j==0 ? 1 : 0.68 + 0.26*rng.next()
                let body = species.length*size*Float(s.sizes[k])
                let extent = body*species.height
                let ceiling = Float(s.level)-extent-0.09
                let radius = body*0.56+0.046
                p.x = limitFish(p.x,5.57-radius)
                p.z = limitFish(p.z,1.98-radius)
                let ground = floorMap?.height(at:p) ?? -2.26
                let startY = swimmingHeight(p.y,level:s.level,offset:s.depths[k])
                p.y = min(ceiling,max(ground+extent+0.072,startY))
                let bias = rng.next(), character = rng.next(), rate = 0.83+0.32*rng.next()
                let pitch = rng.signed()*0.102
                let phase = Double(rng.next())*2*Double.pi
                let breath = Double(rng.next())*2*Double.pi
                let delay = 0.17 + 1.42*rng.next()
                let startSpeed = species.speed*rate*Float(s.paces[k])*(0.49+0.55*rng.next())
                var f = Swimmer(kind:k,index:j,size:size,bias:bias,character:character,rate:rate,
                    random:rng,position:p,heading:head,pitch:pitch,phase:phase,breathing:breath,
                    speed:startSpeed,timeLeft:delay,goalY:p.y,floorAhead:ground,ceiling:ceiling,radius:radius)
                f.velocity = V3(cos(head)*cos(pitch),sin(pitch),sin(head)*cos(pitch))*startSpeed
                f.wander = f.random.signed()*0.42
                f.altitude = f.random.signed()*0.6
                next.append(f)
            }
        }
        fish = next
        lastSeed = s.seed
        lastCounts = s.counts
        perception = 0
        neighbors = Array(repeating:Neighbors(),count:fish.count)
    }

    // Local visual decisions run at 15 Hz independently of the integrator.
    // Evaluate a pair once, reject by squared distance, and skip expensive
    // closest-approach calculations outside either fish's personal space.
    private func observe() {
        for i in fish.indices { neighbors[i] = Neighbors() }
        for i in fish.indices {
            let f = fish[i]
            var own = neighbors[i]
            for j in (i+1)..<fish.count {
                let d = fish[j].position - f.position
                let d2 = length_squared(d)
                if d2>13 { continue }
                if f.kind == fish[j].kind {
                    let weight = max(0,1-d2*0.079)
                    own.center += d*weight
                    neighbors[j].center -= d*weight
                    own.alignment += fish[j].velocity*weight
                    neighbors[j].alignment += f.velocity*weight
                    own.weight += weight
                    neighbors[j].weight += weight
                }
                // Broad-bodied fish start resolving a crossing earlier. Project
                // part of the passing distance onto the vertical axis so
                // they can go over or under each other in a shallow tank.
                let big = easeFish((min(lengths[i],lengths[j])-0.6)*2.2)
                let gap = 0.17 + (0.34+0.155*big)*(lengths[i]+lengths[j])
                let range = gap + 0.75
                if d2>range*range { continue }
                let dv = fish[j].velocity - f.velocity
                let t = min(0.42+0.30*big,max(0,-dot(d,dv)/(0.09+length_squared(dv))))
                let near = d + dv*t
                let near2 = length_squared(near) - 0.40*big*near.z*near.z
                if near2>gap*gap { continue }
                var away = near + 0.16*d
                let vertical = easeFish((0.78*gap-abs(near.y))/gap)
                let preferred:Float = fish[j].bias>f.bias ? 1:-1
                let lane = limitFish(near.y*5.4 + preferred*0.48,1)
                away.y += big*vertical*lane*0.33
                away.z *= 1-0.23*big
                let distance = sqrt(near2)
                let push = away*((1-distance/gap)/(0.07+length(away)))
                own.separation -= push
                neighbors[j].separation += push
            }
            neighbors[i] = own
        }
    }

    private func advance(_ s:Settings,_ i:Int,_ dt:Float) {
        var f = fish[i]
        let k = f.kind, sp = traits[k], body = lengths[i]
        let p = f.position, n = neighbors[i]
        let pace = Float(s.paces[k]), tempo = f.rate*sqrt(pace)
        let nominal = sp.speed*pace*f.rate
        let extent = body*sp.height
        let limitY = Float(s.level)-extent-0.09
        let radius = 0.046 + 0.56*body
        let limitX = 5.57-radius, limitZ = 1.98-radius
        // Remap only when the user physically shrinks the water column or
        // enlarges an animal beyond the space available at its current pose.
        if limitY<f.ceiling && p.y>limitY { f.position.y = limitY; f.velocity.y = min(0,f.velocity.y) }
        if radius>f.radius {
            f.position.x = limitFish(p.x,limitX)
            f.position.z = limitFish(p.z,limitZ)
            f.position.y = max(f.position.y,-2.15+extent)
        }
        f.ceiling = limitY
        f.radius = radius
        f.timeLeft -= dt*tempo
        if f.timeLeft<=0 { f.chooseStroke(sp) }

        let forward = V3(cos(f.heading),0,sin(f.heading))
        let side = V3(-forward.z,0,forward.x)
        let school = Float(s.schooling)*sp.school
        let norm = 1/max(n.weight,0.15)
        let group = n.center*norm, alignment = n.alignment*norm
        let close = n.separation*(1/sqrt(1+length_squared(n.separation)))
        let look = 0.23*body + max(nominal*0.47, f.speed*0.86)
        let ahead = p+forward*look
        let fromEnd = limitX-abs(p.x)
        let fromSide = limitZ-abs(p.z)
        let exitX: Float = p.x>0 ? -1:1
        let exitZ: Float = p.z>0 ? -1:1
        let axisX: Float = forward.x>0 ? 1:-1
        let towardEnd = max(0,-exitX*forward.x)
        let towardSide = max(0,-exitZ*forward.z)
        let endRange = 0.14+0.12*body + f.speed*(0.34+1.12/sp.agility)
        let sideRange = min(limitZ,0.13+0.05*body + f.speed*(0.27+0.82/sp.agility))
        let endDanger = easeFish(1-fromEnd/endRange)*towardEnd
        let sideDanger = easeFish(1-fromSide/sideRange)*towardSide
        let danger = max(endDanger,sideDanger)

        // Five probes approximate a swept body, including the direction a turn
        // could carry the nose. Filter the uphill request, never teleport to it.
        var blocked:Float = 0, detour:Float = 0, nearFloor:Float = -2.26, obstacleBrake:Float = 0
        if let floor = floorMap {
            let near = p + forward*look*0.55
            let clearance = p.y-extent-0.09
            let heightHere = floor.height(at:p)
            nearFloor = max(heightHere,floor.height(at:near))
            let farFloor = floor.height(at:ahead)
            // Include momentum through a corner, when the head has already
            // turned but the centre of mass still follows the previous arc.
            let sweep = V3(f.velocity.x,0,f.velocity.z)
            let projected = max(floor.height(at:p+sweep*0.29), floor.height(at:p+sweep*0.51))
            let high = max(nearFloor,farFloor,projected)
            let uphill = easeFish((projected-heightHere)/0.28)
            obstacleBrake = uphill*easeFish((projected-clearance+0.051)/0.31)
            f.floorAhead = filtered(f.floorAhead,high,high>f.floorAhead ? 8.5:2.9,dt)
            let rise = max(nearFloor-clearance,(farFloor-clearance)*0.72,projected-clearance)
            blocked = easeFish((rise+0.02)/(0.33+0.18*body))
            if blocked>0.001 {
                let reach = side*(0.19+0.28*body)
                let left = floor.height(at:near-reach)
                let right = floor.height(at:near+reach)
                detour = limitFish((left-right)*2.21,1.8)*blocked
                if abs(detour)<0.1 { detour += blocked*side.z*0.54 }
            }
        }
        let impulse = dot(close,side)*2.75
        let schoolYaw = dot(side,group*0.58+alignment*1.45)*school
        let wander = f.wander+0.18*sin(Float(f.breathing)*0.21+f.bias*6.28)
        let lateral = (ahead.z-min(0.25,0.24*limitZ))/limitZ
        let centering = limitFish(-lateral*abs(lateral)*1.29,2.6)*side.z
        let retreat = exitX*side.x*endDanger*3 + exitZ*side.z*sideDanger*3
        var desired = wander + schoolYaw + impulse + detour + centering + retreat
        let yawMax = sp.agility*tempo/max(0.83,sqrt(Float(s.sizes[k])))
        let returnToSchool = school>0.38 && dot(group,forward) < -1.42 && dot(alignment,forward) < -0.23
        let endTurn = towardEnd>0.30 && fromEnd<endRange
        let avoidRock = blocked>0.83 && nearFloor+extent>min(limitY,p.y+0.4)
        let sideTurn = towardSide>0.52 && fromSide<sideRange
        // Commit to an arc instead of changing direction every time a neighbor
        // moves across the steering plane. Prefer the half with more open water.
        if f.commitment<=0 && (endTurn || sideTurn || returnToSchool || avoidRock) {
            var target = V3(axisX,0,limitFish(-p.z*1.02,0.7))
            if endTurn {
                target.x = exitX
            } else if sideTurn {
                target.z = exitZ*0.46
                if fromEnd < 0.76 { target.x = exitX }
            } else if returnToSchool {
                target = V3(group.x,0,limitFish(group.z,0.65))
            } else if avoidRock {
                target.x = -axisX
            }
            f.escape = normalize(target)
            var choice = dot(side,f.escape)
            if dot(f.escape,forward) < -0.76 {
                choice = -p.z*side.z*1.68 + 0.28*f.turn + detour*0.32
                if abs(choice)<0.077 { choice = f.bias>0.5 ? 1:-1 }
            }
            f.turnSign = choice>0 ? 1:-1
            f.commitment = 0.65+3.6/yawMax
        }
        if f.commitment>0 {
            let crossError = dot(side,f.escape)
            let along = dot(forward,f.escape)
            let remaining = atan2(crossError,along)
            if along>0.91 || (along>0 && crossError*f.turnSign<0) {
                f.commitment = 0
            } else {
                let arc = remaining*f.turnSign<0 ? Float.pi : abs(remaining)
                desired = f.turnSign*min(yawMax,arc*2.24) + impulse*0.13
                f.commitment -= dt
            }
        }
        let turnTarget = limitFish(desired,yawMax)
        f.steering = filtered(f.steering,turnTarget,9*tempo,dt)
        f.turn = filtered(f.turn,f.steering,6.7*tempo,dt)
        f.turnHistory = filtered(f.turnHistory,f.turn,6.6,dt)
        f.delayedTurn = filtered(f.delayedTurn,f.turnHistory,6.6,dt)
        f.heading += f.turn*dt

        // A thrust pulse is followed by a passive glide. At station the tail
        // quiets down and pectorals take over low-speed braking and trim.
        let turnLoad = saturateFish(abs(f.turn)/yawMax)
        let yielding = max(0,-dot(close,forward))
        let brakeTarget = max(danger,blocked*0.81,yielding,obstacleBrake)
        f.braking = filtered(f.braking,brakeTarget,brakeTarget>f.braking ? 10:4,dt)
        var effort:Float
        switch f.stroke {
        case .kick: effort = 1.2 + 0.99*sp.burst
        case .cruise: effort = f.cruise
        case .glide: effort = 0.085
        case .station: effort = 0.023
        }
        let follow = limitFish(dot(group,forward)*0.28*school,0.36)
        let demand = effort*(1+follow)*(1-0.86*f.braking)
        let amplitude = 0.077 + 0.60*demand + 0.47*turnLoad
        f.drive = filtered(f.drive,min(1.48,amplitude),amplitude>f.drive ? 10:5,dt)
        let frequency = sp.hz*tempo*(0.29+0.87*f.drive+0.22*turnLoad)
        f.phase += Double(dt*frequency)*2*Double.pi
        let fin = (1.24+0.77*f.character+0.7*f.braking+0.51*turnLoad)*tempo
        f.breathing += Double(dt*fin)*2*Double.pi
        let thrust = demand*(1 - 0.27*cos(Float(2*f.phase)-0.75))
        let drag = 0.69 + 0.64*sp.burst
        let gain = drag*tempo*(1+0.56*easeFish((thrust-1.1)/0.72))
        let friction = drag*tempo + 3.78*f.braking + 0.72*turnLoad
        let burstDrag = 1.75*max(0,f.speed/nominal-1.22)
        f.speed += dt*(nominal*thrust*gain - (friction+burstDrag+5.2*obstacleBrake)*f.speed)
        // Pitch and bank are independently damped, with a little restoring
        // torque as thrust subsides. Fin-supported rise need not tilt the body.
        var altitude = swimmingHeight(sp.depth,level:s.level,offset:s.depths[k]) + f.altitude
        altitude += 0.12*sin(Float(f.breathing)*0.127+f.character*6)
        altitude += limitFish((group.y+p.y-altitude)*school*0.64,0.62)
        let roam = easeFish((body-0.67)*2)
        let preferred:Float = k==8 ? (f.index%2 == 0 ? -0.42:0.74) : k==9 ? (f.index%2 == 0 ? 0.58:-0.64) : (f.bias-0.5)*1.38
        altitude += roam*preferred + close.y*(0.86+roam*0.71)
        let floorGoal = max(-2.14,f.floorAhead+0.09)+extent
        let targetY = min(limitY-0.032,max(floorGoal,altitude))
        f.goalY = filtered(f.goalY,targetY,blocked>0.15 ? 5.3:1.74,dt)
        let errorY = f.goalY-p.y
        let slope = limitFish(errorY*0.58 + close.y*0.21,0.36)
        f.pitchRate = filtered(f.pitchRate,limitFish((slope-f.pitch)*3,0.65),6.8,dt)
        f.pitch += f.pitchRate*dt
        let bank = limitFish(f.turn*(0.078+0.135*f.speed) + 0.023*f.steering,0.38)
        f.bankRate += dt*((bank-f.bank)*33-8.45*f.bankRate)
        f.bank += f.bankRate*dt
        let dir = V3(cos(f.heading),0,sin(f.heading))
        let speed = f.speed*cos(f.pitch)
        let slip = 1-exp(-dt*(8.04+4.13*turnLoad+4*f.braking))
        f.velocity += (dir*speed-f.velocity)*V3(slip,0,slip)
        let lift = limitFish(errorY*0.53,0.31+0.21*blocked) + obstacleBrake*0.18
        let rise = sin(f.pitch)*f.speed + lift + 0.022*sin(Float(f.breathing)*0.39)
        f.velocity.y = filtered(f.velocity.y,rise,3.54+3*blocked,dt)
        // Distance-proportional damping acts on velocity before integration.
        // It cannot reverse the heading or translate a fish sideways at a pane.
        let q = f.position
        let timeX = f.velocity.x>0 ? limitX-q.x : limitX+q.x
        let timeZ = f.velocity.z>0 ? limitZ-q.z : limitZ+q.z
        let capX = max(0,timeX)*3.1/max(0.001,abs(f.velocity.x))
        let capZ = max(0,timeZ)*3.1/max(0.001,abs(f.velocity.z))
        let cap = min(1,min(capX,capZ))
        f.velocity.x *= cap
        f.velocity.z *= cap
        f.velocity.y = min(max(0,limitY-q.y)*3.6,max(min(0,extent-2.15-q.y)*3.6,f.velocity.y))
        f.position += f.velocity*dt
        fish[i] = f
    }

    func update(_ settings:Settings,dt:Float) -> [[FishTransform]] {
        if settings.seed != lastSeed || settings.counts != lastCounts { spawn(settings) }
        lengths = fish.map { traits[$0.kind].length*$0.size*Float(settings.sizes[$0.kind]) }
        var time = settings.paused ? Float(0) : max(0,dt*Float(settings.speed))
        while time>0 {
            let step = min(time,1.0/60)
            if perception<=0 {
                observe()
                perception += 1.0/15
            }
            for i in fish.indices { advance(settings,i,step) }
            perception -= step
            time -= step
        }
        var groups = Array(repeating:[FishTransform](),count:32)
        for i in fish.indices {
            let f = fish[i]
            let k = f.kind, scale = lengths[i]
            let axis = V3(cos(f.heading)*cos(f.pitch),sin(f.pitch),sin(f.heading)*cos(f.pitch))
            let side = V3(-sin(f.heading),0,cos(f.heading))
            let up = cross(side,axis)*cos(f.bank) + side*sin(f.bank)
            let transform = simd_float4x4(columns:(V4(axis*scale,0),V4(up*scale,0),
                V4(cross(axis,up)*scale,0),V4(f.position,1)))
            let instance = FishTransform(model:transform,
                params:V4(Float(k),Float(f.phase),f.bias,f.drive),
                motion:V4(f.turn,f.delayedTurn,f.pitchRate,Float(f.breathing)),
                gait:V4(length(f.velocity)/scale,f.braking,f.character,f.steering))
            let low = scale*Float(settings.zoom)<0.9 || (settings.quality==0 && f.position.z<0) ||
                (fish.count>50 && f.position.z<0.75)
            groups[k+(low ? 16:0)].append(instance)
        }
        return groups
    }
}
