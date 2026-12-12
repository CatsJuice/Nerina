import MetalKit
import simd

struct RenderError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

private func view(_ eye: V3, _ center: V3) -> simd_float4x4 {
    let z = normalize(eye-center)
    let x = normalize(cross(abs(z.y) > 0.96 ? V3(0,0,-1) : V3(0,1,0),z))
    let y = cross(z,x)
    return simd_float4x4(rows:[V4(x,-dot(x,eye)),V4(y,-dot(y,eye)),V4(z,-dot(z,eye)),V4(0,0,0,1)])
}
private struct Spot {
    var matrix:simd_float4x4
    var source:V4
    var direction:V4
    var color:V4
    init(_ lamp:Lamp) {
        let p=V3(Float(lamp.x),Float(lamp.y),Float(lamp.z))
        let target=V3(Float(lamp.targetX),-1.4,Float(lamp.targetZ))
        let angle=Float(lamp.angle)*Float.pi/180
        let f=1/tan(angle)
        let projection=simd_float4x4(rows:[V4(f,0,0,0),V4(0,f,0,0),V4(0,0,-15/14.65,-5.25/14.65),V4(0,0,-1,0)])
        matrix=projection * view(p,target)
        source=V4(p,lamp.enabled ? Float(lamp.power) : 0)
        direction=V4(normalize(target-p),cos(angle))
        color=V4(Float(lamp.rgb[0]),Float(lamp.rgb[1]),Float(lamp.rgb[2]),cos(angle*0.44))
    }
}
private struct Camera {
    var vp, lightVP, inv: simd_float4x4
    var eye, sun, shallow, deep, key, water, features, viewport: V4
    var tank, studio: V4
    var mirror = V4.zero
    var environment = V4.zero
    var shell = Tank.shell
    init(_ s: Settings, _ time: Float, _ w: Int,_ h: Int) {
        let az = Float(s.yaw)*Float.pi/180, el = Float(s.pitch)*Float.pi/180
        let aim = V3(0,Float(0.48 + Tank.lift/2),0)
        let location = aim + V3(sin(az)*cos(el),sin(el),cos(az)*cos(el))*24
        let aspect = Float(w)/Float(h)
        // Frame the actual tank and fixture. The off-axis projection keeps the
        // plinth and the support rail equally clear of the screen edges at zoom 1.
        let look=view(location,aim)
        var lo=V2(repeating:.greatestFiniteMagnitude), hi = -lo
        let levels:[Float] = s.lamps.isEmpty ? [-2.86, Float(Tank.top)] : [-2.86, Float(Tank.top), Float(Tank.rail+0.06)]
        for x:Float in [-1,1] {
            for z:Float in [-1,1] {
                for y in levels {
                    let v=look*V4(x*5.76,y,z*2.155,1)
                    let projected = V2(v.x,v.y) / -v.z
                    lo=simd_min(lo,projected); hi=simd_max(hi,projected)
                }
            }
        }
        let extent=hi-lo
        let f=Float(s.zoom)*min(1.78/extent.y,aspect*1.82/extent.x)
        let centerShift=(lo+hi)*V2(f/aspect,f)*0.5
        let projection=simd_float4x4(rows:[V4(f/aspect,0,centerShift.x,0),V4(0,f,centerShift.y,0),V4(0,0,-60/59.8,-12/59.8),V4(0,0,-1,0)])
        vp=projection*look
        inv = vp.inverse
        let L = normalize(V3(tan(Float(s.sunAngle)*Float.pi/180),1,0.37))
        let center=V3(0,-1,-1)
        let ortho = simd_float4x4(rows:[V4(1/8.7,0,0,0),V4(0,1/8.7,0,0),V4(0,0,-1/30,0),V4(0,0,0,1)])
        lightVP = ortho * view(center+L*15,center)
        eye = V4(location,centerShift.x); sun = V4(L,centerShift.y)
        let palettes:[(V4,V4,V4)] = [
            (V4(0.091,0.37,0.364,1), V4(0.001,0.011,0.016,1), V4(1.28,1.21,1.02,1)),
            (V4(0.054,0.37,0.81,1), V4(0.002,0.018,0.079,1), V4(0.79,1.15,1.34,1)),
            (V4(1.15,0.62,0.31,1), V4(0.023,0.067,0.094,1), V4(1.88,0.91,0.48,1)),
            (V4(0.095,0.18,0.54,1), V4(0.006,0.008,0.046,1), V4(0.42,0.59,1.49,1))
        ]
        (shallow,deep,key) = palettes[s.palette]
        key *= Float(s.sunPower)
        tank = V4(Float(s.level),Float(s.glass),Float(s.backdrop),Float(s.layout))
        studio = V4(Float(s.lamps.count),Float(s.sunPower),f,aspect)
        water = V4(time, Float(s.current),Float(s.clarity),Float(s.caustics))
        features = V4(Float(s.rays),s.shadows ? 1:0,Float(s.quality),Float(s.brightness)*(s.palette == 3 ? 0.58 : 1))
        viewport = V4(Float(w),Float(h),Float(Int(s.particles*600)),Float(Int(s.bubbles*64)))
    }
}

private struct Geometry {
    let vertices, indices: MTLBuffer
    let body, fins: Int
    init(_ mesh: Mesh,_ gpu: MTLDevice, split: Bool = false) {
        let m=mesh.vertices
        vertices = gpu.makeBuffer(bytes:m,length:m.count*MemoryLayout<Vertex>.stride)!
        var sorted = mesh.indices
        if split {
            var opaque = [UInt32](), translucent = [UInt32]()
            for i in stride(from:0,to:sorted.count,by:3) {
                if m[Int(sorted[i])].data.x >= 10 {
                    translucent.append(contentsOf:sorted[i...i+2])
                } else { opaque.append(contentsOf:sorted[i...i+2]) }
            }
            sorted=opaque+translucent
            body=opaque.count; fins=translucent.count
        } else { body=sorted.count; fins=0 }
        indices = gpu.makeBuffer(bytes:sorted,length:sorted.count*4)!
    }
    func draw(_ e: MTLRenderCommandEncoder,_ transforms:[FishTransform], transparent:Bool=false, shadow:Bool=false) {
        guard !transforms.isEmpty else { return }
        let count = shadow ? body+fins : (transparent ? fins : body)
        if count == 0 { return }
        e.setVertexBuffer(vertices,offset:0,index:0)
        e.setVertexBytes(transforms,length:MemoryLayout<FishTransform>.stride*transforms.count,index:2)
        e.drawIndexedPrimitives(type:.triangle,indexCount:count,indexType:.uint32,indexBuffer:indices,
                                indexBufferOffset:transparent ? 4*body:0,instanceCount:transforms.count)
    }
}

private func surface(_ gpu:MTLDevice,_ w:Int,_ h:Int,_ format: MTLPixelFormat) -> MTLTexture {
    let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:format,width:w,height:h,mipmapped:format == .r16Float)
    d.storageMode = .private
    d.usage = [.renderTarget,.shaderRead]
    return gpu.makeTexture(descriptor:d)!
}
final class FrameTargets {
    let color, depth: MTLTexture
    init(_ gpu:MTLDevice,_ w:Int,_ h:Int) {
        color=surface(gpu,w,h,.rg11b10Float)
        depth=surface(gpu,w,h,.depth32Float)
    }
}
private struct GardenKey: Equatable {
    let extras:[Decoration]
    let seed, layout:Int
    let rocks,corals,grass:Float
    init(_ s:Settings) {
        seed=s.seed; layout=s.layout; extras=s.extras
        rocks=Float(s.rocks);corals=Float(s.corals);grass=Float(s.grass)
    }
    func mesh() -> Mesh {
        makeReef(seed:seed,rocks:rocks,corals:corals,grass:grass,layout:layout,extras:extras)
    }
}
final class Renderer {
    let gpu: MTLDevice
    private let queue: MTLCommandQueue
    private let wavePS,shadowPS,scenePS,finPS,skyPS,particlePS,finishPS: MTLRenderPipelineState
    private let depthOn,depthRead,depthOff: MTLDepthStencilState
    private let wave,shadow: MTLTexture
    private let rooms:[MTLTexture]
    private var roomTime:Double = 0
    private let grid: MTLBuffer
    private let models: [Geometry]
    private var fixture:Geometry
    private var lamps:[Lamp]
    private var spots:[Spot]
    private var reef: Geometry
    private var garden: GardenKey
    private let school = School()
    private let still = [FishTransform(model:matrix_identity_float4x4,params:V4(-1,0,0,0),motion:.zero,gait:.zero)]
    private let hardware = [FishTransform(model:matrix_identity_float4x4,params:V4(-2,0,0,0),motion:.zero,gait:.zero)]
    private var groups: [[FishTransform]] = []
    private var time:Float = 0
    private var mapsNeeded = true
    var triangleCount:Int {
        var total = (reef.body+reef.fins)/3
        for i in groups.indices { total += (models[i].body+models[i].fins)/3*groups[i].count }
        return total
    }
    init(_ s:Settings) throws {
        guard let device = MTLCreateSystemDefaultDevice(), let commandQueue=device.makeCommandQueue() else {
            throw RenderError(message:"无法连接 Metal 图形设备。")
        }
        gpu=device; queue=commandQueue
        let loader=MTKTextureLoader(device:device)
        rooms=try ["Rain","Amber","Garden"].map { name in
            let url=Bundle.main.url(forResource:name,withExtension:"png") ?? URL(fileURLWithPath:"../../shared/Rooms/"+name+".png")
            return try loader.newTexture(URL:url,options:[.SRGB:true, .generateMipmaps:true, .textureUsage:MTLTextureUsage.shaderRead.rawValue, .textureStorageMode:MTLStorageMode.private.rawValue])
        }
        let src = try ["Common","Fish","Reef","Room","Ocean"].map { name -> String in
            let url = Bundle.main.url(forResource:name,withExtension:"metal") ?? URL(fileURLWithPath:"Shaders/"+name+".metal")
            return try String(contentsOf:url, encoding:.utf8)
        }.joined(separator:"\n")
        let library=try device.makeLibrary(source:src,options:nil)
        func pipeline(_ vs:String,_ fs:String?,_ format:MTLPixelFormat,_ depth:Bool=false,_ blend:Int=0) throws -> MTLRenderPipelineState {
            let p = MTLRenderPipelineDescriptor()
            p.vertexFunction=library.makeFunction(name:vs)
            if let f=fs { p.fragmentFunction=library.makeFunction(name:f) }
            let a=p.colorAttachments[0]!
            a.pixelFormat=format
            if depth { p.depthAttachmentPixelFormat = .depth32Float }
            if blend != 0 {
                a.isBlendingEnabled=true
                a.sourceRGBBlendFactor = blend==1 ? .one:.sourceAlpha
                a.destinationRGBBlendFactor = blend==1 ? .one:.oneMinusSourceAlpha
                a.sourceAlphaBlendFactor = .one; a.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            return try device.makeRenderPipelineState(descriptor:p)
        }
        wavePS = try pipeline("waveVS","waveFS",.r16Float,false,1)
        shadowPS = try pipeline("shadowVS",nil,.invalid,true)
        skyPS = try pipeline("fullscreen","skyFS",.rg11b10Float,true)
        scenePS = try pipeline("sceneVS","sceneFS",.rg11b10Float,true)
        finPS = try pipeline("sceneVS","sceneFS",.rg11b10Float,true,2)
        particlePS = try pipeline("particleVS","particleFS",.rg11b10Float,true,2)
        finishPS = try pipeline("fullscreen","finishFS",.bgra8Unorm)
        func depth(_ writes:Bool,_ compare:MTLCompareFunction) -> MTLDepthStencilState {
            let d=MTLDepthStencilDescriptor()
            d.depthCompareFunction=compare; d.isDepthWriteEnabled=writes
            return device.makeDepthStencilState(descriptor:d)!
        }
        depthOn=depth(true,.lessEqual); depthRead=depth(false,.lessEqual); depthOff=depth(false,.always)
        wave=surface(device,512,512,.r16Float)
        shadow=surface(device,2304,1536,.depth32Float)
        var ids=[UInt16]()
        for y in 0..<192 {
            for x in 0..<192 {
                let i=UInt16(y*193+x)
                ids.append(contentsOf:[i,i+1,i+193,i+193,i+1,i+194])
            }
        }
        grid=device.makeBuffer(bytes:ids,length:ids.count*2)!
        models=(0..<32).map { Geometry(makeFish($0%16,low:$0>=16),device,split:true) }
        lamps=s.lamps
        spots=lamps.map { Spot($0) } + [Spot(Lamp())]
        fixture=Geometry(makeFixture(lamps),device)
        garden=GardenKey(s)
        let mesh = garden.mesh()
        reef=Geometry(mesh,device)
        school.floorMap=ReefFloor(mesh)
        prepare(s,0)
    }

    func prepare(_ s: Settings,_ dt:Float) {
        if s.lamps != lamps {
            lamps = s.lamps
            spots = lamps.map { Spot($0) } + [Spot(Lamp())]
            fixture=Geometry(makeFixture(lamps),gpu)
        }
        let key=GardenKey(s)
        if garden != key {
            let mesh = key.mesh()
            reef=Geometry(mesh,gpu)
            school.floorMap=ReefFloor(mesh)
            garden=key
        }
        time += dt * Float(s.current)
        roomTime += Double(dt)
        groups=school.update(s,dt:dt)
        mapsNeeded=true
    }
    func encode(_ s:Settings, _ buffers:FrameTargets, _ output:MTLTexture) -> MTLCommandBuffer {
        let cmd=queue.makeCommandBuffer()!
        var cam=Camera(s,time,buffers.color.width,buffers.color.height)
        cam.environment=V4(Float(s.roomLight),Float(s.roomBlur),Float(s.roomMotion),Float(roomTime))
        let room=rooms[s.backdrop]
        func pass(_ name:String,_ color:MTLTexture?,_ z:MTLTexture?) -> MTLRenderCommandEncoder {
            let d=MTLRenderPassDescriptor()
            if let target=color {
                let a=d.colorAttachments[0]!
                a.texture=target; a.loadAction = .clear; a.storeAction = .store
                a.clearColor=MTLClearColorMake(0,0,0,1)
            }
            if let depth=z {
                d.depthAttachment.texture=depth; d.depthAttachment.loadAction = .clear
                d.depthAttachment.storeAction = .store; d.depthAttachment.clearDepth=1
            }
            let e=cmd.makeRenderCommandEncoder(descriptor:d)!
            e.label=name
            e.setVertexBytes(&cam,length:MemoryLayout<Camera>.stride,index:1)
            e.setFragmentBytes(&cam,length:MemoryLayout<Camera>.stride,index:1)
            e.setFragmentBytes(spots,length:MemoryLayout<Spot>.stride*spots.count,index:3)
            return e
        }
        if mapsNeeded {
            let w=pass("Surface refraction",wave,nil)
            w.setRenderPipelineState(wavePS)
            w.drawIndexedPrimitives(type:.triangle,indexCount:grid.length/2,indexType:.uint16,indexBuffer:grid,indexBufferOffset:0)
            w.endEncoding()
            if s.rays > 0 {
                let filter=cmd.makeBlitCommandEncoder()!
                filter.generateMipmaps(for:wave)
                filter.endEncoding()
            }
            if s.shadows && !lamps.isEmpty {
                let z=pass("Sun occlusion",nil,shadow)
                z.setRenderPipelineState(shadowPS)
                z.setDepthStencilState(depthOn)
                z.setDepthBias(1.5,slopeScale:1.2,clamp:0.001)
                for slot in lamps.indices where spots[slot].source.w > 0 {
                    cam.lightVP=spots[slot].matrix
                    z.setVertexBytes(&cam,length:MemoryLayout<Camera>.stride,index:1)
                    let x=768*(slot%3), y=768*(slot/3)
                    z.setViewport(MTLViewport(originX:Double(x),originY:Double(y),width:768,height:768,znear:0,zfar:1))
                    z.setScissorRect(MTLScissorRect(x:x,y:y,width:768,height:768))
                    reef.draw(z,still)
                    for i in groups.indices {
                        models[(i%16)+16].draw(z,groups[i],shadow:true)
                    }
                }
                z.endEncoding()
            }
            mapsNeeded=false
        }
        let e=pass("Water column",buffers.color,buffers.depth)
        e.setRenderPipelineState(skyPS)
        e.setDepthStencilState(depthOff)
        e.setFragmentTexture(shadow,index:0)
        e.setFragmentTexture(wave,index:1)
        e.setFragmentTexture(room,index:4)
        e.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3)
        e.setRenderPipelineState(scenePS); e.setDepthStencilState(depthOn)
        for i in groups.indices { models[i].draw(e,groups[i]) }
        reef.draw(e,still)
        fixture.draw(e,hardware)
        e.setRenderPipelineState(finPS)
        for i in groups.indices { models[i].draw(e,groups[i],transparent:true) }
        // Side-panel total internal reflection. Use the existing render pass and
        // depth attachment. Only the volume behind each internal pane is visible.
        if s.quality > 0 && s.glass>0 {
            for sign:Float in [-1,1] where sign*cam.eye.x < 5.58 {
                cam.mirror.x=sign
                e.setVertexBytes(&cam,length:MemoryLayout<Camera>.stride,index:1)
                e.setFragmentBytes(&cam,length:MemoryLayout<Camera>.stride,index:1)
                e.setRenderPipelineState(scenePS)
                for i in groups.indices { models[i%16+16].draw(e,groups[i]) }
                reef.draw(e,still)
                e.setRenderPipelineState(finPS)
                for i in groups.indices { models[i%16+16].draw(e,groups[i],transparent:true) }
            }
            cam.mirror.x=0
            e.setVertexBytes(&cam,length:MemoryLayout<Camera>.stride,index:1)
            e.setFragmentBytes(&cam,length:MemoryLayout<Camera>.stride,index:1)
        }
        if cam.viewport.z+cam.viewport.w > 0 {
            e.setRenderPipelineState(particlePS)
            e.setDepthStencilState(depthRead)
            e.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:6,instanceCount:Int(cam.viewport.z+cam.viewport.w))
        }
        e.endEncoding()
        let final=pass("Optics",output,nil)
        final.setRenderPipelineState(finishPS)
        final.setFragmentTexture(buffers.color,index:0)
        final.setFragmentTexture(buffers.depth,index:1)
        final.setFragmentTexture(wave,index:2)
        final.setFragmentTexture(room,index:4)
        final.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3)
        final.endEncoding()
        return cmd
    }
    func renderPhoto(_ s: Settings, width:Int,height:Int, url:URL, samples:Int = 1, stream: Bool = false, orbit:Bool = false) throws {
        let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:width,height:height,mipmapped:false)
        d.usage = [.renderTarget]; d.storageMode = .shared
        guard let target=gpu.makeTexture(descriptor:d) else { throw RenderError(message:"无法分配图像内存。") }
        let buffers=FrameTargets(gpu,width,height)
        var bytes=Data(count:width*height*4)
        func readback() {
            bytes.withUnsafeMutableBytes { p in
                target.getBytes(p.baseAddress!,bytesPerRow:width*4,from:MTLRegionMake2D(0,0,width,height),mipmapLevel:0)
            }
        }
        var times=[Double](), cpu=[Double]()
        // The optional demo export moves the camera. Desktop views never auto-orbit.
        var frameSettings=s
        for i in 0..<samples {
            if stream && orbit {
                let u=Double(i)/Double(max(1,samples-1))
                let blend=0.5-0.5*cos(Double.pi*u)
                frameSettings.yaw=s.yaw*(1.0-0.85*blend)
                frameSettings.pitch=s.pitch+2.0*sin(Double.pi*u)
            }
            let start=CACurrentMediaTime()
            prepare(frameSettings,i==0 ? 0:1/Float(s.fps))
            let cmd=encode(frameSettings,buffers,target)
            cmd.commit()
            let ms=(CACurrentMediaTime()-start)*1000
            cmd.waitUntilCompleted()
            if let error=cmd.error { throw error }
            if stream {
                readback()
                try FileHandle.standardOutput.write(contentsOf:bytes)
            }
            if i >= min(samples/4,10) {
                times.append(1000*(cmd.gpuEndTime-cmd.gpuStartTime))
                cpu.append(ms)
            }
        }
        if stream { return }
        times.sort(); cpu.sort()
        print("\(gpu.name) · \(width)×\(height) · \(triangleCount) triangles · \(times.count) samples")
        print(String(format:"CPU median %.2f ms, GPU median %.2f ms, p95 %.2f ms",cpu[cpu.count/2],times[times.count/2],times[Int(Double(times.count)*0.95)]))
        readback()
        let provider=CGDataProvider(data:bytes as CFData)!
        let flags=CGBitmapInfo.byteOrder32Little.union(CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedFirst.rawValue))
        let image=CGImage(width:width,height:height,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:width*4,
                          space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:flags,provider:provider,
                          decode:nil,shouldInterpolate:true,intent:.defaultIntent)!
        guard let png=NSBitmapImageRep(cgImage:image).representation(using:.png,properties:[:]) else {
            throw RenderError(message:"无法编码图像。")
        }
        try png.write(to:url,options:.atomic)
    }
}
