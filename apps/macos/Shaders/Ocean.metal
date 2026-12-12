// One patch of refracting water. Accumulated irradiance comes from overlapping
// triangles in a displaced grid. Folds in the mapping form moving caustic lines.
struct WaveVertex { float4 position [[position]]; float2 origin; };
float2 warpWave(float2 p, float t) {
    float2 q = p*6.283185;
    float2 d = float2(0);
    d += float2(.032,.016)*sin(dot(q,float2(2,1))+t*.56);
    d += float2(-.009,.027)*sin(dot(q,float2(-1,3))-t*.79+1.8);
    d += float2(.013,.00975)*sin(dot(q,float2(4,3))+t*.68+1.1);
    d += float2(.0034,-.017)*sin(dot(q,float2(1,-5))+t*.93);
    d += float2(.008,-.004)*sin(dot(q,float2(6,-3))-t*1.1+2.6);
    d += float2(.0042,.007)*sin(dot(q,float2(3,5))-t*1.06+1.1);
    d += float2(.004,.0005)*sin(dot(q,float2(8,1))+t*1.18);
    d += float2(-.002,.0036)*sin(dot(q,float2(-5,9))-t*1.2);
    return d;
}
vertex WaveVertex waveVS(uint id [[vertex_id]], constant Camera &c [[buffer(1)]]) {
    float2 p=float2(id%193,id/193)/192.0*1.30-.15;
    return {float4((p+warpWave(p,c.water.x))*2-1,0,1),p};
}
fragment float waveFS(WaveVertex v [[stage_in]],constant Camera &c [[buffer(1)]]) {
    float2 a=dfdx(v.origin), b=dfdy(v.origin);
    return min(6.0, abs(a.x*b.y-a.y*b.x)*262144.0);
}
constexpr sampler periodic(coord::normalized,address::repeat,filter::linear);
constexpr sampler diffused(coord::normalized,address::repeat,filter::linear,mip_filter::nearest);
constexpr sampler linearClamp(coord::normalized,address::clamp_to_edge,filter::linear);
constexpr sampler depthFilter(coord::normalized,address::clamp_to_edge,filter::linear,compare_func::less_equal);

struct ScreenPoint { float4 position [[position]]; float2 uv; };
vertex ScreenPoint fullscreen(uint id [[vertex_id]]) {
    float2 xy = float2((id<<1)&2,id&2);
    return {float4(xy*2-1,1,1),float2(xy.x,1-xy.y)};
}
// Analytic intersections for the panes and water. All coordinates below share the
// same camera and world-space depth as the indexed meshes in the tank.
float3 castRay(float2 uv,constant Camera &c) {
    float4 a=c.inv*float4(uv*float2(2,-2)+float2(-1,1),1,1);
    return normalize(a.xyz/a.w-c.eye.xyz);
}
float2 projectUV(float3 p,constant Camera &c) {
    float4 a=c.vp*float4(p,1);
    return a.xy/a.w*float2(.5,-.5)+.5;
}
float2 boxInterval(float3 ro,float3 rd,float3 bmin,float3 bmax) {
    float3 invD=1./(rd+float3(1e-8));
    float3 a=(bmin-ro)*invD,b=(bmax-ro)*invD;
    float3 l=min(a,b),r=max(a,b);
    return float2(max(max(l.x,l.y),l.z),min(min(r.x,r.y),r.z));
}
float2 casing(float3 ro,float3 rd,float4 shell) {
    return boxInterval(ro,rd,float3(-shell.x,shell.y,-shell.w),shell.xzw);
}
float2 column(float3 ro,float3 rd,constant Camera &c) {
    return boxInterval(ro,rd,float3(-5.60,-2.58,-2.),float3(5.60,c.tank.x,2.));
}
float strip(float x,float w,float softness) {
    return 1.-smoothstep(w,w+softness,abs(x));
}
float cone(Spot b,float3 p) {
    float3 delta=p-b.source.xyz;
    float d2=dot(delta,delta);
    float k=dot(delta*rsqrt(max(.0001,d2)),b.direction.xyz);
    float a=smoothstep(b.direction.w,b.color.w,k);
    return a*b.source.w*(13.4/(4.2+d2*.73));
}
fragment float4 skyFS(ScreenPoint v [[stage_in]],constant Camera &c [[buffer(1)]],texture2d<float> photo [[texture(4)]],
                      constant Spot *spots [[buffer(3)]]) {
    float3 rd=castRay(v.uv,c),ro=c.eye.xyz;
    float3 col=roomRadiance(ro,rd,v.uv,c,photo);
    float2 hit=column(ro,rd,c);
    if(hit.x<hit.y) {
        float3 p=ro+rd*hit.y;
        float top=sat((p.y+2.45)/(c.tank.x+2.45));
        float3 radiance=0;
        for(int i=0;i<int(c.studio.x);i++) radiance+=spots[i].color.rgb*cone(spots[i],p);
        float3 entry=ro+hit.x*rd;
        float3 background=rearGlass(p,entry,rd,v.uv,top,radiance,c,photo);
        col=background;
    }
    return float4(col,1);
}
struct Surface {
    float4 position [[position]];
    float3 world, normal, p, localN;
    float2 uv;
    float4 data;
    float2 info [[flat]];
};
Surface projectScene(MeshVertex v, constant Camera &c, constant Transform &inst) {
    float3 p=v.p, N=v.n;
    float4 params=inst.params;
    if (params.x<0) {
        if(params.x> -1.5) p=reefMotion(p,v.data,v.uv,c.water.x,c.water.y);
    } else {
        animateFish(p,N,v.data,v.uv,params,inst.motion,inst.gait);
        p=(inst.model*float4(p,1)).xyz;
        N=(inst.model*float4(N,0)).xyz;
    }
    float3 projected=p;
    if(c.mirror.x!=0.) projected.x=11.2*c.mirror.x-p.x;
    return { c.vp*float4(projected,1),p,N,v.p,v.n,v.uv,v.data,params.xz };
}
vertex Surface sceneVS(uint i [[vertex_id]], uint j [[instance_id]],
            const device MeshVertex *m [[buffer(0)]],constant Camera &c [[buffer(1)]],
            constant Transform *inst [[buffer(2)]]) {
    return projectScene(m[i],c,inst[j]);
}
vertex float4 shadowVS(uint i [[vertex_id]], uint j [[instance_id]],
            const device MeshVertex *m [[buffer(0)]],constant Camera &c [[buffer(1)]],
            constant Transform *inst [[buffer(2)]]) {
    return c.lightVP*float4(projectScene(m[i],c,inst[j]).world,1);
}
float shadowAt(float3 p,Spot b,int slot,depth2d<float> shadow) {
    float4 q=b.matrix*float4(p,1);
    float3 v=q.xyz/max(.001,q.w);
    float2 uv=v.xy*float2(.5,-.5)+.5;
    if(any(uv<.002)||any(uv>.998))return 1;
    uv=(uv+float2(slot%3,slot/3))/float2(3,2);
    float2 px=1./float2(shadow.get_width(),shadow.get_height());
    float bias=.00025+.0006*pow(1.-v.z,2.);
    return (shadow.sample_compare(depthFilter,uv+px*float2(.61,.34),v.z-bias)+
            shadow.sample_compare(depthFilter,uv-px*float2(.61,.34),v.z-bias)+
            shadow.sample_compare(depthFilter,uv+px*float2(-.34,.61),v.z-bias)+
            shadow.sample_compare(depthFilter,uv-px*float2(-.34,.61),v.z-bias))*.25;
}
float3 fixtureSurface(Surface f,float3 V,constant Camera &c) {
    float3 n=normalize(f.normal);
    int kind=int(round(f.data.x));
    float3 p=f.world;
    if(kind==4){
        float3 color=gravelColor(int(c.tank.w),p);
        float2 uv=float2(abs(n.x)>.8?p.z:p.x,p.y);
        float grain=noise2(uv*80.);
        float stratified=smoothstep(-2.61,-2.27,p.y+.024*sin(5.*p.x)+.04*grain);
        return pow(max(color,.002),float3(2.12))*(.07+.69*stratified)*(.54+.8*grain);
    }
    if(kind>=5) return .014+f.data.yzw*(kind==5 ? 3.6:.53);
    float rim=pow(1.-sat(dot(n,V)),3.);
    float l=sat(dot(n,normalize(float3(-.32,.85,.24))));
    float spec=pow(sat(dot(n,normalize(float3(-.71,.15,1.)))),19.);
    float3 R=reflect(-V,n);
    float band=strip(R.x+.62,.06,.19)*smoothstep(.0,.57,R.y);
    float shade=.009+.034*l+.083*spec+.063*rim+.045*band;
    shade+=.004*(hash21(floor(f.position.xy))-.5);
    if(kind==2) shade*=3.;
    if(kind==3) shade*=.37;
    return (float3(.67,.72,.81)+.5*roomTint(c,n))*shade;
}
fragment float4 sceneFS(Surface f [[stage_in]],constant Camera &c [[buffer(1)]],
                  depth2d<float> shadow [[texture(0)]], texture2d<float> wave [[texture(1)]],
                  constant Spot *spots [[buffer(3)]]) {
    float3 eye=c.eye.xyz;
    float3 mirrorTint=0;
    if(c.mirror.x!=0.) {
        float3 reflected=f.world;
        reflected.x=11.2*c.mirror.x-f.world.x;
        float3 ray=normalize(reflected-eye);
        float2 range=column(eye,ray,c);
        if(range.x>range.y || (eye.x+ray.x*range.y)*c.mirror.x<5.598) discard_fragment();
        eye.x=11.2*c.mirror.x-eye.x;
        mirrorTint=mix(c.deep.rgb,c.shallow.rgb,.08+.04*f.world.y)*(.15+.51*c.studio.y);
    }
    float3 V=normalize(eye-f.world);
    if(f.info.x< -1.5) return float4(fixtureSurface(f,V,c),1);
    float3 L=c.sun.xyz;
    float3 N=normalize(f.normal);
    bool fish=f.info.x>=0;
    float gloss=.1;
    float4 albedo;
    if(fish) {
        if(f.data.x>9.5 && dot(N,V)<0) N=-N;
        albedo=fishSkin(int(f.info.x+.5),f.p,normalize(f.localN),f.uv,f.data,f.info.y,V,L,N,gloss);
        if(albedo.w<.025) discard_fragment();
    } else {
        albedo=float4(reefSkin(f.p,f.uv,f.data,V,L,N,gloss),1);
    }
    float grazing=pow(1.0-sat(dot(N,V)),3.4);
    float2 lightUV=f.world.xz*.29;
    float refraction=clamp(wave.sample(periodic,lightUV).r-.84,-.75,3.);
    float focus=sat((c.tank.x-f.world.y)*1.42)*c.water.w*refraction*(fish?.115:.21);
    float3 ambient=mix(float3(.057,.075,.081),float3(.29,.36,.395),sat(.5+N.y*.5));
    float3 base=pow(max(albedo.rgb,float3(.001)),float3(2.09));
    float3 glow=ambient*(.23+.83*c.studio.y)+c.key.rgb*(.46*sat(dot(N,L))+.05);
    float3 shiny=0;
    float3 reflected=0;
    for(int i=0;i<int(c.studio.x);i++){
        Spot b=spots[i];
        float power=cone(b,f.world);
        if(power<.001)continue;
        float3 l=normalize(b.source.xyz-f.world);
        float3 h=normalize(V+l);
        float nl=sat(dot(N,l));
        float shadowing=c.features.y>.5 ? shadowAt(f.world+N*.009,b,i,shadow):1.;
        float3 rad=b.color.rgb*power;
        float3 incident=rad*(1.+focus)*shadowing;
        glow += incident*(.097+nl*.94)+rad*.068;
        shiny += incident*pow(sat(dot(h,N)),mix(33.,120.,sat(gloss)))*gloss*.79;
        reflected+=rad;
    }
    // Broad fill bouncing off the front pane and pale substrate.
    float3 bounce=.11+float3(.91,.95,.95)*(.43*c.studio.y+.16*reflected);
    if(fish) glow+=bounce*(.37+.92*sat(dot(N,V)));
    float3 bounceTint=roomTint(c,N)*(.12+.25*grazing);
    float3 col=base*(glow+bounceTint)+shiny;
    col+=bounceTint*grazing*(fish?.19:.07);
    if(!fish) {
        float nd=clamp((f.world.y+2.3)*.33+.45,0.,1.);
        col*=float3(.77,.91,.98)*(.82+.23*nd);
    }
    if(fish){
        float3 back=normalize(float3(.38,.83,-.43));
        float rim=pow(sat(dot(N,back)),4.8);
        col += (float3(.34,.69,.96)*rim*(.15+.26*gloss)+
                (float3(.23,.51,.71)+base)*.074*pow(sat(dot(N,normalize(V+back))),24.)+base*.14)
                *(.18+.42*reflected+.44*c.studio.y);
    }
    col+=float3(.4,.74,.9)*(fish?.21:.1)*grazing*(.09+gloss)*c.studio.y;
    float travel=max(0.,length(f.world-c.eye.xyz)-column(c.eye.xyz,-V,c).x);
    float3 transmission=exp(-travel*float3(.099,.052,.058)/c.water.z);
    float3 fog=mix(c.deep.rgb,c.shallow.rgb,sat(.26+.12*f.world.y))*(.41*c.studio.y+.12*reflected);
    if(c.mirror.x!=0.) {
        float strength=.32*c.tank.y;
        return float4(mix(mirrorTint,col*float3(.51,.67,.62),strength),albedo.w);
    }
    return float4(mix(fog,col,transmission),albedo.w);
}
struct Particle {
    float4 position [[position]];
    float2 uv;
    float2 info;
};
vertex Particle particleVS(uint i [[vertex_id]], uint j [[instance_id]], constant Camera &c [[buffer(1)]]) {
    float id=float(j);
    bool bubble = id>=c.viewport.z;
    float4 r = float4(hash21(float2(id,6)),hash21(float2(id,3)),hash21(float2(id,4)),hash21(float2(id,5)));
    float t = c.water.x;
    float3 pos;
    if (bubble) {
        float h=fract(r.x+(t*.112*(.55+.65*r.z)));
        float x=r.w>.52 ? -3.48 : 3.92;
        pos=float3(x+(r.y-.5)*(.46+h)+.122*sin(t*2.+r.z*32.+h*12.), -2.26+h*(c.tank.x+2.23),
             (r.z-.5)*1.38+.32+.13*cos(t*2+r.y*12.));
    } else {
        pos=float3((r.x-.5)*10.25+.35*sin(t*.21+r.y*30.),
             fract(r.y+t*.008*(.55+.8*r.w))*(c.tank.x+2.11)-2.14, (r.z-.5)*3.27+.26*cos(r.x*33.+t*.13));
    }
    float size=bubble ? .009+.026*r.z*r.z : .004+.009*r.w*r.w;
    float4 p=c.vp*float4(pos,1);
    float2 corners[6]={float2(-1,-1),float2(1,-1),float2(-1,1),float2(-1,1),float2(1,-1),float2(1,1)};
    float2 xy=corners[i];
    float2 radius=max(float2(1.),float2(.5*size*c.viewport.y*c.studio.z));
    p.xy+=xy*radius*2./c.viewport.xy;
    return {p,xy,float2(bubble ? 1.:0.,.4+.6*r.w)};
}
fragment float4 particleFS(Particle p [[stage_in]]) {
    float r=length(p.uv);
    float alpha=.31*(1.-smoothstep(.08,.9,r));
    if (p.info.x>.5) {
        float rim=1.-smoothstep(.04,.20,abs(r-.76));
        float highlight=1.-smoothstep(.0,.35,length(p.uv-float2(-.3,.5)));
        alpha=.22*rim+highlight*.78+.11*(1.-smoothstep(.0,.55,length(p.uv+float2(-.23,.43))));
    }
    return float4(float3(.74,.98,1.),alpha*p.info.y);
}
float eyeZ(float z) { return 12./max(.2,60.-z*59.8); }
float3 polish(float3 col, float2 uv,constant Camera &c) {
    float2 q=(uv-.5)*2.;
    col=max(float3(0),col*c.features.w*(1.075-.137*dot(q,q)));
    col=col*(1.+.21*col)/(1.+.78*col);
    col=pow(col,float3(.478));
    col=mix(float3(dot(col,float3(.22,.70,.08))),col,1.085);
    return col+(hash21(floor(uv*c.viewport.xy))-.5)/255.;
}
float3 bevel(float3 col, float width, float amount, float px) {
    float mask=1.-smoothstep(.023,.042+px,width);
    float glint=strip(width-.009,.003,.006+px*.39);
    return mix(col,float3(.007,.038,.035),mask*.86*amount)+
            amount*float3(.39,.64,.56)*glint;
}
float3 glassReflection(float3 p,float3 normal,float3 rd,constant Camera &c) {
    // Window and strip lights reflected in the glass of the display cabinet.
    float3 r=reflect(rd,normal);
    float s=atan2(r.x,r.z)+.013*r.y;
    float u=s+.20*r.y;
    float3 softbox=float3(.018,.023,.028);
    softbox+=.44*strip(u+.425,.031,.018)*smoothstep(-.09,.35,r.y);
    softbox+=.49*strip(u+.505,.002,.013)*smoothstep(-.23,.19,r.y);
    softbox+=.22*strip(u-.142,.016,.056)*smoothstep(-.18,.38,r.y);
    softbox+=.18*strip(u+.14,.055,.28)*smoothstep(.03,.39,r.y);
    softbox+=.12*strip(u-.51,.055,.04);
    softbox+=.38*strip(s+2.77,.043,.033);
    float pane=p.x-.23*p.y;
    float fade=.22+.78*smoothstep(-1.8,c.shell.z,p.y);
    softbox+=fade*(.17*strip(pane+4.63,.30,.25)+.27*strip(pane+5.07,.022,.034)+.095*strip(pane-4.14,.18,.32));
    return softbox*float3(.87,.95,1.);
}
fragment float4 finishFS(ScreenPoint v [[stage_in]],constant Camera &c [[buffer(1)]],
                  texture2d<float> color [[texture(0)]], depth2d<float> depth [[texture(1)]],
                  texture2d<float> wave [[texture(2)]], texture2d<float> photo [[texture(4)]], constant Spot *spots [[buffer(3)]]) {
    float2 uv=v.uv, px=1./c.viewport.xy;
    float3 rd=castRay(uv,c),ro=c.eye.xyz;
    float2 q=(2.*uv-1.+float2(c.eye.w,-c.sun.w))*float2(c.studio.w,1.)/c.studio.z;
    float factor=sqrt(1.+dot(q,q));
    float raw=depth.sample(linearClamp,uv);
    float t=eyeZ(raw)*factor;
    float3 col=color.sample(linearClamp,uv).rgb;
    float2 box=casing(ro,rd,c.shell);
    float2 water=column(ro,rd,c);
    bool inGlass=box.x<box.y && t>box.x-.005;
    bool wet=inGlass && water.x<water.y && t>water.x-.001;
    float unit=2.*max(1.,box.x)/(c.studio.z*c.viewport.y);
    if(!inGlass && raw>.99999 && rd.y<-.01) {
        float3 desk=ro+rd*((-2.848-ro.y)/rd.y);
        if(abs(desk.x)<6.25 && desk.z>1.88 && desk.z<6.5) {
            float3 bounce=reflect(rd,float3(0,1,0));
            float3 onFront=desk+bounce*((2.-desk.z)/min(-.01,bounce.z));
            float2 st=projectUV(onFront,c);
            if(abs(onFront.x)<5.72) {
                float3 reflectance=0;
                for(int j=-3;j<=3;j++)reflectance+=color.sample(linearClamp,st+float2(.002,.004)*float(j)).rgb;
                col+=reflectance*(.18/7.)*exp(-.97*abs(desk.z-2.1));
            }
        }
    }
    if(wet) {
        float path=max(0.,min(water.y,t)-water.x);
        float3 enter=ro+water.x*rd;
        bool side=abs(enter.x)>5.599;
        bool top=enter.y>c.tank.x-.002;
        // Reproject a short refracted ray into the color buffer, limiting the
        // footprint near silhouettes where the next depth layer isn't available.
        float3 n=top ? float3(0,1,0):(side ? float3(sign(enter.x),0,0) : float3(0,0,1));
        float3 bent=refract(rd,n,1./1.333);
        float2 offset=projectUV(enter+bent*min(path*.093,.23),c)-uv;
        float edge=min(5.6-abs(enter.x),2.-abs(enter.z));
        float mask=top ? sat(edge*10.) : smoothstep(.0,.21,c.tank.x-enter.y);
        if(!top) mask*=smoothstep(.0,.23,side ? 2.-abs(enter.z) : 5.6-abs(enter.x));
        float2 st=uv+offset*mask;
        float3 refracted=color.sample(linearClamp,st).rgb;
        col=refracted;
        if(c.features.z>.5) {
            float centerZ=eyeZ(depth.sample(linearClamp,st));
            float shade=0;
            float3 sum=0;
            float2 axis=float2(.8944,.4472);
            for(int j=0;j<6;j++) {
                float2 tap=axis*px*(1.5+float(j)*.8);
                float diff=centerZ-eyeZ(depth.sample(linearClamp,st+tap));
                shade+=smoothstep(.02,.23,diff)*(1.-smoothstep(.22,.97,diff));
                sum+=color.sample(linearClamp,st+axis*px*.72).rgb;
                axis=float2(.5*axis.x-.866*axis.y,.866*axis.x+.5*axis.y);
            }
            float aa=smoothstep(.022,.16,length(sum/6.-col));
            col=mix(col,sum/6.,.11+.33*aa)*(1.-.049*shade);
        }
        float3 haze=0;
        int samples=c.features.z<.5 ? 3:7;
        for(int i=0;i<int(c.studio.x);i++) {
            Spot b=spots[i];
            if(b.source.w<.001)continue;
            float shaft=0;
            for(int j=0;j<samples;j++) {
                float3 pt=enter+path*(float(j)+.5)/float(samples)*rd;
                float3 delta=pt-b.source.xyz;
                float2 projected=b.source.xz+delta.xz*((c.tank.x-b.source.y)/min(-.1,delta.y));
                float f=c.features.x>.001 ? wave.sample(diffused,projected*.53,level(3.)).r : 1.;
                shaft+=cone(b,pt)*(.62+.38*min(2.,f));
            }
            haze+=b.color.rgb*shaft*(.011/float(samples))*path;
        }
        col+=haze*c.features.x*(.27+1.83*c.shallow.rgb)/c.water.z;
        if(side && !top) {
            col=col*float3(.58,.73,.72)+float3(.004,.007,.008);
        }
        float3 atExit=ro+min(t,water.y)*rd;
        bool below=atExit.y>c.tank.x-.001 && rd.y>0.;
        if(top || below) {
            float3 p=top ? enter:atExit;
            float2 ripple=warpWave(p.xz*.45,c.water.x);
            float2 micro=warpWave(p.xz*.92+ripple*.84,c.water.x*1.54);
            float3 N=normalize(float3(ripple.x+.2*micro.x,1.,ripple.y+.39*micro.y));
            float3 reflection=reflect(rd,N);
            float fresnel=.018+.982*pow(1.-abs(dot(rd,N)),5.);
            float3 sheen=float3(.012,.022,.026)+.025*sat(ripple.x*7.+.5);
            float2 sceneUV=roomUV(uv,c)+float2(.39,-.5)*ripple;
            sceneUV.y=.14+.19*micro.x+.16*distortF(p.xz,c.environment.w);
            sheen+=defocus(photo,sceneUV,1.8+c.environment.y*2.5)*c.environment.x*.58;
            for(int i=0;i<int(c.studio.x);i++) {
                Spot lamp=spots[i];
                float3 h=normalize(lamp.source.xyz-p-rd*2.);
                sheen+=lamp.source.w*lamp.color.rgb*pow(sat(dot(h,N)),115.)*.60;
                float streak=strip(p.x-lamp.source.x+5.*ripple.x+1.5*micro.x,.039,.28);
                sheen+=streak*lamp.color.rgb*(.175+2.2*abs(micro.y))*lamp.source.w;
            }
            float dist=min(5.6-abs(p.x),2.-abs(p.z));
            float stripe=strip(dist,.008,.019+unit);
            float3 base=col+float3(.016,.026,.027);
            if(below) {
                float2 reflected=projectUV(p+reflection*2.1,c);
                sheen+=color.sample(linearClamp,reflected).rgb*.50;
            }
            float3 rippled=color.sample(linearClamp,st+float2(micro.x,.24*ripple.y)*.086*sat(dist*10.)).rgb;
            col=mix(mix(base,rippled,.48),sheen,.35+.51*fresnel);
            col+=stripe*float3(.20,.38,.32);
            col+=float3(.82,.97,.95)*sat((micro.x+.36*ripple.y-.043)*19.)*.17;
        } else {
            float belowLine=c.tank.x-enter.y;
            float h=belowLine+.002*sin(enter.x*15.+c.water.x);
            col*=1.-.57*strip(h-.045,.012,.013+unit);
            col+=float3(.25,.37,.34)*strip(h-.015,.006,.008+unit);
        }
    }
    // Diffusers seen through humid air. Keep the light tight to the lens.
    for(int i=0;i<int(c.studio.x);i++) {
        Spot b=spots[i];
        float3 origin=b.source.xyz-ro;
        float dist=dot(origin,rd);
        if(dist > t+.25 || dist<0.) continue;
        float3 delta=rd*dist-origin;
        float rad=dot(delta,delta*float3(1.,2.1,1.));
        float streak=exp(-22.*delta.x*delta.x-270.*delta.y*delta.y);
        float glare=.13*exp(-14.*rad)+.015*exp(-2.5*rad)+.23*streak;
            col+=glare*b.color.rgb*b.source.w*smoothstep(-.12,.015,delta.y*-.9);
        if(!inGlass && raw>.99999 && abs(delta.x)<1.5 && delta.y<0. && delta.y> -1.61) {
            float3 axisPoint=b.source.xyz+b.direction.xyz*delta.y/b.direction.y;
            float3 diff=axisPoint-ro;
            float2 off=diff.xz-rd.xz*dot(rd,diff);
            float mist=exp(-dot(off,off)/(.027+.073*delta.y*delta.y));
            col+=mist*b.color.rgb*b.source.w*.018*smoothstep(-1.6,0.,delta.y);
        }
    }
    if(inGlass) {
        float3 p=ro+rd*box.x, far=ro+rd*box.y;
        float intensity=c.tank.y;
        float dh=c.shell.z-p.y;
        bool top=abs(dh)<.0005;
        bool side=abs(p.x)>c.shell.x-.001 && !top;
        float3 n=side?float3(sign(p.x),0,0):float3(0,0,1);
        if(top) {
            float distance=min(c.shell.x-abs(p.x),c.shell.w-abs(p.z));
            if(distance<.086) {
                float edge=abs(distance-.043);
                col=mix(float3(.034,.108,.092),float3(.65,.91,.84),smoothstep(.014,.043,edge));
                col+=.17*intensity*strip(distance-.061,.003,.009);
            }
        } else {
            float vert=side ? c.shell.w-abs(p.z) : c.shell.x-abs(p.x);
            float fresnel=.054+.68*pow(1.-abs(dot(n,rd)),5.);
            float3 reflected=glassReflection(p,n,rd,c)*.42;
            float3 r=reflect(rd,n);
            float2 mirrorUV=float2(.49+.37*r.x-.026*p.x,.48-.61*r.y-.018*p.y);
            float3 reflection=defocus(photo,mirrorUV,2.4+c.environment.y*2.5);
            reflected+=reflection*c.environment.x*(side?.86:.60);
            col=mix(col,reflected,fresnel*intensity);
            // Glints from an adjacent polished edge.
            float vertical=side ? abs(abs(p.z)-(c.shell.w-.014)) : abs(abs(p.x)-(c.shell.x-.013));
            col+=float3(.42,.53,.49)*intensity*strip(vertical,.006,.013)*smoothstep(-2.5,c.shell.z-.14,p.y);
            col+=float3(.011,.021,.019)*intensity*(side ? 1.:.32);
            if(vert<.098) {
                float edge=strip(vert-.048,.012,.031);
                col=mix(col,float3(.003,.026,.023)+reflected*.25,.59*edge);
                col+=float3(.30,.49,.43)*strip(vert-.079,.003,.006+unit*.3);
            }
            col=bevel(col,vert,1.,unit);
            col=bevel(col,dh,1.,unit);
            col=bevel(col,p.y-c.shell.y,1.,unit);
            if(p.y< -2.58) {
                col=mix(col,float3(.023,.119,.097),.66);
                col+=.21*strip(p.y+2.60,.005,.008+unit*.27);
            }
            float corner=min(c.shell.x-abs(far.x),c.shell.w-abs(far.z));
            if(t>box.y-.04 && !wet && corner<.002) {
                float seam=abs(far.x)>c.shell.x-.001 ? c.shell.w-abs(far.z) : c.shell.x-abs(far.x);
                col=bevel(col,seam,.74,unit);
            }
        }
        if(t>box.y-.05) {
            float rearTop=abs(far.y-c.shell.z);
            float edge=min(c.shell.x-abs(far.x),c.shell.w-abs(far.z));
            if(edge<.002 && rearTop<.065) {
                col=mix(col,float3(.087,.24,.219),.75);
                col+=.23*strip(rearTop,.005,.016);
            }
            if(!top && wet && abs(far.z+c.shell.w)<.003) {
                float seam=c.shell.x-abs(far.x);
                col=bevel(col,seam,.65,unit);
            }
        }
    }
    return float4(polish(col,uv,c),1);
}
