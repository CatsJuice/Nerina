import {Vector3,Vector4,Matrix4} from '../vendor/three.module.min.js'

export const shell = new Vector4(5.685,-2.65,11.37*9/16-2.65,2.085)
const rad=Math.PI/180
export function camera(s,width,height,immersive=false,editing=false) {
    const aim=new Vector3(0,1.0828125,0)
    const yaw=s.yaw*rad, pitch=s.pitch*rad
    const eye=new Vector3(Math.sin(yaw)*Math.cos(pitch), Math.sin(pitch), Math.cos(yaw)*Math.cos(pitch)).multiplyScalar(24).add(aim)
    const view=new Matrix4().lookAt(eye,aim,new Vector3(0,1,0)).setPosition(eye).invert()
    const lo=new Vector3(Infinity,Infinity,0),hi=new Vector3(-Infinity,-Infinity,0)
    for(const x of [-5.76,5.76]) for(const z of [-2.155,2.155]) for(const y of [-2.86,shell.z,s.lamps.length?5.19:shell.z]){
        const v=new Vector3(x,y,z).applyMatrix4(view)
        v.divideScalar(-v.z)
        lo.min(v)
        hi.max(v)
    }
    // Reserve space for the floating scene switcher in the regular viewer.
    const aspect=width/height
    const margin=immersive?0:Math.min(.235,(height<570&&width>height?58:98)/height)
    const bottomSheet=editing&&width<=760&&height>width
    const dx=editing&&!bottomSheet?Math.min(.49,(338+width*.027)/width):0
    const dy=bottomSheet?Math.min(.55,566/height):0
    const f=s.zoom*Math.min((dy?1.68*(1-dy):1.78-2*margin)/(hi.y-lo.y),aspect*1.85*(1-dx)/(hi.x-lo.x))
    const shiftX=(lo.x+hi.x)*.5*f/aspect+dx
    const shiftY=(lo.y+hi.y)*.5*f-(dy?dy-.072:immersive?0:Math.min(.072,39/height))
    const projection=new Matrix4().set(f/aspect,0,shiftX,0, 0,f,shiftY,0, 0,0,-60.2/59.8,-24/59.8, 0,0,-1,0)
    const vp=projection.multiply(view)
    const sun=new Vector3(Math.tan(s.sunAngle*rad),1,.37).normalize()
    return {vp,inv:vp.clone().invert(),eye:new Vector4(...eye,shiftX),sun:new Vector4(...sun,shiftY),
        studio:new Vector4(s.lamps.length,s.sunPower,f,aspect)}
}
