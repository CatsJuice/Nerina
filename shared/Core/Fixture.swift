import Foundation
import simd

// The track, swivels, heat sink grooves, lenses, base and visible substrate edges
// are solid geometry. Material codes are local to the fixture shading path.
func makeFixture(_ lights: [Lamp]) -> Mesh {
    var m=Mesh()
    func quad(_ a:V3,_ b:V3,_ c:V3,_ d:V3,_ n:V3,_ data:V4) {
        let start=UInt32(m.vertices.count)
        for p in [a,b,c,d] { m.vertices.append(Vertex(p:p,n:n,uv:.zero,data:data)) }
        m.indices.append(contentsOf:[start,start+1,start+2,start,start+2,start+3])
    }
    func box(_ p:V3,_ half:V3,_ kind:Float=1) {
        for i in 0..<3 {
            var n=V3.zero, a=V3.zero, b=V3.zero
            n[i]=1; a[(i+1)%3]=half[(i+1)%3]; b[(i+2)%3]=half[(i+2)%3]
            for sign:Float in [-1,1] {
                if kind==4 && i==1 && sign>0 { continue }
                let o=p+n*(half[i]*sign)
                quad(o-a-b,o+a-b,o+a+b,o-a+b,n*sign,V4(kind,0,0,0))
            }
        }
    }
    func drum(_ origin:V3,_ axis:V3,_ r:Float,_ h:Float,_ data:V4) {
        let right=normalize(cross(axis,V3(1,0,0))), top=cross(axis,right)
        let base=origin-axis*h*0.5, lid=origin+axis*h*0.5
        let steps=40
        for i in 0..<steps {
            func radial(_ k:Int)->V3 {
                let a=Float(k)*2*Float.pi/Float(steps)
                return right*cos(a)+top*sin(a)
            }
            let a=radial(i)*r,b=radial(i+1)*r
            quad(base+a,base+b,lid+b,lid+a,normalize(a+b),data)
            quad(base,base+b,base+a,base,-axis,data)
            quad(lid,lid+a,lid+b,lid,axis,data)
        }
    }
    box(V3(0,-2.431,0),V3(5.599,0.17,1.999),4)
    box(V3(0,-2.725,0),V3(5.755,0.062,2.155),1)
    box(V3(0,-2.659,0),V3(5.742,0.009,2.142),2)
    box(V3(0,-2.807,0),V3(5.649,0.04,2.049),3)
    if !lights.isEmpty {
        let y=Float(Tank.rail)
        for x:Float in [-4.83,4.83] {
            box(V3(x,Float(Tank.top + 0.60),-2.14),V3(0.04,0.805,0.045))
            box(V3(x,Float(Tank.top - 0.08),-2.089),V3(0.118,0.12,0.11))
            box(V3(x,y,-1.014),V3(0.04,0.042,1.125))
        }
        box(V3(0,y,0.077),V3(5.51,0.052,0.068))
        box(V3(0,y+0.035,0.146),V3(5.48,0.006,0.003),2)
        for lamp in lights {
            let pt=V3(Float(lamp.x),Float(lamp.y),Float(lamp.z))
            let d=normalize(V3(Float(lamp.targetX),-1.4,Float(lamp.targetZ))-pt)
            let hinge=pt-d*0.29
            box(V3(hinge.x,y-0.069,(hinge.z+0.08)*0.5),V3(0.066,0.039,abs(hinge.z-0.08)*0.5+0.089))
            let gap=max(0.03,y-hinge.y)
            drum(hinge+V3(0,gap*0.5,0),V3(0,1,0),0.037,gap,V4(2,0,0,0))
            drum(pt-d*0.16,d,0.219,0.321,V4(1,0,0,0))
            for i in 0..<5 {
                drum(pt-d*(0.134+Float(i)*0.036),d,0.228,0.017,V4(3,0,0,0))
            }
            drum(pt-d*0.041,d,0.221,0.017,V4(2,0,0,0))
            let glow=V3(Float(lamp.rgb[0]),Float(lamp.rgb[1]),Float(lamp.rgb[2]))*(lamp.enabled ? Float(lamp.power) : 0)
            drum(pt+d*0.003,d,0.197,0.007,V4(5,glow.x,glow.y,glow.z))
            // Narrow diffuser lip visible even when looking across from above.
            drum(pt,d,0.22,0.016,V4(6,glow.x,glow.y,glow.z))
        }
    }
    return m
}
