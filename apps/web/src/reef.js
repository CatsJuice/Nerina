// WebGL 2 port of Shaders/Reef.metal. The host supplies sat, noise2 and hash21.
// reefSkin updates the shading normal in place after evaluating its height field.
export const reefVertex = /* glsl */ `
// Per-vertex material: data.rgb is the colony pigment times occlusion,
// data.w selects the surface. The same deformations run in the shadow pass.
vec3 reefMotion(vec3 p, vec4 data, vec2 uv, float time, float current) {
    if (current <= 0.0) return p;
    vec3 original = p;
    if (data.w > 3.5 && data.w < 5.5) {
        float blades = step(4.5, data.w);
        float phase = dot(p, vec3(1.91, 0.49, 0.73)) - time * 1.34;
        float surge = sin(phase) + 0.45 * sin(phase * 0.64 + time * 1.95);
        float flutter = sin(time * 2.09 + p.y * 4.5 + (1.0-blades)*uv.x);
        float amp = mix(.016,.085,smoothstep(-2.27,-1.61,p.y));
        float amount = current * uv.y * uv.y * mix(0.031,amp,blades);
        p.x += amount * (surge + 0.27 * flutter);
        p.z += amount * 0.42 * cos(phase + p.x);
        p.y -= amount * 0.083 * surge * surge;
    } else if (data.w==9.0 || data.w==11.0 || data.w==13.0) {
        float sway = sin(time*1.38-p.x*1.66+p.z) + .38*sin(time*2.11+p.y*1.94);
        float flex = data.w == 9.0 ? uv.y*uv.y*.056 : smoothstep(-2.24,1.12,p.y)*.078;
        p.x += sway * current * flex;
        p.z += cos(time*1.12+p.x)*current*flex*.46;
    } else return p;
    float clearance = min(5.56-abs(original.x),1.96-abs(original.z));
    float atten = smoothstep(.02,.34,clearance);
    return clamp(mix(original,p,atten),vec3(-5.55,-2.52,-1.95),vec3(5.55,2.19,1.95));
}
`;

export const reefFragment = /* glsl */ `
// A slice of volume noise. Continuous over creases and across UV seams.
float reefField(vec3 p) {
    float z = floor(p.z);
    vec2 a = p.xy + z * vec2(41.31, 13.27);
    return mix(noise2(a), noise2(a + vec2(41.31, 13.27)), smoothstep(0.0, 1.0, fract(p.z)));
}

// The vertical substrate skirt and bed share a material. Coordinates on the
// sides use vertical depth; the top is sampled in the horizontal plane.
vec4 gravelSample(int tankLayout, vec3 p, bool side) {
    vec2 q = p.xz;
    if (side) q = vec2(abs(p.x) > 5.59 ? p.z : p.x,p.y);
    q *= tankLayout == 1 ? 54.0 : (tankLayout == 2 ? 47.0 : 33.0);
    q += (noise2(q*0.41)-0.5)*0.53;
    float d1=2.0, d2=2.0, cell=0.0;
    vec2 point = floor(q-0.5);
    for (int i=0; i<4; i++) {
        vec2 key = point + vec2(float(i & 1), float(i >> 1));
        float v = hash21(key);
        vec2 delta = q-key-0.5-(vec2(v,hash21(key+10.45))-0.5)*0.7;
        float d = dot(delta,delta);
        d2 = min(d2,max(d1,d));
        if (d < d1) { cell=v; d1=d; }
    }
    float grain = noise2(q*2.5);
    float shade = (1.-smoothstep(.13,.58,d1)) * smoothstep(0.,.24,d2-d1);
    vec3 sand = mix(vec3(.52,.40,.29),vec3(.94,.85,.67),cell);
    if (tankLayout==1) sand = mix(vec3(.10,.09,.076),vec3(.325,.295,.254),cell);
    if (tankLayout==2) sand = mix(vec3(.68,.57,.49),vec3(1.,.965,.81),cell);
    float unlit = side ? mix(.48,.93,smoothstep(-2.58,-2.25,p.y)) : 1.;
    vec3 col = sand * (.71 + .33*shade + .29*(grain-.5)) * unlit;
    return vec4(col,shade);
}

vec3 gravelColor(int tankLayout,vec3 p) {
    return gravelSample(tankLayout,p,true).rgb;
}

vec3 reefSkin(vec3 p, vec2 uv, vec4 data, vec3 V, vec3 L,
                inout vec3 N, inout float gloss) {
    vec3 base = data.rgb;
    int kind = int(data.w + 0.5);
    vec3 dx = dFdx(p), dy = dFdy(p);
    float footprint = max(length(dx),length(dy));
    float nearby = 1.0 - smoothstep(0.009,0.031,footprint);
    float height = 0.0;
    gloss = 0.085;
    if (kind == 0) {
        int tankLayout = int(uv.x+.5);
        vec4 gravel = gravelSample(tankLayout,p,false);
        base *= gravel.rgb;
        height = gravel.a * .0054 * nearby;
        gloss = .038;
    } else if (kind == 1) {
        float lichen = reefField(p*1.73);
        float crust = reefField(p*4.4+lichen*0.87);
        float medium = reefField(p*10.6 + crust * 1.22);
        float fine = reefField(p*29.0);
        float grit = reefField(p*75.0);
        float pits = 1.0 - smoothstep(0.27,0.48,medium*0.28+fine*0.54+grit*0.18);
        float moss = smoothstep(0.51,0.77,0.26*medium+0.24*crust+0.17*N.y+0.51*lichen+0.1*(fine-0.5));
        float lime = smoothstep(0.65,0.835,fine*0.58+medium*0.42);
        float rose = smoothstep(0.53,0.71,0.76*medium + fine*0.24 - crust*0.13);
        base *= mix(vec3(1.0),vec3(0.74,1.03,0.66),moss);
        base *= mix(vec3(1.0),vec3(1.18,0.74,0.94),rose);
        base *= 0.79 + 0.31*crust + (lichen-0.5)*0.57 + (medium-0.5)*0.34 + (fine-0.5)*0.26;
        base *= (1.0 - pits*0.51 + lime*0.34 + (grit-0.5)*nearby*0.38);
        height = lichen*0.13 + crust*0.057 + medium*0.026 + (fine-pits+lime)*0.007 + 0.0034*grit*nearby;
        gloss = 0.047 + lime * 0.14;
    } else if (kind == 2 || kind == 7) {
        float polyp = reefField(p * 72.0);
        float growth = smoothstep(0.71,1.0,uv.y);
        float pores = smoothstep(0.62,0.78,polyp) * nearby;
        base *= 0.6 + uv.y*0.42;
        base = mix(base, vec3(1.0,0.92,0.81),growth * (kind==2 ? 0.59 : 0.25));
        base *= 1.0 + (polyp-0.5)*0.29 - 0.35*pores;
        height = (polyp-pores)*0.0032*nearby;
        gloss = 0.13;
    } else if (kind == 3) {
        if (dot(V,N) < 0.0) { N = -N; base *= 0.91; }
        float pores = reefField(p*64.0);
        float growth = sin(uv.y*67.0 + uv.x + 2.0*reefField(p*7.0));
        base *= 0.67 + 0.4*uv.y + 0.084*growth + 0.3*(pores-0.5)*nearby;
        base = mix(base,vec3(1.0,0.8,0.59),0.58*smoothstep(0.941,1.0,uv.y));
        height = 0.0016*growth + 0.0048*pores*nearby;
    } else if (kind == 4) {
        float rim = 1.0 - sat(dot(N,V));
        float tip = smoothstep(0.66,0.98,uv.y);
        float filaments = reefField(p*63.0);
        float wash = 0.37 + 0.45*sqrt(uv.y) + 0.17*rim;
        base = mix(base*0.47,base,wash);
        base *= 0.84 + 0.18*filaments + 0.09*sin(uv.x);
        base = mix(base,vec3(0.95,0.79,0.59),tip*(0.29+0.27*filaments));
        base *= 1.0 - 0.12*smoothstep(0.92,1.0,uv.y);
        gloss = 0.19;
    } else if (kind == 5) {
        if (dot(V,N) < 0.0) N = -N;
        float edge = abs(uv.x);
        float vein = 1.0 - smoothstep(0.0,0.135,edge);
        float rib = sin(uv.x*23.0 + uv.y*6.0);
        float light = sat(dot(-L,N));
        base *= (0.42 + 0.65*sqrt(sat(uv.y))) * (1.0 + vein*0.3 + rib*0.067*nearby + 0.34*light);
        base += vec3(0.083,0.085,0.021) * pow(sat(edge),4.0);
        height = vein*0.0015 + rib*0.00052*nearby;
        gloss = 0.099;
    } else if (kind == 8) {
        // Longitudinal bark grain follows the swept tube UVs, even around bends.
        vec2 bark = uv*vec2(61.0,7.35);
        float curl = noise2(bark*0.18) + 0.29*noise2(bark*0.73);
        float grain = noise2(bark + vec2(2.3*curl,0.0));
        float grooves = smoothstep(.49,.87,grain);
        float split = smoothstep(.67,.86,noise2(bark*vec2(2.,.66)+curl));
        float tuft = smoothstep(.55,.77,reefField(p*6.2)+0.12*N.y);
        base *= .88 + .37*grain + .26*grooves - .46*split;
        base *= mix(vec3(1.),vec3(.64,1.32,.42),tuft);
        height = .009*grain - .006*split + .011*tuft;
        gloss = .057;
    } else if (kind == 9 || kind == 11) {
        if (dot(V,N)<0.) N = -N;
        float mid = 1.-smoothstep(0.,.067,abs(uv.x));
        float branch = sin(83.*uv.y-abs(uv.x)*8.+1.2*sin(uv.y*9.));
        float veins = smoothstep(.7,1.,branch)*nearby;
        float bloom = .14*noise2(p.xy*47.)+.075*veins;
        float edge = smoothstep(.74,1.,abs(uv.x));
        float backlight = sat(-dot(L,N));
        base *= (.71 + .29*sqrt(uv.y) + bloom + .21*mid + .09*edge);
        base *= (1.+.56*backlight);
        base += vec3(.034,.041,.006)*mid;
        height = mid*.0031+veins*.00071;
        gloss = .1;
    } else if (kind == 10) {
        vec3 q = p + .081*(reefField(p*7.8)-.5)+.024*(reefField(p*21.)-.5);
        float strata = dot(q,vec3(-4.45,9.3,2.83))+1.18*reefField(p*2.76);
        float crystal = reefField(p*23.);
        float layers = noise2(vec2(strata,dot(p,vec3(1.82,.49,.63))));
        float ridge = abs(fract(strata*.64+.53*layers)-.5);
        float split = (1.-smoothstep(.023,.112,ridge))*smoothstep(.26,.79,crystal);
        float quartz = smoothstep(.68,.79,noise2(vec2(strata*.54,crystal*.22)));
        float fine = reefField(p*68.4);
        float moss = smoothstep(.56,.86,reefField(p*2.63)+.15*N.y+.27*(crystal-.5));
        base *= .73+.46*layers+.34*crystal + .26*nearby*(fine-.5) - .44*split;
        base += vec3(.21,.205,.172)*quartz*(.5+crystal);
        base *= mix(vec3(1.),vec3(.69,.91,.54),moss);
        height = .031*layers+.017*crystal-.011*split+.007*quartz+.005*fine*nearby;
        gloss = .035+.078*quartz;
    } else if (kind == 12) {
        float pad = reefField(p*18.2);
        float leaf = reefField(p*73.7);
        float buds = smoothstep(.51,.74,leaf);
        base *= .56 + .5*pad + .32*leaf + .23*buds;
        base += vec3(.075,.054,.003)*buds;
        height = .025*pad+.006*leaf+.002*buds;
        gloss = .053;
    } else if (kind == 13 || kind == 14) {
        gloss = .048;
    } else {
        // Meandering ridges on the lobes of a brain coral.
        float band = reefField(p*15.4 + reefField(p*7.5)*1.12);
        float ridge = 1.0 - smoothstep(0.028,0.164,abs(band-0.5));
        float pore = reefField(p*78.0);
        base *= 0.65 + 0.53 * ridge + 0.35*(pore-0.5)*nearby;
        height = 0.009*ridge + 0.003*pore*nearby;
        gloss = 0.12;
    }
    // Screen derivatives of the height field in the actual surface tangent frame.
    vec3 b = cross(dy,N), t = cross(N,dx);
    float det = dot(dx,b);
    vec3 grad = b*dFdx(height) + t*dFdy(height);
    vec3 slope = grad * sign(det) / max(1e-9,abs(det));
    N = normalize(N - slope * inversesqrt(1.0+dot(slope,slope)*1.4));
    if (kind > 1 && kind < 8) {
        float luminance = dot(base,vec3(0.29,0.6,0.11));
        base = mix(base,vec3(luminance),0.145) * (kind == 5 ? 0.83 : 0.91);
    }
    return clamp(base,0.0,1.0);
}
`;
