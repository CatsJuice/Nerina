// Full-screen glass and water pass for WebGL 2. screenUV is measured from
// the top left. Only readColor and readDepth flip render-target coordinates.
// polish includes the final display curve, so the output is display encoded.
export const opticsGLSL = /* glsl */ `
varying vec2 screenUV;

float eyeZ(float z) { return 12./max(.2,60.-z*59.8); }
vec3 polish(vec3 col, vec2 uv) {
    vec2 q=(uv-.5)*2.;
    col=max(vec3(0.),col*c.features.w*(1.075-.137*dot(q,q)));
    col=col*(1.+.21*col)/(1.+.78*col);
    col=pow(col,vec3(.478));
    col=mix(vec3(dot(col,vec3(.22,.70,.08))),col,1.085);
    return col+(hash21(floor(uv*c.viewport.xy))-.5)/255.;
}
vec3 bevel(vec3 col, float width, float amount, float px) {
    float mask=1.-smoothstep(.023,.042+px,width);
    float glint=strip(width-.009,.003,.006+px*.39);
    return mix(col,vec3(.007,.038,.035),mask*.86*amount)+
            amount*vec3(.39,.64,.56)*glint;
}
vec3 glassReflection(vec3 p,vec3 paneNormal,vec3 rd) {
    // Window and strip lights reflected in the glass of the display cabinet.
    vec3 r=reflect(rd,paneNormal);
    float s=atan(r.x,r.z)+.013*r.y;
    float u=s+.20*r.y;
    vec3 softbox=vec3(.018,.023,.028);
    softbox+=.44*strip(u+.425,.031,.018)*smoothstep(-.09,.35,r.y);
    softbox+=.49*strip(u+.505,.002,.013)*smoothstep(-.23,.19,r.y);
    softbox+=.22*strip(u-.142,.016,.056)*smoothstep(-.18,.38,r.y);
    softbox+=.18*strip(u+.14,.055,.28)*smoothstep(.03,.39,r.y);
    softbox+=.12*strip(u-.51,.055,.04);
    softbox+=.38*strip(s+2.77,.043,.033);
    float pane=p.x-.23*p.y;
    float fade=.22+.78*smoothstep(-1.8,c.shell.z,p.y);
    softbox+=fade*(.17*strip(pane+4.63,.30,.25)+.27*strip(pane+5.07,.022,.034)+.095*strip(pane-4.14,.18,.32));
    return softbox*vec3(.87,.95,1.);
}
void main() {
    vec2 uv=screenUV, px=1./c.viewport.xy;
    vec3 rd=castRay(uv),ro=c.eye.xyz;
    vec2 q=(2.*uv-1.+vec2(c.eye.w,-c.sun.w))*vec2(c.studio.w,1.)/c.studio.z;
    float factor=sqrt(1.+dot(q,q));
    float raw=readDepth(uv);
    float t=eyeZ(raw)*factor;
    int lampCount=clamp(int(c.studio.x),0,6);
    vec2 box=casing(ro,rd,c.shell);
    vec2 water=column(ro,rd);
    bool inGlass=box.x<box.y && t>box.x-.005;
    bool wet=inGlass && water.x<water.y && t>water.x-.001;
    vec3 col=wet ? vec3(0.) : readColor(uv);
    float unit=2.*max(1.,box.x)/(c.studio.z*c.viewport.y);
    if(!inGlass && raw>.99999 && rd.y<-.01) {
        vec3 desk=ro+rd*((-2.848-ro.y)/rd.y);
        if(abs(desk.x)<6.25 && desk.z>1.88 && desk.z<6.5) {
            vec3 bounce=reflect(rd,vec3(0.,1.,0.));
            vec3 onFront=desk+bounce*((2.-desk.z)/min(-.01,bounce.z));
            vec2 st=projectUV(onFront);
            if(abs(onFront.x)<5.72) {
                vec2 spread=vec2(.0045,.009);
                vec3 reflected=readColor(st-spread)+readColor(st)+readColor(st+spread);
                col+=reflected*.06*exp(-.97*abs(desk.z-2.1));
            }
        }
    }
    if(wet) {
        float path=max(0.,min(water.y,t)-water.x);
        vec3 enter=ro+water.x*rd;
        bool side=abs(enter.x)>5.599;
        bool top=enter.y>c.tank.x-.002;
        // Reproject a short refracted ray into the color buffer, limiting the
        // footprint near silhouettes where the next depth layer isn't available.
        vec3 n=top ? vec3(0.,1.,0.):(side ? vec3(sign(enter.x),0.,0.) : vec3(0.,0.,1.));
        vec3 bent=refract(rd,n,1./1.333);
        vec2 offset=projectUV(enter+bent*min(path*.093,.23))-uv;
        float edge=min(5.6-abs(enter.x),2.-abs(enter.z));
        float mask=top ? sat(edge*10.) : smoothstep(.0,.21,c.tank.x-enter.y);
        if(!top) mask*=smoothstep(.0,.23,side ? 2.-abs(enter.z) : 5.6-abs(enter.x));
        vec2 st=uv+offset*mask;
        col=readColor(st);
        if(c.features.z>.5) {
            float centerZ=eyeZ(readDepth(st));
            float shade=0.;
            vec3 sum=vec3(0.);
            // Rotated four-tap depth and edge filter at the internal resolution.
            vec2 axis=vec2(.8944,.4472);
            for(int j=0;j<4;j++) {
                vec2 tap=axis*px*(1.5+float(j)*1.25);
                float diff=centerZ-eyeZ(readDepth(st+tap));
                shade+=smoothstep(.02,.23,diff)*(1.-smoothstep(.22,.97,diff));
                sum+=readColor(st+axis*px*.72);
                axis=vec2(-axis.y,axis.x);
            }
            float aa=smoothstep(.022,.16,length(sum*.25-col));
            col=mix(col,sum*.25,.11+.33*aa)*(1.-.0735*shade);
        }
        if (c.features.x>.001 && path>.001) {
            // Integrate the cone with a few midpoint samples. Project its
            // weighted center back onto the water once per contributing lamp.
            vec3 haze=vec3(0.);
            int steps=c.features.z<.5 ? 2:4;
            float stride=path/float(steps);
            for(int i=0;i<lampCount;i++) {
                Spot b=spots[i];
                if(b.source.w<.001) continue;
                float amount=0., moment=0.;
                for(int j=0;j<steps;j++) {
                    float d=(float(j)+.5)*stride;
                    float w=cone(b,enter+d*rd);
                    amount+=w;
                    moment+=d*w;
                }
                if(amount>.0001) {
                    vec3 delta=enter+(moment/amount)*rd-b.source.xyz;
                    vec2 projected=b.source.xz+delta.xz*((c.tank.x-b.source.y)/min(-.1,delta.y));
                    float pattern=caustic(projected*.53);
                    haze+=b.color.rgb*amount*(.62+.38*min(2.,pattern));
                }
            }
            col+=haze*(.011*stride*c.features.x/max(.001,c.water.z))*(.27+1.83*c.shallow.rgb);
        }
        if(side && !top) {
            col=col*vec3(.58,.73,.72)+vec3(.004,.007,.008);
        }
        vec3 atExit=ro+min(t,water.y)*rd;
        // Reflect the already shaded scene inside the far side pane. Sample
        // only unobstructed glass so a near fish always occludes its reflection.
        if(c.features.z>.5 && !side && abs(atExit.x)>5.598 && t>=water.y-.002){
            vec2 seam=projectUV(vec3(sign(atExit.x)*5.6,atExit.y,-2.));
            vec2 reflected=vec2(seam.x+(seam.x-uv.x)*.94,uv.y);
            vec3 interior=readColor(reflected)*vec3(.54,.68,.63);
            col=mix(col,interior,.46*c.tank.y);
        }
        bool below=atExit.y>c.tank.x-.001 && rd.y>0.;
        if(top || below) {
            vec3 p=top ? enter:atExit;
            vec2 ripple=warpWave(p.xz*.45,c.water.x);
            vec2 micro=warpWave(p.xz*.92+ripple*.84,c.water.x*1.54);
            vec3 N=normalize(vec3(ripple.x+.2*micro.x,1.,ripple.y+.39*micro.y));
            vec3 reflection=reflect(rd,N);
            float fresnel=.018+.982*pow(1.-sat(abs(dot(rd,N))),5.);
            vec3 sheen=vec3(.012,.022,.026)+.025*sat(ripple.x*7.+.5);
            vec2 sceneUV=roomUV(uv)+vec2(.39,-.5)*ripple;
            sceneUV.y=.14+.19*micro.x+.16*distortF(p.xz,c.environment.w);
            sheen+=defocus(sceneUV,1.8+c.environment.y*2.5)*c.environment.x*.58;
            for(int i=0;i<lampCount;i++) {
                Spot lamp=spots[i];
                vec3 h=normalize(lamp.source.xyz-p-rd*2.);
                sheen+=lamp.source.w*lamp.color.rgb*pow(sat(dot(h,N)),115.)*.60;
                float streak=strip(p.x-lamp.source.x+5.*ripple.x+1.5*micro.x,.039,.28);
                sheen+=streak*lamp.color.rgb*(.175+2.2*abs(micro.y))*lamp.source.w;
            }
            float dist=min(5.6-abs(p.x),2.-abs(p.z));
            float stripe=strip(dist,.008,.019+unit);
            vec3 base=col+vec3(.016,.026,.027);
            if(below) {
                vec2 reflected=projectUV(p+reflection*2.1);
                sheen+=readColor(reflected)*.50;
            }
            vec3 rippled=readColor(st+vec2(micro.x,.24*ripple.y)*.086*sat(dist*10.));
            col=mix(mix(base,rippled,.48),sheen,.35+.51*fresnel);
            col+=stripe*vec3(.20,.38,.32);
            col+=vec3(.82,.97,.95)*sat((micro.x+.36*ripple.y-.043)*19.)*.17;
        } else {
            float belowLine=c.tank.x-enter.y;
            float h=belowLine+.002*sin(enter.x*15.+c.water.x);
            col*=1.-.57*strip(h-.045,.012,.013+unit);
            col+=vec3(.25,.37,.34)*strip(h-.015,.006,.008+unit);
        }
    }
    // Diffusers seen through humid air. Keep the light tight to the lens.
    for(int i=0;i<lampCount;i++) {
        Spot b=spots[i];
        if(b.source.w<.001) continue;
        vec3 origin=b.source.xyz-ro;
        float dist=dot(origin,rd);
        if(dist > t+.25 || dist<0.) continue;
        vec3 delta=rd*dist-origin;
        float rad=dot(delta,delta*vec3(1.,2.1,1.));
        if(abs(delta.x)>1.8 || abs(delta.y)>1.66) continue;
        float streak=exp(-22.*delta.x*delta.x-270.*delta.y*delta.y);
        float glare=.13*exp(-14.*rad)+.015*exp(-2.5*rad)+.23*streak;
        col+=glare*b.color.rgb*b.source.w*smoothstep(-.12,.015,delta.y*-.9);
        if(!inGlass && raw>.99999 && abs(delta.x)<1.5 && delta.y<0. && delta.y> -1.61) {
            vec3 axisPoint=b.source.xyz+b.direction.xyz*delta.y/min(-.0001,b.direction.y);
            vec3 diff=axisPoint-ro;
            vec2 off=diff.xz-rd.xz*dot(rd,diff);
            float mist=exp(-dot(off,off)/(.027+.073*delta.y*delta.y));
            col+=mist*b.color.rgb*b.source.w*.018*smoothstep(-1.6,0.,delta.y);
        }
    }
    if(inGlass) {
        vec3 p=ro+rd*box.x, glassExit=ro+rd*box.y;
        float intensity=c.tank.y;
        float dh=c.shell.z-p.y;
        bool top=abs(dh)<.0005;
        bool side=abs(p.x)>c.shell.x-.001 && !top;
        vec3 n=side?vec3(sign(p.x),0.,0.):vec3(0.,0.,1.);
        if(top) {
            float edgeDistance=min(c.shell.x-abs(p.x),c.shell.w-abs(p.z));
            if(edgeDistance<.086) {
                float edge=abs(edgeDistance-.043);
                col=mix(vec3(.034,.108,.092),vec3(.65,.91,.84),smoothstep(.014,.043,edge));
                col+=.17*intensity*strip(edgeDistance-.061,.003,.009);
            }
        } else {
            float vert=side ? c.shell.w-abs(p.z) : c.shell.x-abs(p.x);
            float fresnel=.054+.68*pow(1.-sat(abs(dot(n,rd))),5.);
            vec3 reflected=glassReflection(p,n,rd)*.42;
            vec3 r=reflect(rd,n);
            vec2 mirrorUV=vec2(.49+.37*r.x-.026*p.x,.48-.61*r.y-.018*p.y);
            vec3 reflection=defocus(mirrorUV,2.4+c.environment.y*2.5);
            reflected+=reflection*c.environment.x*(side?.86:.60);
            col=mix(col,reflected,fresnel*intensity);
            // Glints from an adjacent polished edge.
            float vertical=side ? abs(abs(p.z)-(c.shell.w-.014)) : abs(abs(p.x)-(c.shell.x-.013));
            col+=vec3(.42,.53,.49)*intensity*strip(vertical,.006,.013)*smoothstep(-2.5,c.shell.z-.14,p.y);
            col+=vec3(.011,.021,.019)*intensity*(side ? 1.:.32);
            if(vert<.098) {
                float edge=strip(vert-.048,.012,.031);
                col=mix(col,vec3(.003,.026,.023)+reflected*.25,.59*edge);
                col+=vec3(.30,.49,.43)*strip(vert-.079,.003,.006+unit*.3);
            }
            col=bevel(col,vert,1.,unit);
            col=bevel(col,dh,1.,unit);
            col=bevel(col,p.y-c.shell.y,1.,unit);
            if(p.y< -2.58) {
                col=mix(col,vec3(.023,.119,.097),.66);
                col+=.21*strip(p.y+2.60,.005,.008+unit*.27);
            }
            float corner=min(c.shell.x-abs(glassExit.x),c.shell.w-abs(glassExit.z));
            if(t>box.y-.04 && !wet && corner<.002) {
                float seam=abs(glassExit.x)>c.shell.x-.001 ? c.shell.w-abs(glassExit.z) : c.shell.x-abs(glassExit.x);
                col=bevel(col,seam,.74,unit);
            }
        }
        if(t>box.y-.05) {
            float rearTop=abs(glassExit.y-c.shell.z);
            float edge=min(c.shell.x-abs(glassExit.x),c.shell.w-abs(glassExit.z));
            if(edge<.002 && rearTop<.065) {
                col=mix(col,vec3(.087,.24,.219),.75);
                col+=.23*strip(rearTop,.005,.016);
            }
            if(!top && wet && abs(glassExit.z+c.shell.w)<.003) {
                float seam=c.shell.x-abs(glassExit.x);
                col=bevel(col,seam,.65,unit);
            }
        }
    }
    gl_FragColor=vec4(polish(col,uv),1.);
}
`;
