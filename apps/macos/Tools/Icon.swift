// swiftc Tools/Icon.swift -o /tmp/NerinaIcon && /tmp/NerinaIcon Nerina.icns
// Draw once from Bézier curves, then downsample to each required resolution.
import AppKit

typealias P = CGPoint
let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
func color(_ hex: Int, _ opacity: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: rgb, components: [CGFloat((hex >> 16) & 255) / 255,
        CGFloat((hex >> 8) & 255) / 255, CGFloat(hex & 255) / 255, opacity])!
}
func p(_ x: CGFloat, _ y: CGFloat) -> P { P(x: x, y: y) }
func curve(_ start: P, _ sections: [[CGFloat]], close: Bool = true) -> CGPath {
    let path = CGMutablePath()
    path.move(to: start)
    for s in sections {
        path.addCurve(to: p(s[4],s[5]), control1: p(s[0],s[1]), control2: p(s[2],s[3]))
    }
    if close { path.closeSubpath() }
    return path
}
func disc(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> CGPath {
    CGPath(ellipseIn: CGRect(x: x-radius, y: y-radius, width: 2*radius, height: 2*radius), transform: nil)
}

func paint(_ ctx: CGContext) {
    let ink = color(0x0B2636)
    let white = color(0xFFFFFF)
    let ivory = color(0xFFF9E4)
    func fill(_ path: CGPath, _ tint: CGColor) {
        ctx.addPath(path)
        ctx.setFillColor(tint)
        ctx.fillPath()
    }
    func line(_ path: CGPath, _ tint: CGColor, _ width: CGFloat) {
        ctx.addPath(path)
        ctx.setLineWidth(width)
        ctx.setLineJoin(.round)
        ctx.setLineCap(.round)
        ctx.setStrokeColor(tint)
        ctx.strokePath()
    }
    func wash(_ path: CGPath, _ shades: [CGColor], _ from: P, _ to: P) {
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        let gradient = CGGradient(colorsSpace: rgb, colors: shades as CFArray, locations: nil)!
        ctx.drawLinearGradient(gradient, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }
    func glow(_ center: P, _ radius: CGFloat, _ tint: Int, _ intensity: CGFloat) {
        let gradient = CGGradient(colorsSpace: rgb,
            colors: [color(tint,intensity),color(tint,0)] as CFArray, locations: nil)!
        ctx.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
    }
    func bubble(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
        let circle = disc(x,y,r)
        wash(circle,[color(0x9DFDFF,0.77), color(0x99FFFF,0.06), color(0x59DBFF,0.18), color(0xB6FFFD,0.66)],p(x,y-r),p(x,y+r))
        line(circle,color(0xD1FFFF,0.45),r*0.08)
        fill(disc(x-r*0.35,y-r*0.47,r*0.21),color(0xFFFFFF,0.85))
    }

    // The familiar macOS tile, with light refracting into a cool water column.
    let tile = CGPath(roundedRect: CGRect(x: 100,y: 100,width: 824,height: 824), cornerWidth: 187, cornerHeight: 187, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0,height: -11), blur: 24, color: color(0x02162E,0.28))
    fill(tile,ink)
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(tile)
    ctx.clip()
    wash(tile,[color(0x39D8CB),color(0x0A99AF),color(0x006285),color(0x083052),color(0x032039)],p(360,100),p(625,942))
    glow(p(275,82),490,0x9DFFED,0.59)
    let rays: [(CGFloat,CGFloat,CGFloat,CGFloat)] = [
        (144,204,30,57), (255,336,260,396), (354,380,413,472), (422,556,615,862), (588,637,931,1080)
    ]
    for (left,right,floorL,floorR) in rays {
        let shaft = CGMutablePath()
        shaft.addLines(between:[p(left,94),p(right,94),p(floorR,647),p(floorL,647)])
        wash(shaft,[color(0xE0FFF7,0.16),color(0xE0FFF7,0)],p(left,95),p(floorL,595))
    }
    glow(p(208,746),450,0x12CEE3,0.27)
    glow(p(794,804),330,0x174CBC,0.27)
    bubble(250,296,37)
    bubble(326,205,19)
    bubble(744,744,24)
    bubble(671,807,12)

    // An ocellaris, turned slightly upward. All bands are clipped to its silhouette.
    ctx.saveGState()
    ctx.translateBy(x: 510, y: 512)
    ctx.rotate(by: 0.15)
    ctx.translateBy(x: -510, y: -512)
    let body = curve(p(180,527),[
        [183,429,300,342,434,342],
        [586,342,655,463,734,478],
        [754,492,755,526,732,544],
        [639,567,602,680,421,680],
        [280,680,177,591,180,527]
    ])
    let tail = curve(p(665,485),[
        [746,486,786,393,837,418],
        [887,444,892,571,839,601],
        [791,629,743,536,665,540]
    ])
    let back = curve(p(322,379),[
        [371,251,507,217,552,305],
        [574,347,604,318,642,340],
        [672,357,668,435,709,477],
        [590,474,503,409,322,379]
    ])
    let ventral = curve(p(409,643),[
        [456,719,515,756,537,729],
        [571,682,600,695,640,676],
        [671,661,651,609,683,567],
        [614,581,508,619,409,643]
    ])
    let orange = [color(0xFFCC52), color(0xFF7E1B), color(0xFE4611), color(0xE33014)]
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0,height: -20), blur: 35, color: color(0x001A33,0.52))
    for shape in [back,ventral,tail,body] { fill(shape, ink) }
    ctx.restoreGState()
    for fin in [back,ventral,tail] {
        let box = fin.boundingBox
        wash(fin,orange,p(500,box.minY),p(500,box.maxY))
        line(fin,ink,27)
        line(fin,color(0xE6F5E9),7)
    }
    for i in -2...2 {
        let offset = CGFloat(i)*26
        line(curve(p(736,510+offset*0.38),[[772,510+offset*0.51,801,510+offset*0.88,836,510+offset]],close:false), color(0x9D2916,0.24),6)
    }
    wash(body,orange,p(374,346),p(438,687))
    ctx.saveGState()
    ctx.addPath(body)
    ctx.clip()
    glow(p(332,395),199,0xFFE677,0.6)
    glow(p(386,724),231,0xFFAC48,0.73)
    let bands = [
        curve(p(348,318),[[389,344,445,342,437,356],[394,455,403,602,464,705],[429,710,391,703,367,687],[302,562,332,413,348,318]]),
        curve(p(539,331),[[553,356,609,368,626,397],[606,435,607,554,648,654],[607,678,560,693,537,719],[553,615,536,559,501,534],[473,513,479,485,499,471],[524,451,554,423,539,331]]),
        curve(p(679,417),[[704,430,727,439,727,443],[724,480,724,531,733,579],[712,583,691,595,677,604],[660,547,660,475,679,417]])
    ]
    for band in bands {
        line(band,ink,25)
        wash(band,[ivory,white,color(0xD4F4FE),color(0x8AB9D4)],p(389,363),p(413,687))
    }
    line(body,color(0x78162B,0.13),48)
    ctx.restoreGState()
    line(body,ink,15)
    line(curve(p(238,437),[[321,337,488,334,569,406]],close:false),color(0xFFFFFF,0.55),9)

    // Folded pectoral fin and a bright little catchlight.
    let wing = curve(p(400,531),[[417,501,518,497,536,546],[558,596,532,640,490,625],[456,614,380,569,400,531]])
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0,height: -9), blur: 11, color: color(0x462131,0.42))
    fill(wing,ink)
    ctx.restoreGState()
    wash(wing,orange,p(434,506),p(477,633))
    line(wing,ink,13)
    line(curve(p(425,534),[[454,521,496,529,510,541]],close:false),color(0xFFDD85,0.9),6)
    line(curve(p(417,553),[[449,556,482,578,501,599]],close:false),color(0xC12B12,0.52),7)
    fill(disc(277,486,43),color(0xD25614))
    fill(disc(277,482,43),ivory)
    wash(disc(277,482,36),[color(0x113346),color(0x040A1B),color(0x19475E)],p(265,454),p(294,516))
    fill(disc(266,468,11),white)
    fill(disc(294,492,5),color(0x9AE9FF,0.83))
    line(curve(p(185,542),[[205,559,226,560,243,544]],close:false),ink,10)
    ctx.restoreGState()
    line(tile,color(0xE7FFFF,0.41),7)
    ctx.restoreGState()
}

let output = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "Nerina.icns")
let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".iconset")
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: directory) }
let master = CGContext(data:nil,width:1024,height:1024,bitsPerComponent:8,bytesPerRow:0,space:rgb,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
master.translateBy(x:0,y:1024)
master.scaleBy(x:1,y:-1)
paint(master)
let source = master.makeImage()!
for size in [16,32,128,256,512] {
    for scale in 1...2 {
        let pixels = size*scale
        let ctx = CGContext(data:nil,width:pixels,height:pixels,bitsPerComponent:8,bytesPerRow:0,space:rgb,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.interpolationQuality = .high
        ctx.draw(source, in: CGRect(x:0, y:0, width:pixels, height:pixels))
        let image = NSBitmapImageRep(cgImage:ctx.makeImage()!)
        let suffix = scale == 2 ? "@2x" : ""
        let file = directory.appendingPathComponent("icon_\(size)x\(size)\(suffix).png")
        try image.representation(using:.png,properties:[:])!.write(to:file)
    }
}
let convert = Process()
convert.executableURL = URL(fileURLWithPath:"/usr/bin/iconutil")
convert.arguments = ["--convert","icns",directory.path,"--output",output.path]
try convert.run()
convert.waitUntilExit()
if convert.terminationStatus != 0 { throw CocoaError(.fileWriteUnknown) }
