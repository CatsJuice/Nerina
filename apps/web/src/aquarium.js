import * as T from '../vendor/three.module.min.js'
import {camera,shell} from './camera.js'
import {School} from './school.js'
import * as M from './materials.js'

const rad=Math.PI/180
const v4=(...v)=>new T.Vector4(...v)
const palettes=[
    [[.091,.37,.364],[.001,.011,.016],[1.28,1.21,1.02]],
    [[.054,.37,.81],[.002,.018,.079],[.79,1.15,1.34]],
    [[1.15,.62,.31],[.023,.067,.094],[1.88,.91,.48]],
    [[.095,.18,.54],[.006,.008,.046],[.42,.59,1.49]]
]
const rooms=['Rain','Amber','Garden']

// Read the stream written by tools/Export.swift. Keep half precision on the GPU.
async function unpack(name,count) {
    const response=await fetch('./assets/'+name+'.pack')
    if(!response.ok) throw Error('模型加载失败 '+response.status)
    const bytes=await new Response(response.body.pipeThrough(new DecompressionStream('gzip'))).arrayBuffer()
    let byte=0
    const models=[]
    for(let i=0;i<count;i++){
        const [nv,ni]=new Uint32Array(bytes,byte,2)
        byte+=8
        const mesh=new T.BufferGeometry()
        for(const [key,n] of [['position',3],['normal',3],['uv',2],['data',4]]){
            const values=new Uint16Array(nv*n)
            for(let k=0;k<n;k++){
                const input=new Uint16Array(bytes,byte,nv)
                for(let v=0;v<nv;v++) values[v*n+k]=input[v]
                byte+=2*nv
            }
            mesh.setAttribute(key,new T.Float16BufferAttribute(values,n))
        }
        const indices=new Uint32Array(bytes,byte,ni)
        for(let j=1;j<ni;j++) indices[j]+=indices[j-1]
        mesh.setIndex(new T.BufferAttribute(indices.slice(),1))
        byte+=4*ni
        models.push(mesh)
    }
    return {models,heights:new Float32Array(bytes,byte).slice()}
}

function ground(cells) {
    return (x,z)=>{
        x=T.MathUtils.clamp(x*4+26,0,51.99)
        z=T.MathUtils.clamp(z*4+10,0,23.99)
        const i=Math.floor(x)+Math.floor(z)*53
        x%=1
        return T.MathUtils.lerp(T.MathUtils.lerp(cells[i],cells[i+1],x),
            T.MathUtils.lerp(cells[i+53],cells[i+54],x),z%1)
    }
}

function spotlight(lamp) {
    if(!lamp) return {source:v4(0,0,0,0),direction:v4(),color:v4()}
    const {x,y,z,targetX,targetZ,enabled,power,angle,rgb}=lamp
    const axis=new T.Vector3(targetX-x,-1.4-y,targetZ-z).normalize()
    return {source:v4(x,y,z,enabled?power:0),direction:v4(...axis,Math.cos(angle*rad)),
        color:v4(...rgb,Math.cos(angle*rad*.44))}
}

export class Aquarium {
    constructor(canvas) {
        const gl=canvas.getContext('webgl2',{alpha:false,antialias:false,powerPreference:'low-power'})
        if(!gl || !window.DecompressionStream) throw Error('需要支持 WebGL 2 和流式解压的浏览器')
        this.canvas=canvas
        const renderer=this.renderer=new T.WebGLRenderer({canvas,context:gl})
        renderer.debug.onShaderError=(ctx,program,vs,fs)=>{
            const error=[ctx.getProgramInfoLog(program),ctx.getShaderInfoLog(vs),ctx.getShaderInfoLog(fs)].join('\n')
            console.error(error)
            throw Error('图形程序编译失败')
        }
        this.target=new T.WebGLRenderTarget(2,2,{
            type:gl.getExtension('EXT_color_buffer_float')?T.HalfFloatType:T.UnsignedByteType,
            depthTexture:new T.DepthTexture(2,2,T.UnsignedIntType)
        })
        this.world=new T.Scene()
        this.post=new T.Scene()
        this.camera=new T.Camera()
        this.time=0
        this.water=0
        this.live=false
        this.ticket=0
        this.adaptation=1
        this.rooms=new Map()
        this.u={c:{value:{}},photo:{value:null},spots:{value:[]}}
        const plane=new T.PlaneGeometry(2,2)
        const sky=this.add(this.world,new T.Mesh(plane,this.material(M.screenVertex,M.skyFragment,{depthTest:false,depthWrite:false})))
        sky.renderOrder=-10
        const finish=this.material(M.screenVertex,M.finishFragment,{uniforms:{
            ...this.u,targetColor:{value:this.target.texture},targetDepth:{value:this.target.depthTexture}
        },depthTest:false,depthWrite:false})
        this.add(this.post,new T.Mesh(plane,finish))
        const surface=(defines={},fish=false)=>this.material(M.vertexShader(fish),M.fragmentShader(fish),{
            defines,transparent:fish,forceSinglePass:true,side:T.DoubleSide
        })
        this.reefMaterial=surface()
        this.fixtureMaterial=surface({HARDWARE:1})
        this.fishMaterial=surface({SWIM:1},true)
        const dust=new T.BufferGeometry()
        dust.setAttribute('position',new T.BufferAttribute(new Float32Array(1400*3),3))
        this.dust=this.add(this.world,new T.Points(dust,this.material(M.particleVertex,M.particleFragment,{
            transparent:true,depthWrite:false,blending:T.AdditiveBlending
        })))
        this.dust.renderOrder=5
    }

    material(vertexShader,fragmentShader,options) {
        return new T.ShaderMaterial({uniforms:this.u,vertexShader,fragmentShader,...options})
    }
    add(scene,obj){
        obj.frustumCulled=false
        // We supply bounds and matrices ourselves, no CPU scan of the half-floats.
        obj.boundingSphere=new T.Sphere(new T.Vector3(),10)
        scene.add(obj)
        return obj
    }

    async loadFish(){
        const {models}=await unpack('fish',16)
        this.fish=models.map(geo=>{
            for(const attr of ['params','motion','gait']){
                geo.setAttribute(attr,new T.InstancedBufferAttribute(new Float32Array(16*4),4).setUsage(T.DynamicDrawUsage))
            }
            const obj=this.add(this.world,new T.InstancedMesh(geo,this.fishMaterial,16))
            obj.instanceMatrix.setUsage(T.DynamicDrawUsage)
            obj.count=0
            return obj
        })
    }

    async photo(id){
        if(!this.rooms.has(id)){
            const promise=new T.TextureLoader().loadAsync('./assets/'+rooms[id]+'.webp').then(tex=>{
                tex.flipY=false
                tex.colorSpace=T.SRGBColorSpace
                tex.needsUpdate=true
                return tex
            }).catch(err=>{this.rooms.delete(id);throw err})
            this.rooms.set(id,promise)
        }
        return this.rooms.get(id)
    }
    async load(index,s){
        const ticket=++this.ticket
        if(!this.fishPromise)this.fishPromise=this.loadFish().catch(e=>{this.fishPromise=null;throw e})
        const [{models,heights},tex]=await Promise.all([unpack('tank-'+index,2),this.photo(s.backdrop),this.fishPromise])
        if(ticket!==this.ticket) return false
        for(const item of this.sceneItems||[]){
            this.world.remove(item)
            item.geometry.dispose()
        }
        this.sceneItems=models.map((geo,i)=>this.add(this.world,new T.Mesh(geo,i?this.fixtureMaterial:this.reefMaterial)))
        this.school=new School()
        this.school.floorMap=ground(heights)
        this.u.photo.value=tex
        this.live=true
        return true
    }
    render(s,dt,immersive,editing) {
        if(!this.live)return
        const width=this.canvas.clientWidth,height=this.canvas.clientHeight
        if(!width||!height)return
        const ratio=Math.min(devicePixelRatio,[1152,1920,2688,3840][s.quality]/Math.max(width,height))*this.adaptation
        const w=Math.max(2,Math.round(width*ratio)),h=Math.max(2,Math.round(height*ratio))
        if(w!==this.canvas.width||h!==this.canvas.height){
            this.renderer.setSize(w,h,false)
            this.target.setSize(w,h)
        }
        if(s.paused)dt=0
        this.time+=dt
        this.water+=dt*s.current
        const [shallow,deep,key]=palettes[s.palette]
        const view=camera(s,width,height,immersive,editing)
        this.u.c.value={...view,shell,shallow:v4(...shallow),deep:v4(...deep),key:v4(...key).multiplyScalar(s.sunPower),
            tank:v4(s.level,s.glass,s.backdrop,s.layout),water:v4(this.water,s.current,s.clarity,s.caustics),
            features:v4(s.rays,0,s.quality,s.brightness*(s.palette===3?.58:1)),
            viewport:v4(w,h,Math.floor(s.particles*600),Math.floor(s.bubbles*64)),
            environment:v4(s.roomLight,s.roomBlur,s.roomMotion,this.time)}
        this.u.spots.value=Array.from({length:6},(_,i)=>spotlight(s.lamps[i]))
        this.dust.geometry.setDrawRange(0,Math.floor(s.particles*600)+Math.floor(s.bubbles*64))
        for(const obj of this.fish)obj.count=0
        for(const f of this.school.update(s,dt)){
            const obj=this.fish[f.kind],i=obj.count++
            obj.instanceMatrix.array.set(f.matrix,16*i)
            for(const k of ['params','motion','gait']) obj.geometry.attributes[k].array.set(f[k],4*i)
        }
        for(const obj of this.fish){
            obj.visible=obj.count>0
            if(!obj.visible)continue
            obj.instanceMatrix.needsUpdate=true
            for(const k of ['params','motion','gait'])obj.geometry.attributes[k].needsUpdate=true
        }
        this.renderer.setRenderTarget(this.target)
        this.renderer.render(this.world,this.camera)
        this.renderer.setRenderTarget(null)
        this.renderer.render(this.post,this.camera)
    }
}
