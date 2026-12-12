// Room.metal for WebGL 2. The caller supplies c, photo, hash21, noise2 and sat.
// photo uses top-left UVs and a clamped, trilinear mip chain. Sampling yields linear RGB.
export const roomGLSL = /* glsl */ `
// A photographic far field with a modeled walnut / oak tabletop. The far field
// is also the radiance source at the rear pane, the water and the glass edges.
vec3 defocus(vec2 uv,float aperture) {
    return textureLod(photo, uv, aperture).rgb;
}
vec2 roomUV(vec2 screen) {
    // Preserve the two practical lights at the margins of narrow editor windows.
    float aspect=c.studio.w/1.778;
    vec2 frame=vec2(pow(min(1.,aspect),.78),1./max(1.,aspect));
    vec2 aim=c.eye.xy/24.;
    float zoom=clamp(5.1/c.studio.z,.75,1.);
    vec2 crop=frame*mix(.79,.945,zoom);
    // Retain the warm practical light at the left, even at the default angle.
    vec2 center=vec2(.5,.5)+vec2(.085,-.115)*aim;
    if(c.tank.z<1.5) {
        crop.x=mix(crop.x,.99,smoothstep(.62,.99,aspect));
        center.x=crop.x*.5+.003+.018*max(.0,-aim.x)+.092*(1.-smoothstep(.28,.65,aspect));
    }
    center=clamp(center,crop*.5,1.-crop*.5);
    return center+(screen-.5)*crop;
}
float distortF(vec2 p,float t) {
    return .57*sin(p.x*1.8+p.y*2.7+t*.88)+.43*cos(p.x*4.4-p.y*3.1-t*.52);
}
vec3 roomTint(vec3 n) {
    vec3 left = c.tank.z<.5 ? vec3(.74,.32,.095):(c.tank.z<1.5 ? vec3(1.4,.64,.22):vec3(1.07,.97,.64));
    vec3 right = c.tank.z<.5 ? vec3(.17,.46,.91):(c.tank.z<1.5 ? vec3(.54,.23,.10):vec3(.52,.83,.46));
    return (left*sat(.18-n.x)+right*sat(.35+n.x+.2*n.y))*c.environment.x;
}
vec3 motes(vec2 q,float time,float size) {
    // Suspended particles in the light falling behind the glass.
    vec2 grid=q*vec2(16.,8.)*size;
    grid.y+=time*.098;
    vec2 cell=floor(grid);
    float h=hash21(cell);
    vec2 center=vec2(.47+.24*sin(time*.31+h*142.),.20+.6*hash21(cell+19.));
    vec2 d=(fract(grid)-center);
    float w=.013+.052*h*h;
    float weight=exp(-dot(d,d)/(w*w));
    float fade=smoothstep(.46,.98,h)*(.5+.5*sin(h*54.+time*.74));
    return vec3(.97,.79,.49)*.26*fade*weight;
}
vec3 rainyWindow(vec2 q,float time,float blur,float amount) {
    // Isolated droplets slide at different speeds, leaving a narrow wet trail.
    vec2 grid=q*vec2(84.,6.);
    float lane=floor(grid.x);
    float seed=hash21(vec2(lane,3.4));
    grid.y-=time*(.049+.24*seed)+.094*sin(1.78*time+lane*1.1)+seed*7.;
    float h=hash21(floor(grid));
    vec2 d=fract(grid)-.5;
    d.x+=.21*sin(h*74.)+.033*sin(q.y*270.+h*62.);
    d.y*=4.7;
    float drop=1.-smoothstep(.065,.25,length(d));
    float trail=(1.-smoothstep(.014,.10,abs(d.x)))*smoothstep(-1.86,0.,d.y)*step(d.y,0.);
    float mask=smoothstep(.126,.232,q.x)*smoothstep(.0,.1,1.-q.x)*smoothstep(.62,.93,h);
    mask*=amount*(1.-.55*blur);
    vec2 shift=d*drop*mask*vec2(.023,.036);
    vec3 value=defocus(q+shift,.45+blur*4.2);
    float gleam=(1.-smoothstep(.014,.104,length(d-vec2(.04,.095))));
    value+=vec3(.31,.59,.94)*mask*(.027*trail+.093*gleam);
    return value;
}
vec3 farField(vec2 screen) {
    vec2 q=roomUV(screen);
    float blur=c.environment.y, amount=c.environment.z, time=c.environment.w;
    vec3 light;
    if(c.tank.z<.5) {
        light=rainyWindow(q,time,blur,amount);
        light*=vec3(.97,1.09,1.23);
    } else {
        light=defocus(q,.44+blur*4.3);
        light+=amount*(motes(q,time,1.0)+motes(q+2.7,time*.66,.66));
        if(c.tank.z>1.5) {
            float shade = noise2(q*vec2(11.,8.)+vec2(.12*sin(time*.42),.18*cos(time*.67)));
            light*=vec3(.84,.89,.88)*(1.+.31*amount*(shade-.5));
        } else {
            light*=vec3(.95,.96,1.12)*(1.+amount*.028*sin(.93*time+q.x*12.));
        }
    }
    return light*c.environment.x;
}
vec3 tableWood(vec3 pos, vec2 uv, vec3 rd, vec3 distant) {
    vec2 p=pos.xz;
    float angle=p.y+.013*sin(p.x*1.1)+.051*noise2(p*vec2(.6,2.9));
    vec2 slice=vec2(.43*p.x,angle*16.);
    float wood=noise2(slice)+.52*noise2(slice*vec2(1.34,3.9));
    float threads=noise2(vec2(p.x*1.6,angle*114.));
    float grain=.68+.36*wood+.17*threads+.039*(hash21(floor(p*197.))-.5);
    // Light from the room reflects as a rough, vertically streaked image.
    vec2 reflection=roomUV(vec2(uv.x,clamp(1.49-uv.y,.14,.78)));
    vec3 reflected=defocus(reflection+vec2(.008,.038)*(wood-.68),4.85);
    vec3 oak=c.tank.z>1.5 ? vec3(.43,.252,.133) : vec3(.109,.054,.028);
    if(c.tank.z<.5) oak=vec3(.034,.026,.024);
    vec3 woodLight=oak*grain*(.43+.75*reflected)+.34*reflected;
    vec2 edge=abs(p)-vec2(5.63,2.06);
    float gap=length(max(edge,0.));
    float ao=1.-.71*exp(-gap*4.7)-.21*exp(-gap*.76);
    vec3 spill=exp(-gap*.94)*c.shallow.rgb*(.037+.018*grain)*sat(.8+.2*pos.z);
    float side=exp(-18.*uv.x);
    vec3 key=vec3(1.0,.48,.17)*side*(c.tank.z<.5 ? .32:.22);
    return ((woodLight+key)*grain*ao*c.environment.x+spill);
}
vec3 roomRadiance(vec3 ro,vec3 rd,vec2 uv) {
    vec3 wall=farField(uv);
    // Finite worktop. Its rear edge sits behind the back pane, so a high
    // viewing angle reveals the wood beneath the aquarium instead of sky.
    if(rd.y<-.001 && ro.y> -2.84) {
        vec3 p=ro+rd*((-2.848-ro.y)/rd.y);
        float mask=smoothstep(-3.48,-3.15,p.z)*smoothstep(-.4,.1,9.95-abs(p.x));
        if(mask>.01) {
            vec3 value=tableWood(p, uv, rd, wall);
            wall=mix(wall,value,mask);
        }
    }
    return wall;
}
vec3 rearGlass(vec3 end,vec3 start,vec3 rd,vec2 uv,float top,vec3 radiance) {
    vec3 haze=mix(c.deep.rgb,c.shallow.rgb,.035+.48*top*top);
    float thickness=length(end-start);
    float luma=c.studio.y*.65+.21;
    vec3 col=haze*(luma+.25*radiance)*(.19+.84*top);
    col+=radiance*vec3(.004,.009,.010);
    vec2 offset=vec2(-rd.x,rd.y)*min(.16,.0185*thickness);
    vec2 q=roomUV(uv+offset);
    vec3 through=defocus(q,1.25+c.environment.y*3.7);
    if(c.tank.z<.5) {
        // A smoked rear panel still lets city lights glimmer through in the distance.
        vec3 glints=max(vec3(0.0),through-.039);
        col+=glints*vec3(.48,.61,.66)*(.39+.61*top)*c.environment.x;
        col*=vec3(.73,.79,.98);
    }
    // Murk and tint attenuate the direct view into the room. Bright points in
    // the garden and city remain visible as soft bokeh through the rear pane.
    vec3 absorption=exp(-thickness*vec3(.28,.17,.14)/c.water.z);
    vec3 glassTint=c.tank.z<.5 ? vec3(.51,.82,.94) : (c.tank.z<1.5 ? vec3(.86,.61,.46) : vec3(.54,.69,.56));
    float amount=c.tank.z<.5 ? 1.28:(c.tank.z<1.5 ? .36:.50);
    col+=through*glassTint*absorption*c.environment.x*amount*(.49+.51*top);
    col*=.50+.50*smoothstep(.0,1.5,5.8-abs(end.x));
    if(abs(end.x)>5.59) col*=.45;
    return col;
}
`;
