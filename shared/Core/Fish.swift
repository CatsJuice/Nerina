import Foundation
import simd

// Measurements are thousandths of the total length. Each cross section stores
// dorsal height, keel height and half breadth, independently of the fin shape.
private struct Ichthyotype {
    let stations: [V3]
    let eye: V3                         // x, y, radius
    let lip: V2                         // mouth corner
    let tail: V3                        // spread, fork depth, symmetry
    let dorsal: [V2]                    // free edges, from front to back
    let anal: [V2]
    let dorsalEnd: Float
    let analEnd: Float

    let xs: [Float]
    init(_ measurements: [[Float]], _ eye: V3, _ lip: V2, _ tail: V3,
         _ dorsal: [[Float]], _ anal: [[Float]], _ dorsalEnd: Float, _ analEnd: Float, caudal: Float = -320) {
        // A long-finned fish allocates more of its length to the tail, but
        // the mouth and eyes stay attached to the anterior skull landmarks.
        let template: [Float] = [-320,-270,-210,-120,0,140,260,340,400,450,480,500]
        xs = template.map { $0 + (caudal + 320) * max(0, (340 - $0) / 660) }
        stations = measurements.map { V3($0[0], $0[1], $0[2]) }
        self.eye = eye
        self.lip = lip
        self.tail = tail
        self.dorsal = dorsal.map { V2($0[0], $0[1]) }
        self.anal = anal.map { V2($0[0], $0[1]) }
        self.dorsalEnd = dorsalEnd
        self.analEnd = analEnd
    }

    // Piecewise Hermite curves let the shoulder, snout, and peduncle change
    // diameter at different rates even though the stations aren't equidistant.
    func section(_ x: Float) -> V3 {
        var i = 0
        while i < 10 && xs[i + 1] < x { i += 1 }
        let j = i + 1, a = max(0, i - 1), b = min(11, j + 1)
        let dx = xs[j] - xs[i]
        let f = min(1, max(0, (x - xs[i]) / dx))
        let m = (stations[j] - stations[a]) * (dx / (xs[j] - xs[a]))
        let n = (stations[b] - stations[i]) * (dx / (xs[b] - xs[i]))
        let v = simd_mix(stations[i], stations[j], V3(repeating:f*f*(3-2*f)))
        return v + (m * (1-f) - n*f) * (f*(1-f))
    }

    // Offset from the midplane at one point on a flank.
    func flank(_ x: Float, _ y: Float) -> Float {
        let c = section(x)
        let s = (2*y - c.x - c.y) / max(1,c.x-c.y)
        return c.z * sqrt(max(0,1 - s*s)) * (1 + 0.105*s)
    }

    static let species = [
        // Amphiprion ocellaris
        Ichthyotype([[49,-46,15],[52,-52,26],[77,-81,39],[119,-123,59],[155,-159,83],[164,-176,97],[145,-171,91],[114,-144,79],[84,-110,62],[43,-76,45],[14,-51,29],[-14,-20,4]],
                    V3(355,32,41), V2(405,-41), V3(116,-63,3),
                    [[255,140],[208,205],[156,213],[97,214],[18,208],[-45,177],[-106,185],[-164,175],[-208,148],[-226,117],[-226,92],[-205,77]],
                    [[35,-153],[-4,-195],[-75,-207],[-132,-192],[-179,-155],[-186,-127],[-169,-99]], -187,-146),
        // Paracanthurus hepatus
        Ichthyotype([[38,-36,13],[43,-43,21],[70,-72,31],[128,-131,49],[185,-177,69],[206,-192,78],[184,-176,71],[146,-145,63],[103,-108,51],[51,-73,39],[12,-49,23],[-21,-24,4]],
                    V3(337,55,35), V2(442,-40), V3(175,89,5),
                    [[289,166],[252,211],[181,236],[105,251],[27,253],[-61,241],[-132,216],[-182,185],[-211,147],[-216,108],[-204,77]],
                    [[102,-186],[42,-224],[-44,-229],[-127,-205],[-184,-171],[-207,-124],[-202,-77]], -178,-176),
        // Zebrasoma flavescens
        Ichthyotype([[39,-41,9],[44,-44,17],[77,-76,28],[144,-153,41],[210,-203,57],[219,-214,65],[175,-191,57],[94,-144,43],[29,-104,29],[-17,-75,20],[-26,-64,15],[-42,-45,3]],
                    V3(287,73,35), V2(433,-50), V3(156,36,1),
                    [[235,183],[233,249],[199,301],[152,330],[83,346],[10,348],[-55,330],[-134,289],[-192,237],[-231,183],[-235,135],[-217,86],[-205,68]],
                    [[141,-205],[99,-266],[55,-295],[-14,-301],[-97,-261],[-156,-224],[-195,-179],[-216,-121],[-208,-77]], -192,-181),
        // Pomacanthus imperator
        Ichthyotype([[52,-53,18],[59,-62,29],[105,-113,37],[170,-171,55],[220,-209,75],[238,-215,78],[206,-194,72],[152,-157,61],[96,-116,48],[26,-86,36],[-4,-71,22],[-37,-41,5]],
                    V3(337,65,33), V2(426,-57), V3(130,-37,3),
                    [[303,169],[284,227],[229,253],[153,273],[39,291],[-90,300],[-206,290],[-331,296],[-264,254],[-248,212],[-242,160],[-224,112],[-204,94]],
                    [[108,-203],[57,-250],[-48,-253],[-151,-235],[-241,-214],[-306,-218],[-248,-171],[-230,-131],[-208,-104]], -185,-183),
        // Zanclus cornutus
        Ichthyotype([[34,-32,12],[47,-48,17],[105,-95,27],[199,-174,43],[252,-228,56],[234,-249,62],[153,-223,53],[41,-172,37],[-47,-147,24],[-80,-137,17],[-85,-131,12],[-104,-110,3]],
                    V3(270,28,31), V2(436,-111), V3(141,66,0),
                    [[157,214],[132,316],[81,400],[-7,472],[-108,520],[-240,548],[-400,540],[-252,536],[-110,505],[-28,460],[6,412],[-34,356],[-122,285],[-193,227],[-226,159],[-228,111],[-212,90]],
                    [[120,-241],[43,-306],[-15,-330],[-70,-311],[-144,-256],[-193,-187],[-220,-118],[-202,-94]], -189,-180),
        // Chromis viridis
        Ichthyotype([[36,-34,12],[36,-36,21],[53,-59,34],[94,-102,57],[143,-146,78],[163,-158,87],[139,-137,79],[107,-108,64],[76,-78,50],[44,-44,36],[27,-24,23],[8,5,3]],
                    V3(356,34,45), V2(413,-24), V3(153,104,-3),
                    [[241,134],[177,195],[70,197],[-23,179],[-124,177],[-197,133],[-199,94],[-185,64]],
                    [[33,-143],[-31,-185],[-115,-170],[-184,-130],[-183,-77]], -164,-154),
        // Centropyge bispinosa
        Ichthyotype([[48,-46,14],[52,-56,21],[84,-90,32],[145,-159,51],[188,-199,73],[200,-195,82],[169,-175,73],[122,-142,60],[78,-111,48],[19,-88,37],[-8,-71,24],[-37,-41,4]],
                    V3(341,42,42), V2(443,-57), V3(134,-47,2),
                    [[249,164],[202,212],[136,242],[42,254],[-90,269],[-194,244],[-242,212],[-256,174],[-234,117],[-211,86]],
                    [[79,-192],[20,-235],[-73,-250],[-166,-225],[-223,-192],[-240,-151],[-218,-102]], -190,-180),
        // Pterapogon kauderni
        Ichthyotype([[32,-33,12],[39,-37,18],[65,-63,33],[119,-114,54],[161,-163,73],[187,-183,83],[177,-158,75],[132,-117,63],[90,-86,51],[55,-54,38],[39,-30,25],[18,14,3]],
                    V3(347,42,54), V2(352,-59), V3(219,114,0),
                    [[245,168],[167,331],[136,274],[113,239],[75,213],[49,188],[30,171],[-58,263],[-180,323],[-344,349],[-238,302],[-169,223],[-153,177],[-174,126],[-189,75]],
                    [[55,-156],[0,-225],[-113,-261],[-248,-267],[-204,-225],[-185,-157],[-195,-80]], -164,-154),
        // Cyprinus carpio • tricolor koi
        Ichthyotype([[43,-41,15],[49,-45,22],[58,-60,35],[85,-78,59],[109,-102,83],[122,-115,94],[106,-112,88],[76,-100,81],[47,-82,63],[14,-67,44],[-9,-54,28],[-32,-36,5]],
                    V3(370,5,26), V2(429,-48), V3(124,73,0),
                    [[135,111],[63,178],[27,197],[17,182],[-6,158],[-70,138],[-126,131],[-170,103],[-172,85],[-153,73]],
                    [[-116,-72],[-144,-113],[-234,-127],[-212,-101],[-191,-65]], -135,-180),
        // Carassius auratus • split-tailed fantail
        Ichthyotype([[82,-10,19],[87,-18,37],[108,-57,68],[152,-127,101],[184,-173,122],[185,-187,133],[137,-174,120],[104,-136,99],[86,-103,80],[60,-69,60],[38,-36,34],[8,4,6]],
                    V3(388,16,37), V2(437,-24), V3(211,116,-4),
                    [[231,154],[187,245],[138,300],[116,308],[86,267],[56,229],[1,192],[-73,165],[-100,146],[-41,114],[-9,91]],
                    [[82,-133],[42,-203],[-46,-224],[-92,-214],[-43,-158],[26,-92]], -5,32,caudal:-76),
        // Paracheirodon innesi • neon tetra
        Ichthyotype([[34,-32,11],[37,-35,16],[46,-44,22],[66,-71,34],[88,-96,46],[97,-109,56],[83,-93,55],[61,-74,49],[45,-58,39],[29,-38,29],[21,-20,18],[8,5,4]],
                    V3(376,13,34), V2(417,-21), V3(119,86,0),
                    [[71,85],[6,153],[-64,180],[-56,135],[-73,97],[-62,74]],
                    [[41,-94],[-22,-161],[-59,-126],[-139,-100],[-211,-90],[-196,-64],[-160,-51]], -49,-175),
        // Pterophyllum scalare • silver angelfish
        Ichthyotype([[48,-45,12],[61,-62,19],[91,-107,24],[163,-173,35],[216,-220,49],[229,-224,57],[169,-176,58],[99,-127,48],[70,-87,36],[43,-56,26],[21,-32,17],[4,0,5]],
                    V3(313,34,38), V2(426,-21), V3(207,46,0),
                    [[176,205],[108,297],[21,438],[-39,520],[-122,586],[-208,613],[-153,567],[-136,485],[-124,376],[-146,269],[-222,145],[-287,105],[-229,82]],
                    [[108,-207],[56,-299],[-54,-475],[-127,-543],[-241,-606],[-176,-531],[-150,-429],[-164,-296],[-213,-200],[-289,-99],[-218,-82]], -212,-197),
        // Symphysodon • red turquoise discus
        Ichthyotype([[67,-61,16],[105,-103,27],[178,-187,42],[248,-245,57],[292,-285,75],[308,-279,82],[274,-238,70],[205,-175,59],[139,-116,48],[69,-68,36],[27,-44,23],[-12,-17,4]],
                    V3(331,52,41), V2(438,-32), V3(137,-39,0),
                    [[290,240],[271,304],[215,348],[137,367],[40,376],[-72,353],[-171,310],[-258,243],[-313,169],[-331,126],[-298,107]],
                    [[174,-249],[111,-330],[9,-363],[-108,-336],[-198,-287],[-268,-207],[-321,-131],[-293,-97]], -265,-261,caudal:-361),
        // Poecilia reticulata • mosaic delta guppy
        Ichthyotype([[46,-38,11],[47,-40,17],[48,-44,22],[55,-51,29],[65,-66,37],[79,-90,46],[82,-97,48],[72,-80,45],[61,-51,37],[47,-18,27],[39,4,17],[28,25,4]],
                    V3(397,17,32), V2(449,-2), V3(207,-77,7),
                    [[188,69],[134,142],[72,176],[-44,183],[-140,154],[-53,130],[-4,95],[52,74],[63,55]],
                    [[155,-70],[96,-118],[25,-120],[98,-87],[85,-54]], 62,97,caudal:-122),
        // Betta splendens • halfmoon
        Ichthyotype([[59,-47,14],[60,-53,18],[73,-64,26],[87,-71,37],[98,-87,48],[107,-104,54],[105,-111,55],[92,-94,48],[83,-67,40],[65,-38,32],[49,-12,22],[27,23,6]],
                    V3(394,28,34), V2(402,-17), V3(282,-244,0),
                    [[206,85],[155,168],[79,233],[-44,262],[-125,247],[-202,224],[-218,202],[-176,170],[-148,116],[-105,69]],
                    [[258,-92],[222,-164],[137,-218],[48,-264],[-61,-284],[-145,-270],[-201,-240],[-218,-206],[-179,-151],[-132,-79]], -80,-79,caudal:-138),
        // Danio rerio • zebra danio
        Ichthyotype([[27,-26,11],[30,-32,16],[39,-43,20],[53,-61,29],[68,-80,38],[76,-85,42],[65,-77,43],[56,-57,38],[45,-38,29],[36,-17,22],[31,-2,12],[21,18,3]],
                    V3(387,15,32), V2(437,-6), V3(99,62,0),
                    [[-4,63],[-54,121],[-130,135],[-164,125],[-139,93],[-145,69],[-123,43]],
                    [[32,-68],[-25,-122],[-121,-121],[-217,-104],[-163,-56]], -119,-163)
    ]
}

private func edgePoint(_ controls: [V2], _ f: Float) -> V2 {
    let last = controls.count - 1
    let t = Float(last) * f
    let i = min(last - 1, Int(t))
    let u = t - Float(i)
    let a = controls[i], b = controls[i+1]
    let da = (b - controls[max(0, i-1)]) * 0.5
    let db = (controls[min(last, i+2)] - a) * 0.5
    let m = simd_mix(a, b, V2(repeating:u*u*(3-2*u)))
    return m + (da * (1-u) - db*u) * (u*(1-u))
}

private struct FishBuilder {
    var mesh = Mesh()

    // Compute normals after sampling, so the lobes, taper and fin corrugation
    // also affect the reflected light. Closed loops share seam normals.
    mutating func surface(_ cols: Int, _ rows: Int, wrapV: Bool = false,
                          facing: Float = 1, _ sample: (Float,Float) -> Vertex) {
        let base = mesh.vertices.count
        let stride = cols+1
        for j in 0...rows {
            for i in 0...cols {
                var v = sample(Float(i)/Float(cols),Float(j)/Float(rows))
                v.p *= 0.001
                mesh.vertices.append(v)
            }
        }
        for j in 0...rows {
            for i in 0...cols {
                let k = base+j*stride+i
                if simd_length_squared(mesh.vertices[k].n) < 0.1 {
                    let a = (i == 0 ? k : k-1), b = (i == cols ? k : k+1)
                    let c = (j == 0 ? (wrapV ? k+(rows-1)*stride : k) : k-stride)
                    let d = (j == rows ? (wrapV ? k-(rows-1)*stride : k) : k+stride)
                    let u = mesh.vertices[b].p - mesh.vertices[a].p
                    let v = mesh.vertices[d].p - mesh.vertices[c].p
                    let n = simd_cross(u,v)
                    mesh.vertices[k].n = simd_length_squared(n) > 1e-20 ? simd_normalize(n)*facing : V3(0,0,1)
                }
                if j < rows && i < cols {
                    let a = UInt32(k), c = UInt32(k+stride)
                    if facing > 0 {
                        mesh.indices.append(contentsOf:[a,a+1,c,c,a+1,c+1])
                    } else {
                        mesh.indices.append(contentsOf:[a,c,a+1,c,c+1,a+1])
                    }
                }
            }
        }
    }
}

func makeFish(_ species: Int, low: Bool) -> Mesh {
    let model = Ichthyotype.species[species]
    var fb = FishBuilder()
    let tau = Float.pi*2
    let mouthY = (model.stations[11].x + model.stations[11].y) * 0.5
    let peduncle = model.xs[0]
    fb.surface(low ? 26:60, low ? 14:32, wrapV:true) { u,v in
        // Cosine bias gives the snout and the narrow tail base extra samples.
        let x = peduncle + ((500-peduncle)*0.5)*(1-cos(Float.pi*u))
        let r = model.section(x)
        let s = sin(tau*v)
        let y = ((r.x+r.y) + (r.x-r.y)*s*min(1,(500-x)/2)) * 0.5
        let z = r.z*cos(tau*v)*(1+0.105*s) * min(1,(x-peduncle)/26,(500-x)/2)
        let p = V3(x,y,z)
        return Vertex(p:p,n:.zero,uv:V2(u,s),data:V4(0,model.eye.x*0.001,model.eye.y*0.001,model.eye.z*0.001))
    }

    // Paired glassy eyes seat on the tilted surface of the head. Their polar
    // UVs are orthographic in the corneal plane, for a circular limbus and pupil.
    for side: Float in [-1,1] {
        let e = model.eye
        let z = model.flank(e.x,e.y)
        let dx = model.flank(e.x-1,e.y)-model.flank(e.x+1,e.y)
        let dy = model.flank(e.x,e.y-1)-model.flank(e.x,e.y+1)
        let normal = simd_normalize(V3(dx,dy,side*2))
        let right = simd_normalize(V3(abs(normal.z),0,-side*normal.x))
        let up = simd_cross(normal,right)*side
        let center = V3(e.x,e.y,z*side) - normal*(e.z*0.12)
        fb.surface(low ? 5:10,low ? 12:26,wrapV:true,facing:side) { u,v in
            let theta = 0.002 + u*2.22
            let polar = V2(cos(v*tau),sin(v*tau)) * sin(theta)
            let radial = right*polar.x + up*polar.y
            let n = simd_normalize(radial*0.57 + normal*cos(theta))
            let pos = center + (radial + normal*(0.57*cos(theta)))*e.z
            return Vertex(p:pos,n:n,uv:polar,data:V4(1,side,0,0))
        }
    }

    // Upper and lower lips are separate curved tubes. The dark, recessed seam
    // running between them wraps from one jaw corner to the other.
    for layer: Float in [0,1,-1] {
        if low && layer != 0 { continue }
        fb.surface(low ? 12:32,low ? 4:7,wrapV:true) { u,v in
            let w = u*2-1
            let s: Float = w >= 0 ? 1:-1
            let t = abs(w)
            let x = 500-(500-model.lip.x)*t*t
            let gape = 1 - pow(t,3)
            let curvature: Float = species == 7 ? 10:5
            let y = mouthY + (model.lip.y-mouthY)*t - curvature*sin(t*Float.pi)
            let z = min(1,t*16)*model.flank(x,y)
            let normal = simd_normalize(V3(0.16 + 1.7*(1-t)*(1-t),0,s*min(1,t*6)))
            let radius = (layer == 0 ? 3.8:5.4)*(0.1 + 0.9*gape)
            let n = normal*cos(tau*v) + V3(0,sin(tau*v),0)
            var p = V3(x,y+layer*6.6*gape,s*z) + n*radius
            p.x = min(p.x,500)
            return Vertex(p:p,n:n,uv:V2(t,v),data:V4(layer==0 ? 3:2,layer,0,0))
        }
    }

    // Paired fin membranes are two-sided. Their root-to-tip parameter is
    // preserved in uv.y, so animated rotation has no displacement at the base.
    // The tail fork, the doubled veils of a fantail and a betta's semicircle
    // use different radial layouts. Fold depth increases along the soft rays.
    let veil = species == 9 || species == 13 || species == 14
    let rays: Float = species == 7 ? 11 : (species == 9 ? 30:(veil ? 28:18))
    let tailSides: [Float] = species == 9 ? [-1,1] : [0]
    for side in tailSides {
        let divisions = species == 9 ? (low ? 20:60) : (low ? (veil ? 24:16):(veil ? 56:36))
        let radial = veil ? (low ? 5:14) : (low ? 4:9)
        fb.surface(divisions,radial) { u,v in
            let t = u*2-1
            let a = abs(t)
            let roundness = sqrt(max(0,1-t*t))
            let fork = model.tail.y
            let sweep = species == 5 || species == 7 || species == 10 ? 1-a : 1-a*a
            let inset = fork > 0 ? fork*sweep : -fork*(1-roundness)
            let scallop = 1-cos(tau*rays*u)
            var tipX = -500 + inset + 1.7*scallop
            var tipY = model.tail.x*t + model.tail.z
            var tipZ: Float = 1.6*sin(tau*rays*u) + 6*t*t
            if species == 9 {
                let outline: [V2] = [V2(-269,-183),V2(-401,-211),V2(-500,-180),V2(-448,-131),V2(-342,-86),V2(-291,-20),V2(-327,42),V2(-410,123),V2(-418,160),V2(-316,180),V2(-189,123)]
                let tip = edgePoint(outline,u)
                tipX = max(-500,tip.x+4.6*scallop)
                tipY = tip.y
                tipZ = side*(108 - 66*t + 22*sin(tau*u*4))
            } else if species == 14 {
                let theta = t*1.27
                tipX = -500 + 310*(1-cos(theta)) + 8*scallop + 7*(1-cos(8*tau*u))
                tipY = model.tail.x*sin(theta) + 6*cos(9*tau*u)
                tipZ = 29*sin(6*tau*u) + 10*cos(16*tau*u)
            } else if species == 13 {
                tipX += 3*(1-cos(10*tau*u))
                tipY += 5*cos(11*tau*u)
                tipZ = 14*sin(5*tau*u) + 7*cos(12*tau*u)
            }
            let st = model.stations[0]
            let root = st.y + (st.x-st.y)*u
            let flare: Float = fork < 0 ? 11:-11
            let x = (peduncle+16)*(1-v) + tipX*v
            let y = root*(1-v) + tipY*v + flare*sin(v*Float.pi)*t
            let z = v*tipZ + side*4
            return Vertex(p:V3(x,y,z),n:.zero,uv:V2(u,v),data:V4(10,side,rays,veil ? 2:0))
        }
    }
    if species == 10 {
        // The tiny adipose fin is separated from the main dorsal fin.
        fb.surface(6,2) { u,v in
            let x = -176-u*49
            let y = model.section(x).x-7 + v*33*sin(u*Float.pi)
            return Vertex(p:V3(x,y,0),n:.zero,uv:V2(u,v),data:V4(11,0,2,0))
        }
    }

    for s: Float in [-1,1] {
        var controls = s>0 ? model.dorsal : model.anal
        if s > 0 && species == 4 {
            // The Moorish idol's pennant doubles back over the body. Model
            // the extension separately to avoid intersecting the fin rays.
            controls = [controls[0], controls[1], V2(54,364)] + Array(controls[11...])
            let front = Array(model.dorsal[1...6])
            let back = [V2(-44,330),V2(4,408),V2(-29,452),V2(-115,500),V2(-252,536),V2(-400,540)]
            fb.surface(low ? 3:6,low ? 12:26) { u,v in
                let p = simd_mix(edgePoint(front,v),edgePoint(back,v),V2(repeating:u))
                return Vertex(p:V3(p.x,p.y,10*v*sin(tau*v)),n:.zero,uv:V2(u,v),data:V4(11,0,5,1))
            }
        }
        let end = s>0 ? model.dorsalEnd : model.analEnd
        let count: Float = s>0 ? 24:18
        let billow = veil || species == 11
        fb.surface(low ? 22:48,low ? 4:10,facing:-s) { u,v in
            var tip = edgePoint(controls,u)
            tip.y += s*(1.3+2.5*(1-u))*cos(tau*count*u)
            let x = controls[0].x + (end-controls[0].x)*u
            let st = model.section(x)
            let y = (s>0 ? st.x : st.y) - s*14
            let p = simd_mix(V2(x,y),tip,V2(repeating:v))
            let fold: Float = billow ? 15:4.2
            let z = (1.05*sin(tau*count*u) + fold*sin((billow ? 5:1.5)*tau*u))*v
            return Vertex(p:V3(p.x,p.y,z),n:.zero,uv:V2(u,v),data:V4(s>0 ? 11:12,0,count,billow ? 2:0))
        }
    }

    for side: Float in [-1,1] {
        // The pectorals are broad, cambered fans with the leading ray angled
        // slightly upwards, and independent of the pelvic streamers below.
        let anchorX: Float = [178,178,126,178,126,178,178,178,248,274,229,175,174,259,268,250][species]
        let anchorY: Float = [ -29,-29,-29,-29,-55,-29,-29,-29,-47,-56,-21,-38,-44,-20,-26,-16][species]
        let width: Float = [91,69,69,69,69,69,69,69,65,82,42,64,75,49,58,39][species]
        let length: Float = [176,213,213,213,213,213,213,258,176,215,157,231,216,119,135,143][species]
        fb.surface(low ? 10:22,low ? 4:8,facing:side) { u,v in
            let a = u*2-1
            let x = anchorX + 9*a - length*v*(0.34+0.66*sqrt(max(0,1-a*a))-0.18*a)
            let sweep: Float = species==8 || species==9 ? 54:16
            let y = anchorY - a*(21+v*(width-21)) - sweep*v*v
            let z = model.flank(anchorX + 9*a,anchorY-21*a) - 5 + v*(44+2.0*sin(tau*11*u))+24*sin(v*Float.pi)
            return Vertex(p:V3(x,y,side*z),n:.zero,uv:V2(u,v),data:V4(13,side,11,0))
        }
        if species == 8 {
            // A pair of tapering barbels follows the downturned corners.
            fb.surface(low ? 6:14,low ? 4:7,wrapV:true) { u,v in
                let x = 450 - 86*u*u
                let y = -46 - 90*u
                let z = side*(40+28*u)
                let r = 6*(1-u) + 0.5
                let n = simd_normalize(V3(cos(tau*v),-1.9*u*cos(tau*v),sin(tau*v)))
                return Vertex(p:V3(x,y,z)+r*n,n:n,uv:V2(v,u),data:V4(4,side,0,0))
            }
        }
        if species==11 || species==12 || species==14 {
            // Long paired sensory threads on the angelfish. Discus and
            // bettas have shorter blades, tapering all the way to a filament.
            let base: Float = species == 14 ? 288:185
            let breadth: Float = species == 11 ? 15:28
            let height: Float = species == 11 ? 441 : (species == 14 ? 182:144)
            let span: Float = species == 11 ? 195:(species == 14 ? 205:129)
            let st = model.section(base)
            fb.surface(low ? 3:7,low ? 9:22,facing:side) { u,v in
                let width = breadth*(1.0 - v)*(1.0 - 0.74*sin(Float.pi*v)) + 1.3
                let x = base - span*pow(v,1.6) + (2*u-1)*width
                let y = st.y + 28 - height*v
                let z = side*(0.38*st.z + 48*v + 27*sin(v*3.7))
                return Vertex(p:V3(x,y,z),n:.zero,uv:V2(u,v),data:V4(14,side,3,3))
            }
            continue
        }
        let span: Float = species == 7 ? 260 : (species == 3 ? 219:147)
        let reach: Float = species == 7 ? 138 : (species == 3 || species == 4 ? 104:(species>=8 ? 49:69))
        let pelvicX: Float = [8,10,15].contains(species) ? 76:anchorX
        let origin = model.section(pelvicX)
        fb.surface(low ? 6:12,low ? 3:6,facing:side) { u,v in
            let x = pelvicX + 18 - 37*u - span*v*(1-u*0.56)
            let y = origin.y + 30 - v*(reach*(1-u) + 32 + 29*sin(Float.pi*u))
            let z = (origin.z*0.38 + v*28)*side
            return Vertex(p:V3(x,y,z),n:.zero,uv:V2(u,v),data:V4(14,side,6,0))
        }
    }
    return fb.mesh
}
