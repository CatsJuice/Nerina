import {fishVertex, fishFragment} from './fish.js'
import {reefVertex, reefFragment} from './reef.js'
import {roomGLSL} from './room.js'
import {opticsGLSL} from './optics.js'

const common = /* glsl */ `
struct Camera {
    mat4 vp,inv;
    vec4 eye,sun,shallow,deep,key,water,features,viewport,tank,studio,environment,shell;
};
struct Spot { vec4 source,direction,color; };
uniform Camera c;
uniform Spot spots[6];
uniform sampler2D photo;
float sat(float x) {return clamp(x,0.,1.);}
float hash21(vec2 p) {
    vec3 q=fract(p.xyx*vec3(.1031,.103,.0973));
    q+=dot(q,q.yzx+33.33);
    return fract((q.x+q.y)*q.z);
}
float noise2(vec2 p){
    vec2 i=floor(p),f=fract(p);
    f=f*f*(3.-2.*f);
    return mix(mix(hash21(i),hash21(i+vec2(1.,0.)),f.x),
               mix(hash21(i+vec2(0.,1.)),hash21(i+1.),f.x),f.y);
}
vec3 castRay(vec2 uv){
    vec4 a=c.inv*vec4(uv*vec2(2.,-2.)+vec2(-1.,1.),1.,1.);
    return normalize(a.xyz/a.w-c.eye.xyz);
}
vec2 projectUV(vec3 p){
    vec4 a=c.vp*vec4(p,1.);
    return a.xy/a.w*vec2(.5,-.5)+.5;
}
vec2 boxInterval(vec3 ro,vec3 rd,vec3 lo,vec3 hi){
    vec3 a=(lo-ro)/(rd+1e-8),b=(hi-ro)/(rd+1e-8);
    vec3 l=min(a,b),r=max(a,b);
    return vec2(max(max(l.x,l.y),l.z),min(min(r.x,r.y),r.z));
}
vec2 casing(vec3 ro,vec3 rd,vec4 s){
    return boxInterval(ro,rd,vec3(-s.x,s.y,-s.w),s.xzw);
}
vec2 column(vec3 ro,vec3 rd){
    return boxInterval(ro,rd,vec3(-5.6,-2.58,-2.),vec3(5.6,c.tank.x,2.));
}
float strip(float x,float w,float soft){return 1.-smoothstep(w,w+soft,abs(x));}
float cone(Spot s,vec3 p) {
    vec3 d=p-s.source.xyz;
    float r=dot(d,d);
    float k=dot(d*inversesqrt(max(.0001,r)),s.direction.xyz);
    return smoothstep(s.direction.w,s.color.w,k)*s.source.w*(13.4/(4.2+r*.73));
}
vec2 warpWave(vec2 p,float t){
    vec2 q=p*6.283185;
    vec2 d=vec2(.032,.016)*sin(dot(q,vec2(2.,1.))+t*.56);
    d+=vec2(-.009,.027)*sin(dot(q,vec2(-1.,3.))-t*.79+1.8);
    d+=vec2(.013,.00975)*sin(dot(q,vec2(4.,3.))+t*.68+1.1);
    d+=vec2(.0034,-.017)*sin(dot(q,vec2(1.,-5.))+t*.93);
    d+=vec2(.008,-.004)*sin(dot(q,vec2(6.,-3.))-t*1.1+2.6);
    d+=vec2(.0042,.007)*sin(dot(q,vec2(3.,5.))-t*1.06+1.1);
    return d;
}
float caustic(vec2 p){
    vec2 a=warpWave(p,c.water.x);
    return .5+.97/(.62+abs(24.*a.x-17.*a.y));
}
`
export const screenVertex = `
varying vec2 screenUV;
void main(){
    screenUV=vec2(uv.x,1.-uv.y);
    gl_Position=vec4(position.xy,1.,1.);
}`
export const skyFragment=common+roomGLSL+`
varying vec2 screenUV;
void main(){
    vec3 rd=castRay(screenUV),ro=c.eye.xyz;
    vec2 hit=column(ro,rd);
    vec3 col;
    if(hit.x<hit.y){
        vec3 p=ro+rd*hit.y;
        float top=sat((p.y+2.45)/(c.tank.x+2.45));
        vec3 radiance=vec3(0.);
        for(int i=0;i<int(c.studio.x);i++)radiance+=spots[i].color.xyz*cone(spots[i],p);
        col=rearGlass(p,ro+hit.x*rd,rd,screenUV,top,radiance);
    } else col=roomRadiance(ro,rd,screenUV);
    gl_FragColor=vec4(col,1.);
}`
export const finishFragment = common+roomGLSL+`
uniform sampler2D targetColor;
uniform highp sampler2D targetDepth;
vec3 readColor(vec2 uv){return texture(targetColor,vec2(uv.x,1.-uv.y)).rgb;}
float readDepth(vec2 uv){return texture(targetDepth,vec2(uv.x,1.-uv.y)).r;}
`+opticsGLSL

const surface=`
varying vec3 world, nWorld, rawP, rawN;
varying vec2 tex, info;
varying vec4 detail;
`
export function vertexShader(fish) {
    return common+surface+(fish ? fishVertex : reefVertex)+`
attribute vec4 data;
#ifdef SWIM
attribute vec4 params,motion,gait;
#endif
void main(){
    vec3 p=position,N=normal;
#ifdef SWIM
    animateFish(p,N,data,uv,params,motion,gait);
    world=(instanceMatrix*vec4(p,1.)).xyz;
    nWorld=mat3(instanceMatrix)*N;
    info=params.xz;
#else
    #ifndef HARDWARE
    p=reefMotion(p,data,uv,c.water.x,c.water.y);
    #endif
    world=p;
    nWorld=N;
    info=vec2(0.);
#endif
    rawP=position;rawN=normal;tex=uv;detail=data;
    gl_Position=c.vp*vec4(world,1.);
}`
}

export function fragmentShader(fish){
    return common+surface+roomGLSL+(fish?fishFragment:reefFragment)+`
void main(){
    vec3 V=normalize(c.eye.xyz-world);
    vec3 N=normalize(nWorld);
    vec3 L=c.sun.xyz;
    float gloss=.1;
    vec4 albedo;
#ifdef HARDWARE
    int kind=int(round(detail.x));
    vec3 col;
    if(kind==4){
        float grain=noise2(vec2(abs(N.x)>.8?world.z:world.x,world.y)*80.);
        float layers=smoothstep(-2.61,-2.27,world.y+.024*sin(5.*world.x)+.04*grain);
        col=pow(max(gravelColor(int(c.tank.w),world),.002),vec3(2.12))*(.07+.69*layers)*(.54+.8*grain);
    }else if(kind>=5){
        col=vec3(.014);
        for(int i=0;i<int(c.studio.x);i++){
            if(distance(world,spots[i].source.xyz)<.275)
                col+=spots[i].source.w*spots[i].color.rgb*(kind==5?3.6:.53);
        }
    }else{
        float rim=pow(1.-sat(dot(N,V)),3.);
        float l=sat(dot(N,normalize(vec3(-.32,.85,.24))));
        float spec=pow(sat(dot(N,normalize(vec3(-.71,.15,1.)))),19.);
        vec3 R=reflect(-V,N);
        float shade=.009+.034*l+.083*spec+.063*rim+.045*strip(R.x+.62,.06,.19)*smoothstep(.0,.57,R.y);
        if(kind==2)shade*=3.;
        if(kind==3)shade*=.37;
        col=(vec3(.67,.72,.81)+.5*roomTint(N))*shade;
    }
    gl_FragColor=vec4(col,1.);
#else
#ifdef SWIM
    if(detail.x>9.5 && dot(N,V)<0.)N=-N;
    albedo=fishSkin(int(info.x+.5),rawP,normalize(rawN),tex,detail,info.y,V,L,N,gloss);
    if(albedo.w<.025)discard;
#else
    albedo=vec4(reefSkin(rawP,tex,detail,V,L,N,gloss),1.);
#endif
    float grazing=pow(1.-sat(dot(N,V)),3.4);
    float focus=sat((c.tank.x-world.y)*1.42)*c.water.w*(caustic(world.xz*.29)-.97)*.28;
    vec3 ambient=mix(vec3(.057,.075,.081),vec3(.29,.36,.395),sat(.5+N.y*.5));
    vec3 base=pow(max(albedo.rgb,vec3(.001)),vec3(2.09));
    vec3 glow=ambient*(.23+.83*c.studio.y)+c.key.rgb*(.46*sat(dot(N,L))+.05);
    vec3 shiny=vec3(0.),reflected=vec3(0.);
    for(int i=0;i<int(c.studio.x);i++){
        Spot b=spots[i];
        float power=cone(b,world);
        if(power<.001)continue;
        vec3 l=normalize(b.source.xyz-world);
        vec3 rad=b.color.rgb*power;
        vec3 incident=rad*(1.+focus);
        glow+=incident*(.097+sat(dot(N,l))*.94)+rad*.068;
        shiny+=incident*pow(sat(dot(normalize(V+l),N)),mix(33.,120.,sat(gloss)))*gloss*.79;
        reflected+=rad;
    }
    vec3 bounceTint=roomTint(N)*(.12+.25*grazing);
#ifdef SWIM
    glow+=(.11+vec3(.91,.95,.95)*(.43*c.studio.y+.16*reflected))*(.37+.92*sat(dot(N,V)));
    vec3 back=normalize(vec3(.38,.83,-.43));
    float rim=pow(sat(dot(N,back)),4.8);
    shiny+=(vec3(.34,.69,.96)*rim*(.15+.26*gloss)+
            (vec3(.23,.51,.71)+base)*.074*pow(sat(dot(N,normalize(V+back))),24.)+base*.14)
            *(.18+.42*reflected+.44*c.studio.y);
    shiny+=bounceTint*grazing*.19+vec3(.4,.74,.9)*.21*grazing*(.09+gloss)*c.studio.y;
#else
    base*=vec3(.77,.91,.98)*(.80+.22*sat((world.y+2.3)*.33+.45));
    shiny+=bounceTint*grazing*.07+vec3(.4,.74,.9)*.10*grazing*(.09+gloss)*c.studio.y;
#endif
    float travel=max(0.,length(world-c.eye.xyz)-column(c.eye.xyz,-V).x);
    vec3 transmission=exp(-travel*vec3(.099,.052,.058)/c.water.z);
    vec3 fog=mix(c.deep.rgb,c.shallow.rgb,sat(.26+.12*world.y))*(.41*c.studio.y+.12*reflected);
    gl_FragColor=vec4(mix(fog,base*(glow+bounceTint)+shiny,transmission),albedo.a);
#endif
}`
}
export const particleVertex=common+`
varying vec2 bubble;
void main(){
    float id=float(gl_VertexID);
    bool air=id>=c.viewport.z;
    vec4 r=vec4(hash21(vec2(id,6.)),hash21(vec2(id,3.)),hash21(vec2(id,4.)),hash21(vec2(id,5.)));
    float t=c.water.x;
    vec3 p;
    if(air){
        float h=fract(r.x+t*.112*(.55+.65*r.z));
        float x=r.w>.52?-3.48:3.92;
        p=vec3(x+(r.y-.5)*(.46+h)+.122*sin(t*2.+r.z*32.+h*12.),-2.26+h*(c.tank.x+2.23),
        (r.z-.5)*1.38+.32+.13*cos(t*2.+r.y*12.));
    }else{
        p=vec3((r.x-.5)*10.25+.35*sin(t*.21+r.y*30.),
        fract(r.y+t*.008*(.55+.8*r.w))*(c.tank.x+2.11)-2.14,(r.z-.5)*3.27+.26*cos(r.x*33.+t*.13));
    }
    gl_Position=c.vp*vec4(p,1.);
    gl_PointSize=max(2.,(air?.009+.026*r.z*r.z:.004+.009*r.w*r.w)*c.viewport.y*c.studio.z/gl_Position.w);
    bubble=vec2(air?1.:0.,.4+.6*r.w);
}`
export const particleFragment=`
varying vec2 bubble;
void main(){
    vec2 p=2.*gl_PointCoord-1.;
    float r=length(p);
    float a=.31*(1.-smoothstep(.08,.9,r));
    if(bubble.x>.5)a=.22*(1.-smoothstep(.04,.2,abs(r-.76)))+.78*(1.-smoothstep(.0,.35,length(p+vec2(.3,.5))));
    gl_FragColor=vec4(.74,.98,1.,a*bubble.y);
}`
