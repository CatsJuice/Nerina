import Foundation

struct Decoration: Codable, Equatable, Identifiable {
    var id = UUID()
    var kind: Int
    var x: Double
    var z: Double
    var size: Double
    var rotation: Double
    var seed: Int
    var valid: Bool {
        (0...9).contains(kind) && (-5.25...5.25).contains(x) && (-1.68...1.68).contains(z) &&
        (0.3...2).contains(size) && (-180...180).contains(rotation) && (0...1_000_000).contains(seed)
    }
}

struct Lamp: Codable, Equatable, Identifiable {
    var id = UUID()
    var x = 0.0, z = 0.72, y = 3.16 + Tank.lift
    var targetX = 0.0, targetZ = -0.42
    var angle = 36.0, power = 1.45
    var rgb = [1.0, 0.93, 0.79]
    var enabled = true
    var valid: Bool {
        abs(x) <= 5.3 && abs(z) <= 1.85 && Tank.lightRange.contains(y) &&
        abs(targetX) <= 5.4 && abs(targetZ) <= 1.9 && (10...65).contains(angle) &&
        (0...3).contains(power) && rgb.count == 3 && rgb.allSatisfy { (0...1).contains($0) }
    }
}

struct Settings: Codable, Equatable {
    var formatVersion = 3
    var counts = [0,0,0,0,0,0,0,0, 0,0,10,3,2,4,0,3]
    var level = 2.23 + Tank.lift, glass = 1.0, backdrop = 0
    var roomLight = 0.94, roomBlur = 0.20, roomMotion = 0.78
    var lamps = [
        Lamp(x:-3.64, z:0.73, y:3.24 + Tank.lift, targetX:-2.7, targetZ:-0.5, angle:34, power:1.82, rgb:[1,0.94,0.78]),
        Lamp(x:-0.35,z:0.62,y:3.24 + Tank.lift, targetX:0.18,targetZ:0,angle:31,power:1.58,rgb:[0.78,0.94,1]),
        Lamp(x:3.48,z:0.42,y:3.24 + Tank.lift,targetX:2.95,targetZ:-0.33,angle:36,power:1.71,rgb:[1,0.94,0.78])
    ]
    var sizes = Array(repeating: 1.0, count: 16)
    var extras: [Decoration] = []
    var sunAngle = -18.78, sunPower = 0.54
    var paces = Array(repeating: 1.0, count: 16)
    var depths = Array(repeating: 0.0, count: 16)
    var speed = 0.81, schooling = 0.63
    var rocks = 1.0, corals = 1.0, grass = 1.0, current = 1.0
    var bubbles = 0.55, particles = 0.36
    var brightness = 1.0, caustics = 0.67, rays = 0.90, clarity = 1.0
    var yaw = 21.0, pitch = 10.0, zoom = 1.0
    var seed = 213, layout = 0, palette = 0, fps = 30, quality = 1
    var wallpaper = false, paused = false, adaptive = true, shadows = true, allScreens = true

    static func decode(_ data:Data) throws -> Settings {
        // Keep Nerina 2.0 layouts and the user's wallpaper preferences intact.
        guard var fields = try JSONSerialization.jsonObject(with:data) as? [String:Any] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let defaults=Settings()
        for (k,value) in ["roomLight":defaults.roomLight, "roomBlur":defaults.roomBlur, "roomMotion":defaults.roomMotion] where fields[k] == nil {
            fields[k]=value
        }
        if fields["formatVersion"] == nil { fields["formatVersion"] = 2 }
        var scene = try JSONDecoder().decode(Settings.self,from:JSONSerialization.data(withJSONObject:fields))
        if scene.formatVersion == 2 {
            // Preserve the air gap and the distance between each lamp and the
            // rim. World-space x/z, target positions and camera stay untouched.
            scene.level += Tank.lift
            for i in scene.lamps.indices { scene.lamps[i].y += Tank.lift }
            scene.formatVersion = 3
        }
        return try scene.validated()
    }
    func validated() throws -> Settings {
        guard formatVersion == 3, (0.15...1.6).contains(roomLight), (0...1).contains(roomBlur), (0...1).contains(roomMotion),
              lamps.count <= 6, lamps.allSatisfy({ $0.valid }), Set(lamps.map { $0.id }).count == lamps.count,
              Tank.waterRange.contains(level), (0...1.5).contains(glass), (0...2).contains(backdrop),
              extras.count <= 24, extras.allSatisfy({ $0.valid }), Set(extras.map { $0.id }).count == extras.count,
              paces.count == 16, depths.count == 16, paces.allSatisfy({ (0.4...1.6).contains($0) }),
              depths.allSatisfy({ (-1...1).contains($0) }), (-55...55).contains(sunAngle), (0...2).contains(sunPower),
              counts.count == 16, sizes.count == 16,
              counts.allSatisfy({ (0...16).contains($0) }), sizes.allSatisfy({ (0.5...1.6).contains($0) }),
              (0.1...2).contains(speed), (0...1).contains(schooling),
              [rocks, corals, grass].allSatisfy({ (0...1.5).contains($0) }),
              [current, bubbles, particles, caustics, rays].allSatisfy({ (0...2).contains($0) }),
              (0.35...1.7).contains(brightness), (0.35...1.8).contains(clarity),
              abs(yaw) <= 45, (-8...23).contains(pitch), (0.75...2.2).contains(zoom),
              (0...1_000_000).contains(seed), (0...2).contains(layout),
              (0...3).contains(palette), [15,24,30,60].contains(fps), (0...3).contains(quality)
        else { throw CocoaError(.fileReadCorruptFile) }
        return self
    }

    func scene(_ id: Int) -> Settings {
        var s = Settings()
        s.wallpaper = wallpaper
        s.allScreens = allScreens
        s.fps = fps
        s.quality = quality
        s.adaptive = adaptive
        s.shadows = shadows
        s.paused = paused
        if id == 1 {
            s.layout = 1; s.palette = 0; s.seed = 9281; s.backdrop = 2
            s.counts = [0,0,0,0,0,0,0,0, 2,3,0,0,0,0,0,9]
            s.yaw = -17; s.pitch = 12; s.caustics = 0.82
            s.grass = 0.75; s.corals = 0; s.rays = 0.60
            s.lamps = [Lamp(x:-2.6, targetX:-1.7, angle:44, power:2.2),Lamp(x:2.7, targetX:2, angle:40, power:2.1)]
        } else if id == 2 {
            s.yaw = -24; s.pitch = 12; s.layout = 2; s.palette = 1; s.seed = 1841
            s.counts = [3,2,2,1,1,8,1,2, 0,0,0,0,0,0,0,0]
            s.particles = 0.54; s.speed = 0.75; s.bubbles = 0.85
            s.grass = 0.58; s.rocks = 1.1; s.corals = 1.3; s.sunPower = 0.36
            s.lamps[0].rgb = [0.53,0.69,1]
            s.lamps[2].rgb = [0.58,0.77,1]
        } else if id == 3 {
            s.backdrop = 1; s.seed = 611; s.layout = 0; s.palette = 3; s.yaw = 8; s.pitch = 6
            s.counts = [0,0,0,0,0,0,0,0, 0,0,9,0,0,0,1,0]
            s.sizes[14] = 1.51; s.sizes[10] = 0.87
            s.rocks = 0.56; s.grass = 0.77; s.corals = 0.55; s.rays = 1.6
            s.speed = 0.62; s.sunPower = 0.23; s.brightness = 1.28
            s.lamps = [
                Lamp(x:-3.73,z:0.33,y:3.28 + Tank.lift,targetX:-3.86,targetZ:-0.15,angle:27,power:2.61,rgb:[0.31,0.56,1]),
                Lamp(x:-1.32,z:1.26,y:3.07 + Tank.lift,targetX:0.8,targetZ:0.22,angle:29,power:2.38,rgb:[1,0.52,0.24]),
                Lamp(x:3.88,z:1.11,y:3.21 + Tank.lift,targetX:2.69,targetZ:-0.75,angle:32,power:2.16,rgb:[0.39,0.84,1])]
            s.extras = [
                Decoration(kind:6,x:1.83,z:-0.86,size:1.14,rotation:24,seed:98),
                Decoration(kind:8,x:1.73,z:-0.87,size:1.20,rotation:14,seed:175),
                Decoration(kind:9,x:0.92,z:-1.37,size:1.53,rotation:-34,seed:16),
                Decoration(kind:5,x:2.26,z:1.2,size:0.49,rotation:23,seed:444)]
        } else if id == 4 {
            s.backdrop=1; s.seed=482; s.rocks=0; s.corals=0; s.grass=0; s.bubbles=0
            s.counts=Array(repeating:0,count:16)
            s.lamps=[]
        }
        return s
    }
}
