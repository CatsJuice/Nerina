// Intrinsic motion uses the measured length of each animal. Local +X points
// through the snout, +Y is dorsal. Positive yaw turns toward local +Z.
// Rows match the geometry in Fish.swift: trunk swing, caudal swing (radians),
// travelling wave number and shoulder-to-ray transition from nose to tail.
constant float4 swimmingF[16] = {
    float4(.35,.53,6.9,.76), // clownfish
    float4(.24,.58,6.2,.79), // blue tang
    float4(.18,.57,5.8,.81), // yellow tang
    float4(.17,.63,6.2,.81), // emperor
    float4(.17,.59,5.9,.80), // Moorish idol
    float4(.39,.55,7.1,.76), // chromis
    float4(.28,.62,6.5,.78), // coral beauty
    float4(.23,.56,6.9,.77), // cardinal
    float4(.57,.41,8.0,.76), // koi
    float4(.31,.53,7.4,.61), // fantail
    float4(.45,.54,7.4,.74), // neon
    float4(.14,.58,5.6,.81), // angelfish
    float4(.10,.58,5.5,.84), // discus
    float4(.35,.55,7.4,.65), // guppy
    float4(.42,.46,7.5,.64), // betta
    float4(.51,.47,7.9,.74)  // danio
};
constant float pectoralLengthF[16] = {
    .176,.213,.213,.213,.213,.213,.213,.258,
    .176,.215,.157,.231,.216,.119,.135,.143
};

inline float2 swivelF(float2 v, float angle) {
    float c;
    float s = sincos(angle,c);
    return float2(c*v.x - s*v.y, s*v.x + c*v.y);
}

inline void paddleF(thread float3 &p, thread float3 &n, float4 data, float2 uv,
                    int kind, float time, float steer, float lift, float brake,
                    float cruise, float sculling) {
    float u = uv.x, t = uv.y, side = data.y;
    // Each ray turns around its own shoulder root. The flexible tips lag the
    // leading edge, so recovery presents a narrower area than the power stroke.
    float a = 2.0*u-1.0;
    float dx = -pectoralLengthF[kind]*t*(.34+.66*sqrt(max(0.,1.-a*a))-.18*a);
    float dz = t*(.044+.002*sin(69.11504*u))+.024*sin(3.141593*t);
    float finBeat = time*(1.08+.67*sculling) + side*(.34+.87*sculling)
                  - .83*t - .70*u + .26*sin(.71*time+side);
    float inner = side*steer;
    float power = .55+.45*sat(sculling + .58*brake + .74*abs(steer));
    float sweep = sin(finBeat+.31*sin(finBeat));
    float fan = .20 + .18*sculling - .19*cruise + .58*brake
              + .39*inner + .50*power*sweep;
    fan = clamp(fan,-.12,1.05);
    float2 outboard = swivelF(float2(dx,dz),-fan);
    float feather = (.32*power*cos(finBeat)-.23*lift + .20*inner)
                  * (.49+.51*t);
    float2 elevation = swivelF(float2(outboard.x,0),feather);
    p.x += elevation.x-dx;
    p.z += side*(outboard.y-dz);
    p.y += elevation.y - .013*a*t*(1.0-sweep);
    n.xz = swivelF(n.xz,-fan*side);
    n.xy = swivelF(n.xy,feather);
}

inline void flexFinF(thread float3 &p, thread float3 &n, float4 data, float2 uv,
                     int kind, float phase, float time, float4 motion, float4 gait, float thrust) {
    float u=uv.x,t=uv.y,side=data.y;
    float steer = clamp(.43*motion.x+.16*gait.w,-1.,1.);
    float lift = clamp(motion.z,-1.,1.);
    float cruise = smoothstep(.16,1.35,gait.x);
    float brake = sat(gait.y);
    float sculling = 1.-sat(1.53*swimmingF[kind].x);
    float spread = sat(.79*brake+.49*abs(steer)+.44*(1.-cruise));
    float soft = t*t*(2.-t);
    if (data.x==13.) {
        paddleF(p,n,data,uv,kind,time,steer,lift,brake,cruise,sculling);
    } else if (data.x==14.) {
        // Pelvic threads on angelfish stream far behind the body. Their
        // free ends continue drifting after a steering correction has ended.
        float f=time*.68-4.25*t+.60*side;
        if (data.w>2.5) {
            float lag = mix(motion.x,motion.y,t);
            p.z += soft*(.049*sin(f)+.035*lag+.018*side*spread);
            p.x += soft*(.053*cos(f)+.084*(spread-.52)-.027*cruise);
            p.y += soft*(.026*sin(f-1.2)+.041*cruise-.019*brake);
        } else {
            p.z += side*t*(.021*sin(f)+.032*spread);
            p.y += .019*t*sin(f+.3) + t*(.024*cruise-.023*spread);
        }
    } else if (data.x==10.) {
        // Load the broad caudal surface near stroke reversal, then let the
        // membrane cup and straighten. The spine supplies lateral excursion.
        float fan = 2.*u-1.;
        float flutter = phase-swimmingF[kind].z-.92*t;
        float wind = sin(flutter);
        float aperture = .14*spread-.08*cruise+.093*thrust*(wind*wind-.5);
        float twist = soft*(.115*thrust*cos(flutter)+.054*steer);
        p.y *= 1.+soft*aperture;
        p.z += soft*fan*fan*(.035*thrust*wind + .018*steer);
        p.yz = swivelF(p.yz,twist);
        n.yz = swivelF(n.yz,twist);
    } else {
        float signY = data.x==11. ? 1.:-1.;
        // Dorsal and anal ribbons propel laterally compressed swimmers at
        // low speed. They work against each other to damp body roll.
        float undulation = time*(1.04+.72*sculling) - 8.2*u - 1.46*t + signY*.79;
        float sweep = (.014+.029*sculling)*sin(undulation);
        p.z += soft*(sweep+.019*steer);
        p.y += signY*soft*(.019*(spread-.51)-.012*cruise);
        p.x += soft*(.023*spread-.018*cruise);
        n.yz = swivelF(n.yz,signY*t*(.11+.16*sculling)*sin(undulation));
        if (data.w>.5 && data.w<1.5) {
            float f = time*.67-4.65*t;
            p.z += soft*(.064*sin(f)+.052*motion.y);
            p.y += soft*.039*cos(f-.74);
        }
    }
    if (data.w>1.5 && data.w<2.5) {
        // The two halves of a fantail catch the current independently.
        // Long silk-like rays carry a second, slower wave after the stroke.
        float f=phase*.63-4.7*t+7.9*u+.72*side;
        float g=time*.90-3.2*t-13.*u;
        float fold=.034*sin(f)+.016*cos(g);
        float opening = .093*(spread-.42)-.039*cruise;
        p.z += soft*(fold+side*opening);
        p.y += soft*(.016*cos(f-.5)+.009*sin(g));
        p.x += soft*(.014*cos(g)+.009*sin(f));
        n.yz = swivelF(n.yz,t*(.18*cos(f)-.11*sin(g)));
    }
}

inline void ventilateF(thread float3 &p, float4 data, float2 uv, int kind, float time) {
    float breathing = time*(kind==8 ? .66:.84)+.17*sin(.52*time);
    if (data.x==0.) {
        float gillX = kind==4 || kind==2 ? .163:.215;
        if (kind>=8) gillX = kind==11 || kind==12 ? .212:(kind==9 || kind==14 ? .306:.286);
        float gill = (p.x-gillX-2.7*(p.y+.014)*(p.y+.014))*19.;
        float opening=.5+.5*sin(breathing-1.27);
        p.z *= 1.+.077*opening*exp(-gill*gill-81.*p.y*p.y);
    } else if (data.x==2. || data.x==3.) {
        float opening=.5+.5*sin(breathing);
        float jaw=opening*opening*smoothstep(.40,.50,p.x);
        p.y -= jaw*(data.x==3. ? .003 : (data.y<0. ? .008:-.001));
    } else if (data.x==4.) {
        p.z += data.y*uv.y*.011*sin(time*.78-2.*uv.y);
        p.y += uv.y*.007*cos(time-uv.y);
    }
}

// Integrate unit tangents directly, keeping arclength through the undulation
// instead of lengthening the fish at every tail stroke. Four right-Radau
// samples integrate the articulated centerline from the trunk to the requested
// station. The last sample also gives the orientation of that cross section.
inline float3 spineArcF(float begin, float distance, float4 style, float phase,
                        float thrust, float variation, float4 motion, float4 gait,
                        thread float3 &tangent, thread float3 &side) {
    const float4 nodes=float4(.0885879595,.4094668644,.7876594618,1.);
    const float4 weights=float4(.2204622112,.3881934688,.3288443200,.0625);
    float4 x=begin+distance*nodes;
    float4 station=.5-x;
    float4 spine=saturate((station-.205)/(style.w-.205));
    float4 tail=smoothstep(style.w-.095,1.012,station);
    float4 amp=style.x*spine*spine*spine*(4.-3.*spine)+style.y*tail;
    float k=style.z*(1.06-.10*gait.z);
    float4 stroke=sin(phase-k*station);
    float recoil=(.044+.081*style.x)*sin(phase-k*.67);
    float4 skull=smoothstep(.032,.298,x);
    float4 envelope=amp*stroke + recoil*skull;

    // The snout anticipates the turn. The posterior joints still follow the
    // earlier heading, with a shorter delay at higher swimming speeds.
    float speed=smoothstep(.11,1.35,gait.x);
    float4 rear=saturate(-2.*x);
    float4 history=mix(motion.x,motion.y,smoothstep(.11,.98,rear));
    float lead=.67*motion.x+.33*clamp(gait.w,-2.6,2.6);
    float compliance=.69+.58*style.x;
    float4 turn=.151*skull*lead - (.525-.18*speed)*history*rear*(.52+.48*rear);
    float4 yaw=variation*thrust*envelope + compliance*turn;
    // Progressive compliance keeps strong reversals from kinking the tail.
    yaw *= rsqrt(1.+.233*yaw*yaw);
    float4 pitch=(.131*skull-.244*rear)*clamp(motion.z,-1.2,1.2)
               + .036*thrust*amp*sin(phase-1.44-k*station);
    float4 cy, cp;
    float4 sy=sincos(yaw,cy), sp=sincos(pitch,cp);
    float4 tx=cp*cy,tz=cp*sy;
    float3 integrated=distance*float3(dot(tx,weights),dot(sp,weights),dot(tz,weights));
    tangent=float3(tx.w,sp.w,tz.w);
    side=float3(-sy.w,0.,cy.w);
    return integrated;
}

inline void animateFish(thread float3 &p, thread float3 &N, float4 data, float2 uv,
                        float4 params, float4 motion, float4 gait) {
    int kind = clamp(int(params.x+.5),0,15);
    float4 style = swimmingF[kind];
    // Use the independent fin clock even during a glide. At a normal
    // cruise this produces roughly one ventilation cycle per second.
    float time=.65*motion.w+6.283185*params.z;
    float phase=params.y;
    float thrust=.056+.96*clamp(params.w,0.,1.50);
    float variation=.91+.18*gait.z;
    if (data.x>9.5) flexFinF(p,N,data,uv,kind,phase,time,motion,gait,thrust);
    else ventilateF(p,data,uv,kind,time);

    // Split only on posterior stations. A second small interval
    // resolves the abrupt change in stiffness during a tight turn.
    float3 tangent,side;
    float split = max(-.235,p.x);
    float3 center = spineArcF(0.,split,style,phase,thrust,variation,motion,gait,tangent,side);
    if (p.x<split)
        center += spineArcF(split,p.x-split,style,phase,thrust,variation,motion,gait,tangent,side);
    float3 dorsal=cross(side,tangent);
    p = center + p.y*dorsal + p.z*side;
    N = N.x*tangent + N.y*dorsal + N.z*side;
}

inline float bandF(float d, float radius, float w) {
    return 1.0 - smoothstep(radius-w, radius+w, abs(d));
}

inline float3 eyeF(int s, float2 q, float3 v, float3 l, float3 n, float aa) {
    // Layered limbus, pigmented iris with radial fibres, and a dark pupil.
    float r = length(q);
    float angle = atan2(q.y,q.x);
    float3 pigment = float3(1.0,0.68,0.18);
    if (s==1 || s==6) pigment = float3(0.54,0.35,0.22);
    if (s==2) pigment = float3(0.70,0.46,0.09);
    if (s==0) pigment = float3(0.98,0.33,0.055);
    if (s==7 || s==5) pigment = float3(0.59,0.69,0.70);
    if (s==3 || s==4) pigment = float3(0.34,0.405,0.44);
    if (s==8 || s==10 || s==15) pigment = float3(0.76,0.81,0.79);
    if (s==11 || s==12) pigment = float3(1.04,0.19,0.035);
    if (s==14) pigment = float3(0.21,0.49,0.67);
    float fibres = noise2(float2(angle*17.0,r*5.0));
    float3 iris = pigment * (0.86 - 0.59*q.y + (fibres-0.5)*0.96);
    iris += float3(0.06,0.09,0.10)*smoothstep(-0.37,0.62,q.x);
    iris += float3(0.126,0.119,0.10)*bandF(r-0.73,0.035,aa);
    float3 c = mix(iris,float3(0.052,0.038,0.034),smoothstep(0.81-aa,0.91+aa,r));
    float pupil = length(q-float2(0.045,0.014));
    c = mix(c,float3(0.008,0.011,0.022),bandF(pupil,s==7 ? 0.67 : 0.585,aa));
    c += float3(0.02,0.065,0.105)*smoothstep(-0.05,0.67,q.y);
    // Small corneal reflections persist when the iris is sub-pixel.
    float glint = length((q - float2(0.22,0.31)) * float2(0.86,1.25));
    c += float3(1.14,1.19,1.23)*bandF(glint,0.16,aa);
    c += float3(0.45,0.72,0.92)*bandF(length(q - float2(-0.09,0.37)),0.054,aa);
    c += powr(sat(dot(reflect(-l,n),v)),96.0)*0.68;
    return c;
}

// A guppy's spots are laid down in staggered pigment cells rather than
// screen space. Pixel footprint filtering keeps tiny spots from shimmering.
inline float rosetteF(float2 p, float seed, float aa) {
    float2 cell = p * float2(29,32);
    cell.x += floor(cell.y)*0.5;
    float rand = hash21(floor(cell)+seed*53.0);
    float2 d = fract(cell) - 0.5;
    d -= float2(rand-0.5,fract(rand*7.1)-0.5)*0.41;
    return bandF(length(d),rand*0.305+0.034,clamp(aa*31.0,0.023,0.34));
}

inline float3 riverF(int s, float2 p, float seed, float aa) {
    float x=p.x,y=p.y;
    float3 silver=float3(0.95,0.96,0.92);
    float3 coal=float3(0.027,0.032,0.051);
    float3 c;
    if (s==8) {
        // Hi and sumi islands wrap the back at irregular intervals. Do not
        // give the entire shoal the same patch boundaries.
        float2 phase = float2(17.2*seed,6.9*seed);
        float n = noise2(p*14.0+phase)-0.5;
        float fine = noise2(p*51.0+phase)-0.5;
        float j=0.076*n + 0.025*fine;
        float d1=length((p-float2(0.337,0.074))*float2(0.76,1.18))-0.089;
        float d2=length((p-float2(0.115+0.05*seed,0.070))*float2(0.92,1.05))-0.113;
        float d3=length((p-float2(-0.080+0.04*seed,0.022))*float2(0.78,0.80))-0.069;
        float d4=length((p-float2(-0.238,0.048))*float2(1.1,1.04))-0.066;
        float hi = min(min(d1,d2),min(d3,d4)) + j;
        c = mix(float3(0.99,0.97,0.89),float3(1.045,0.14+0.14*n,0.014),1.0-smoothstep(-aa-0.003,aa+0.003,hi));
        float sumi = noise2(p*float2(11.5,14.0)+phase+13.3) + 0.36*fine;
        float island = 0.70 - 0.28*smoothstep(-0.045,0.115,y);
        float black = smoothstep(island-aa*6.0,island+0.048+aa*6.0,sumi)*(1.0-smoothstep(0.20,0.33,x));
        c = mix(c,coal,black);
        c = mix(c,float3(1.0,0.71,0.60),smoothstep(0.449,0.504,x)*0.52);
    } else if (s==9) {
        float n = noise2(float2(x*9.0+seed*18.0,y*11.0+seed*5.0))-0.5;
        float d = y + 0.097 + 0.3*(x-0.22)*(x-0.22) - 0.125*n;
        float flare = length((p-float2(0.104+seed*0.056,0.113))*float2(1.45,0.8)) + 0.086*n;
        float orange = smoothstep(-0.013,0.012,min(d,flare-0.072));
        float3 gold = mix(float3(1.09,0.20,0.01),float3(1.13,0.65,0.048),sat(0.40 - 2.6*y+0.46*n));
        c = mix(float3(1.06,0.95,0.86),gold,orange);
        c += float3(0.12,0.084,0.023)*bandF(y-0.051,0.024,0.041);
    } else if (s==10) {
        // The blue stripe ends above the red peduncle. The throat stays pale.
        float d = y-0.025+0.18*x*x-0.018*x;
        c = mix(float3(0.86,0.91,0.90),float3(0.17,0.23,0.237),smoothstep(-0.061,0.035,d));
        float rear = 1.0-smoothstep(-0.02,0.084,x+0.45*y);
        c = mix(c,float3(1.21,0.026,0.052),rear*(1.0-smoothstep(-0.027,-0.016,d)));
        float shine = smoothstep(-0.246,-0.172,x)*(1.0-smoothstep(0.38,0.444,x));
        float3 electric = mix(float3(0.02,0.30,1.37),float3(0.04,1.16,1.33),smoothstep(-0.22,0.211,x));
        c = mix(c,electric,shine*bandF(d,0.018,aa+0.003));
        c += float3(0.18,0.48,0.73)*bandF(d-0.01,0.004,aa+0.001)*shine;
    } else if (s==11) {
        float u=x + 0.082*y + 0.46*y*y + 0.005*sin(y*52.0);
        float stripe = max(bandF(u-0.315,0.034,aa+0.011),bandF(u-0.098,0.046,aa+0.012));
        stripe = max(stripe,max(bandF(u+0.093,0.047,aa+0.014),bandF(u+0.263,0.031,aa+0.007)));
        c = mix(silver,float3(0.51,0.63,0.69),smoothstep(-0.191,0.19,y));
        c += float3(0.068,0.114,0.117)*bandF(y-0.012+0.30*x*x,0.048,0.032);
        c = mix(c,float3(0.98,0.59,0.21),smoothstep(0.056,0.205,y)*smoothstep(0.137,0.316,x));
        c = mix(c,coal,stripe*0.96);
    } else if (s==12) {
        float noise = noise2(p*13.0+seed*8.3);
        float eddy = noise2(p*29.0 + seed*31.6);
        float w = y*148.0+2.44*sin(x*20.0+8.2*y)+7.5*noise+2.8*eddy+0.65*sin(x*67.0-25.0*y);
        float softness = min(0.90,aa*114.0);
        float ribbon = smoothstep(-0.11-softness,0.30+softness,sin(w)+0.98*(eddy-0.5));
        float3 red = mix(float3(0.91,0.081,0.023),float3(1.13,0.44,0.071),noise);
        float3 turquoise = mix(float3(0.013,0.41,0.53),float3(0.16,1.02,0.88),sat(noise+0.20));
        c = mix(red,turquoise,ribbon);
        float bars = powr(sat(sin(64.0*x+1.5*y+0.75*noise)),2.5);
        c *= 1.0 - bars*0.276;
        float d = length((p-float2(0.055,0.014))*float2(1.0,1.08));
        c *= 1.0 - 0.43*smoothstep(0.303,0.384,d);
        c = mix(c,coal,0.59*bandF(x-0.339+0.06*y,0.023,aa+0.011));
    } else if (s==13) {
        float n=noise2(p*21.0+seed*37.0);
        float3 peacock = mix(float3(0.023,0.093,0.36),float3(0.01,1.04,0.92),n);
        float3 orange = mix(float3(1.04,0.123,0.017),float3(1.06,0.84,0.064),n);
        c = mix(peacock,orange,smoothstep(0.0,0.11,n+0.18*sin(30.0*x)-0.56));
        c = mix(c,coal,rosetteF(p,seed,aa)*(1.0-smoothstep(0.1,0.243,x)));
        c = mix(c,float3(0.81,0.85,0.71),smoothstep(0.253,0.42,x));
    } else if (s==14) {
        float n = noise2(p*14.0+seed*17.0);
        float3 lapis = mix(float3(0.040,0.031,0.34),float3(0.006,0.67,0.96),n);
        c = mix(lapis,float3(0.63,0.009,0.077),smoothstep(-0.02,0.108,0.001-y+n*0.075));
        c = mix(c,float3(0.076,0.029,0.084),smoothstep(0.273,0.423,x));
        c += float3(0.02,0.255,0.31)*bandF(x-0.311-3.0*y*y,0.007,aa+0.004);
    } else {
        float d = y - 0.004 + 0.007*sin(10.0*x) - 0.009*smoothstep(0.13,0.29,x);
        float f = sin(d*193.0+seed*0.46);
        float soft = min(1.0,aa*160.0);
        c = mix(float3(0.033,0.086,0.23),float3(0.99,0.82,0.42),smoothstep(-0.13-soft,0.38+soft,f));
        c = mix(c,silver,smoothstep(0.258,0.395,x)*0.78);
        c += float3(0.025,0.126,0.22)*bandF(d,0.033,0.056);
    }
    return c;
}

// Bands are defined in the same continuous coordinates for body, dorsal,
// anal fin, and caudal peduncle. No seams where a membrane joins the skin.
inline float3 liveryF(int s, float2 p, float seed, float aa) {
    float x=p.x, y=p.y;
    float3 ink = float3(0.017,0.018,0.034);
    float3 ivory = float3(1.02,1.02,0.995);
    float3 c;
    if (s == 0) {
        float3 amber = mix(float3(1.04,0.25,0.015),float3(1.06,0.51,0.038),sat(0.50+seed*0.3-2.7*y));
        float j = (seed-0.5)*0.031;
        float b1 = abs(x - 0.257 + 0.22*y - j + 0.013*cos(18.0*y)) - 0.034;
        float b2 = abs(x - 0.003 - 0.048*exp(-210.0*y*y) + 0.013*sin(y*29.0) - j) - (0.038 + 0.018*cos(y*21.0));
        float b3 = abs(x + 0.247 + 0.11*y + j*0.6) - 0.021;
        float d = min(min(b1,b2),b3);
        c = mix(amber,ink,1.0-smoothstep(0.012-aa,0.014+aa,d));
        c = mix(c,ivory,1.0-smoothstep(-aa,aa,d));
        c *= 1.0-0.18*smoothstep(0.032,0.128,y)*smoothstep(0.14,0.32,x);
    } else if (s == 1) {
        float3 blue = mix(float3(0.028,0.115,1.01),float3(0.046,0.69,1.10),sat(0.34-2.8*y+seed*0.22));
        float3 dark = float3(0.012,0.016,0.067);
        float wave = 0.019+0.033*sin(12.7*x+1.1);
        float upper = 0.165-0.70*x*x;
        float belt = smoothstep(wave-aa,wave+aa,y)*(1.0-smoothstep(upper-aa,upper+aa,y));
        float oval = length(float2((x-0.042)/0.120,(y-0.083-0.06*x)/0.043));
        belt *= smoothstep(0.93-aa*16.0,1.03+aa*16.0,oval);
        belt = max(belt,bandF(y-0.103+0.39*(x-0.20),0.013,aa)*smoothstep(0.20,0.31,x));
        belt = max(belt,bandF(y-0.013-0.28*(x+0.24),0.049,aa)*(1.0-smoothstep(-0.18,-0.08,x)));
        c = mix(blue,dark,belt);
        c = mix(c,float3(1.05,0.86,0.035),smoothstep(-aa,aa,-x-0.16-2.75*abs(y+0.008)));
        c += float3(0.12,0.14,0.13)*smoothstep(0.395,0.50,x);
    } else if (s == 2) {
        float ridge = 0.5 + 0.5*sin(141.0*x + 8.0*sin(12.0*y) + seed);
        c = mix(float3(1.04,0.74,0.008),float3(1.05,1.0,0.12),sat(0.47-1.8*y+ridge*0.27));
        c += float3(0.01,0.03,0.17)*bandF(y-0.017+0.22*x*x,0.013,aa+0.019);
        c = mix(c,ivory,bandF(length(float2((x+0.235)*0.23,y+0.002)),0.008,aa));
    } else if (s == 3) {
        float3 blue = float3(0.035,0.25,0.82);
        float3 gold = float3(1.03,0.84,0.085);
        float h = y + 0.24*x + 0.027*sin(7.5*x + 0.8 - y*4.2) + y*x*0.61;
        float stripe = sin(h*169.0 + 1.45*seed);
        float soft = min(1.0,aa*180.0);
        c = mix(blue,gold,smoothstep(-0.01-soft,0.18+soft,stripe));
        float d = x - 0.247 - 0.06*y + 1.24*y*y;
        c = mix(c,float3(0.034,0.09,0.25),smoothstep(-0.085,-0.052,d));
        c = mix(c,float3(0.42,0.88,1.00),bandF(d+0.067,0.009,aa));
        c = mix(c,ivory,smoothstep(-aa,aa,d+0.004));
        float eyeBand = y - 0.084 + 0.72*(x-0.326) - 1.9*(x-0.31)*(x-0.31);
        float mask = max(abs(eyeBand)-0.065,0.284-0.54*y-x);
        c = mix(c,float3(0.36,0.79,1.0),1.0-smoothstep(0.012-aa,0.012+aa,mask));
        c = mix(c,ink,1.0-smoothstep(-aa,aa,mask));
        c = mix(c,gold,smoothstep(0.242,0.282,y));
        c = mix(c,float3(0.017,0.10,0.29),1.0-smoothstep(-0.218,-0.158,y-0.23*x));
    } else if (s == 4) {
        float black1 = x - 0.25 + y*0.17 + 0.36*y*y;
        float black2 = x + 0.098 - 0.19*y + 0.85*y*y;
        float3 yellow = float3(1.01,0.83,0.052);
        c = mix(ivory,yellow,1.0-smoothstep(0.133,0.21,x-0.30*y));
        c = mix(c,ink,max(bandF(black1,0.075,aa),bandF(black2,0.086,aa)));
        c = mix(c,ivory,smoothstep(0.193,0.311,y));
        c = mix(c,float3(1.03,0.60,0.055),bandF(length(float2(x-0.401,1.4*(y+0.088))),0.040,aa));
        c = mix(c,ink,smoothstep(0.445,0.466,x));
    } else if (s == 5) {
        float3 sky = mix(float3(0.019,0.56,0.69),float3(0.33,0.96,0.77),sat(seed+0.24));
        c = mix(sky,float3(0.82,0.94,0.99),1.0-smoothstep(-0.133,0.03,y));
        c += float3(-0.08,0.03,0.23)*bandF(y - 0.047 - x*0.08,0.025,0.024);
        c = mix(c,float3(0.084,0.32,0.40),bandF(y-0.006,0.017,aa)*(1.0-smoothstep(-0.26,-0.20,x)));
    } else if (s == 6) {
        float3 blue = mix(float3(0.043,0.029,0.35),float3(0.17,0.16,1.01),sat(0.61 - 2.0*y + 0.22*seed));
        float3 flame = mix(float3(1.01,0.52,0.038),float3(0.99,0.14,0.019),sat(0.53+y*3.9));
        float d = length(float2((x-0.054)/0.29,(y+0.022)/0.199));
        float grooves = sin(128.0*x + 0.89*sin(25.0*y+seed) + 0.44*sin(33.0*x + 61.0*y));
        float bars = smoothstep(0.35-aa*90.0,0.82+aa*90.0,grooves)*smoothstep(-0.14,0.064,y);
        c = mix(flame,blue,sat(smoothstep(0.61,1.04,d)+bars));
        c += float3(0,0.14,0.27)*bandF(y-0.07,0.005,aa)*smoothstep(0.24,0.33,x);
    } else {
        float a = bandF(x-0.336+0.28*y,0.041,aa);
        float b = bandF(x-0.115+0.13*y-0.40*y*y,0.048,aa);
        float d = bandF(x+0.126-0.08*y+0.27*y*y,0.048,aa);
        c = mix(float3(0.83,0.84,0.81),ink,max(max(a,b),d));
        float2 cell = p*30.0;
        cell.x += 0.5*floor(cell.y);
        float pulse = hash21(floor(cell));
        float spot = length(fract(cell)-0.5);
        float fleck = bandF(spot,0.10+0.105*pulse,min(0.36,aa*29.0));
        c = mix(c,float3(1.14,1.15,1.22),fleck*smoothstep(0.19,0.27,pulse));
    }
    return c;
}

float4 fishSkin(int species, float3 p, float3 localN, float2 uv, float4 data, float seed,
                float3 V, float3 L, thread float3 &N, thread float &gloss) {
    float aa = clamp(max(fwidth(p.x),fwidth(p.y))*0.56,0.00025,0.018);
    float du = max(0.0005,fwidth(uv.x));
    float dv = max(0.0005,fwidth(uv.y));
    float3 dark = float3(0.013,0.019,0.034);
    int part = int(data.x + 0.5);
    gloss = 0.21;
    if (part==1) {
        gloss = 0.57;
        return float4(eyeF(species,uv,V,L,N,clamp(0.48*max(du,dv),0.012,0.38)),1.0);
    }
    if (part==3) {
        gloss = 0.015;
        return float4(0.077,0.035,0.032,1.0);
    }
    // A little chromatophore-scale variation breaks up otherwise perfectly
    // regular bands without swimming across the animal as it turns.
    seed = fract(abs(seed)+0.003);
    float grain = noise2(p.xy*152.0+seed*23.0)-0.5;
    float2 coords = p.xy + grain*0.003;
    float3 c = species<8 ? liveryF(species,coords,seed,aa) : riverF(species,coords,seed,aa);
    if (part==4) return float4(0.99,0.75,0.56,1.0);
    if (part==2) {
        c = mix(c,float3(0.85,0.45,0.32),0.19);
        return float4(c*(0.80 + 0.12*data.y),1.0);
    }
    if (part >= 10) {
        // Rib splitting and directional translucency of the fin membranes.
        float t = uv.y;
        float u = uv.x;
        float e = min(0.19,0.64*dv+0.005);
        float rayFreq = data.z;
        float s = (u + sin(3.14*t)*0.005)*rayFreq;
        float focus = 1.0-smoothstep(0.20,0.86,du*rayFreq);
        float rib = 0.5+0.5*cos(s*6.283185);
        float splitRib = 0.5+0.5*cos(s*12.56637);
        float strength = mix(rib*rib,splitRib*splitRib,smoothstep(0.59,0.96,t)*0.62);
        float tip = smoothstep(0.89-e,0.99+e,t);
        float alpha = 0.95 - 0.16*t;
        if (species < 8 && (part == 13 || part == 14)) {
            alpha = 0.62 - t*0.22;
            if (species==0) {
                c = float3(1.03,0.38,0.024);
                alpha = 0.83;
            } else if (species==1) {
                c = mix(float3(0.028,0.21,0.80),float3(1.03,0.81,0.041),smoothstep(0.54,0.66,t));
                alpha = 0.70;
            } else if (species==2) {
                c = float3(1.0,0.94,0.17);
            } else if (species==3 || species==6) {
                c = mix(float3(0.054,0.099,0.53),float3(0.13,0.69,1.0),t);
            } else if (species==4 || species==5) {
                c = float3(0.61,0.84,0.86);
                alpha = 0.24;
            } else {
                c = part==14 ? dark : float3(0.77,0.80,0.78);
                alpha = part==14 ? 0.82:0.27;
            }
        }
        if (species==0) {
            bool endFin = part==10 || part==13;
            float d = endFin ? max(t, abs(2.0*u-1.0)*(0.65+0.35*t)) : t;
            if (part==13) d=t;
            c = mix(c,dark,smoothstep(0.70-e,0.74+e,d));
            c = mix(c,float3(1.05,0.91,0.77),smoothstep(0.937-e,0.97+e,d));
            alpha += 0.10;
        } else if (species==1 && part!=13 && part!=14) {
            float h = part==10 ? abs(2.0*u-1.0):t;
            if (part==10) c = float3(1.07,0.86,0.021);
            c = mix(c,dark,smoothstep(0.70-e,0.74+e,h));
            c = mix(c,float3(0.16,0.51,1.08),smoothstep(0.955-e,0.972+e,h));
        } else if (species==2) {
            alpha -= 0.21*t*t;
            c = mix(c,float3(1.0,0.93,0.56),tip*0.59);
        } else if (species==3 && part==10) {
            c = float3(1.06,0.82,0.029);
        } else if (species==4 && part==10) {
            c = mix(dark,float3(0.98,0.99,0.97),tip);
        } else if (species==4 && data.w>0.5) {
            c = float3(1.02,1.03,1.02);
            alpha = 0.98;
        } else if (species==5) {
            alpha *= 0.69 - 0.27*t;
        } else if (species==6 && part<=12) {
            c = mix(c,float3(0.13,0.51,1.10),tip);
        } else if (species==7 && part!=13) {
            float dots = length(fract(p.xy*29.0+float2(0.44,0.3))-0.5);
            float spots = bandF(dots,0.168,min(0.26,aa*29.0));
            c = mix(dark,float3(1.06,1.08,1.10),spots);
            alpha = 0.88 - 0.44*bandF(u-0.5,0.18,0.03);
        }
        // Fin-specific color and opacity. Silky tails still have firmer,
        // more strongly pigmented leading rays and a thin transparent fringe.
        if (species==8) {
            float stain = noise2(float2(u*7.0+seed*5.0,t*3.0));
            c = mix(float3(1.04,0.97,0.88),float3(1.05,0.24,0.037),smoothstep(0.5,0.72,stain-0.39*t));
            c *= 1.0-0.73*smoothstep(0.68,0.77,stain)*bandF(t-0.48,0.2,0.09);
            alpha = 0.78-0.35*t;
        } else if (species==9) {
            float d = t + 0.23*sin(u*8.0+seed*11.0) + 0.14*sin(u*18.0);
            c = mix(float3(1.13,0.34,0.028),float3(1.09,0.97,0.89),smoothstep(0.42,0.66,d));
            c += float3(0.09,0.18,0.05)*strength;
            alpha = 0.89-0.53*t*t;
        } else if (species==10) {
            c = float3(0.64,0.85,0.93);
            if (part==10) c=mix(c,float3(1.08,0.068,0.09),1.0-smoothstep(0.0,0.53,t));
            alpha = 0.31-0.13*t;
        } else if (species==11) {
            if (part==10) {
                float lace=0.5+0.5*sin(t*61.0 + 1.6*cos(u*8.0)+0.75*sin(u*37.0));
                c = mix(float3(0.15,0.22,0.24),float3(0.82,0.91,0.92),lace);
                alpha = 0.65-0.32*t;
            } else if (part==13 || part==14) {
                c = float3(1.06,0.93,0.73);
                alpha = part==14 ? 0.93:0.21;
            } else {
                float border = 1.0-smoothstep(0.04,0.33,u);
                float ridges = sin(p.y*94.0+1.60*sin(31.0*p.x));
                c = mix(c,dark,0.48*smoothstep(0.21,0.54,abs(p.y)) + border*0.40);
                c += float3(0.12,0.17,0.21)*ridges*(1.0-border)*t;
                alpha = 0.88-0.36*t+border*0.42;
            }
        } else if (species==12) {
            if(part==10 || part==13) {
                c = mix(float3(0.55,0.72,0.73),float3(1.03,0.59,0.32),0.4+0.32*strength);
                alpha = part==13 ? 0.26:0.54;
            } else {
                c = mix(c,float3(0.03,0.10,0.14),bandF(t-0.81,0.058,0.04));
                c = mix(c,float3(0.05,0.94,0.84),tip);
            }
        } else if (species==13) {
            float d = 0.52+0.23*sin(13.0*u + 1.8*t)+0.15*sin(34.0*u+seed*23.0);
            c = mix(float3(1.11,0.11,0.012),float3(1.10,0.79,0.031),d);
            c = mix(c,dark,rosetteF(p.xy+float2(0.04*u,0.02*t),seed,aa));
            c = mix(c,dark,tip*0.77);
            alpha = 0.87;
        } else if (species==14) {
            float stream = 0.5+0.5*cos(14.0*u + 1.05*sin(8.0*t+seed*4.0));
            float stripe = 0.5+0.5*sin(s*6.283-0.6*t);
            float3 scarlet = mix(float3(0.52,0.007,0.055),float3(1.16,0.035,0.055),stream);
            float3 cobalt = mix(float3(0.027,0.041,0.46),float3(0.028,0.80,1.18),0.28+0.72*stripe);
            float f = t - stream*0.22 + 0.1*cos(21.0*u);
            float h = part==12 || part==14 ? 0.07:(part==11 ? 0.51:0.32);
            c = mix(cobalt,scarlet,smoothstep(h-0.047,h+0.035,f));
            c = mix(c,cobalt,0.71*smoothstep(0.74,0.96,t));
            c += float3(0.037,0.28,0.42)*strength*focus;
            alpha = 0.96-0.29*t;
        } else if (species==15) {
            c = mix(c,float3(1.0,0.77,0.33),0.36);
            alpha = 0.62-0.38*t;
        }
        if (species>=13 && part==13) {
            c = float3(0.81,0.84,0.82);
            alpha = 0.23;
        }
        if (species == 8 && part == 13) alpha *= 0.74;
        float ray = (strength - 0.35)*focus;
        if (species==4 && (part==11 || part==12)) ray*=1.0-smoothstep(0.218,0.316,p.y);
        if (species==3 && part==12) c=mix(c,float3(0.08,0.77,1.0),tip);
        if (species==2) ray*=0.52;
        float baseTone = 0.86 + 0.15*t;
        if (part==11) baseTone += 0.09;
        if (part==12) baseTone -= 0.096;
        c *= baseTone;
        c += float3(0.044,0.071,0.093)*tip;
        c *= 1.0 + ray*0.19;
        c += (0.068*ray + 0.035*grain);
        alpha += ray*0.16;
        float opacityAtRoot = species>=8 && part==13 ? 0.46:0.98;
        alpha = mix(opacityAtRoot,alpha,smoothstep(0.0,0.51,t));
        if (part==10) alpha-=0.096*tip;
        if (part==13) alpha*=0.83;
        gloss = 0.08 + 0.085*focus*strength;
        return float4(max(c,float3(0.0)),sat(alpha));
    }

    // Scale sockets form overlapping rows. Attenuate the pattern before it
    // drops below a pixel, retaining only the broad iridescent lobe at distance.
    float x=p.x, y=p.y;
    float gillX = species==4 || species==2 ? 0.163 : 0.215;
    if (species>=8) {
        gillX = species==11 || species==12 ? 0.212:(species==9 || species==14 ? 0.306:0.286);
    }
    float crease = x-gillX - 3.1*(y+0.015)*(y+0.015);
    float flanks = (1.0-smoothstep(-0.025,0.0,crease)) * smoothstep(0.015,0.065,abs(p.z));
    float count = (species==5 || species==7) ? 35.0 : (species==3 || species==2 ? 57.0:45.0);
    if (species==8 || species==9 || species==14) count = 34.0;
    if (species==10 || species==15) count = 38.0;
    float visible = flanks*(1.0-smoothstep(0.10,0.37,aa*count));
    float3 H = normalize(L+V);
    float sparkle = powr(sat(dot(H,N)),12.0);
    if (visible>0.0) {
        float2 q = float2(x*0.89,y - 0.028 + 0.33*x*x + uv.y*0.062)*count;
        q.x += floor(q.y)*0.5;
        float2 cell = fract(q)-0.5;
        float rand = hash21(floor(q)+seed);
        float edge = cell.x + 0.32-1.57*cell.y*cell.y;
        float bevel = max(0.036,aa*count);
        float groove = bandF(edge,0.049,bevel);
        float lip = bandF(edge-0.133,0.077,bevel);
        float flash = sat(0.18+sparkle*1.5) * rand*rand;
        c *= 1.0+visible*(0.106*(rand-0.5)-0.157*groove+0.067*lip);
        c += float3(0.23,0.28,0.34)*lip*flash*visible;
        if (species==8 || species==9 || species==14) {
            float3 glint = species==14 ? float3(0.036,0.53,0.78):float3(0.34,0.215,0.082);
            c += glint*visible*lip*(0.22 + rand*0.46);
            c *= 1.0-visible*groove*0.10;
        }
        gloss += visible*(0.23*flash + 0.06*lip);
    }
    // Gill cover bevel, cheek and lateral sensory line.
    float cheek = (1.0-smoothstep(0.090,0.145,abs(y+0.01)))*smoothstep(0.4,0.84,abs(localN.z));
    c *= 1.0-cheek*0.32*bandF(crease,0.0028,aa+0.0016);
    c += float3(0.085,0.090,0.104)*cheek*bandF(crease-0.008,0.003,aa+0.003);
    c += float3(0.07,0.08,0.096)*flanks*bandF(y-0.039+0.67*x*x,0.0014,aa+0.001);
    // The orbit sits in a shallow dark socket with a raised bony brow.
    float2 socket = p.xy - data.yz;
    float orbit = length(socket*float2(1.06,1.0)) - data.w;
    c *= 1.0 - 0.31 * bandF(orbit,0.005,aa+0.006);
    c += float3(0.096,0.086,0.071)*bandF(orbit-0.01,0.002,aa+0.003)*smoothstep(-0.015,0.022,socket.y);
    float nostril = length((socket - float2(0.068,-0.026))*float2(0.80,1.0));
    c *= 1.0-0.42*bandF(nostril,0.0045,aa+0.001);
    float root = length((p.xy-float2(gillX-0.056,-0.045))*float2(0.83,1.0));
    c *= 1.0-0.21*(1.0-smoothstep(0.016,0.064,root));
    float dorsal = smoothstep(0.16,0.97,uv.y);
    float belly = 1.0-smoothstep(-1.0,-0.23,uv.y);
    // Longitudinal muscle contour and uneven chromatophore density.
    float band = 0.5 + 0.5*cos(uv.y*5.7-1.1);
    float depth = noise2(float2(x*19.0,y*24.0) + seed*13.0)-0.5;
    c *= 1.0 - 0.20*dorsal + grain*0.056 + depth*0.059;
    c *= 0.92 + 0.135*band;
    c *= 1.0-0.135*bandF(crease+0.014,0.014,0.024)*cheek;
    c *= 1.0-0.16*bandF(root,0.052,0.060)*(1.0-smoothstep(-0.016,0.068,y));
    c += float3(0.05,0.089,0.104)*cheek*bandF(crease-0.046,0.016,0.036);
    c = mix(c,float3(0.97,0.93,0.83),belly*(species==5 ? 0.58:0.18));
    float rim = 1.0-abs(dot(V,N));
    float iridescence = (0.06 + 0.13*sparkle + 0.29*rim*rim)*flanks;
    float3 sheen = mix(float3(0.37,0.76,1.0),float3(0.74,0.46,0.98),0.5+0.5*sin(dot(H,N)*10.0+seed));
    c += sheen * iridescence*(species==5 ? 1.28:0.53);
    return float4(max(c,float3(0)),1.0);
}
