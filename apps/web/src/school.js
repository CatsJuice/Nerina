// Port of shared/Core/School.swift. Distances are in tank coordinates,
// time is in seconds and all angular quantities are in radians.
const { min, max, abs, sin, cos, exp, sqrt, atan2, PI } = Math;
const TAU = 2 * PI;
const LIFT = 11.37 * 9 / 16 - 2.65 - 2.54;
const clamp = (x, limit) => min(limit, max(-limit, x));
const saturate = x => min(1, max(0, x));
function ease(x) {
  const t = saturate(x);
  return t * t * (3 - 2 * t);
}
function filter(a, b, rate, dt) {
  return a + (b - a) * (1 - exp(-rate * dt));
}
function swimHeight(y, level, depthOffset) {
  const rise = LIFT * ease((y + 1.17) / 2.42);
  const surface = (level - (2.23 + LIFT)) * ease((y - 0.08) / 1.26);
  return y + rise + surface + depthOffset * (1.38 + LIFT * 0.25);
}

const species = [
  [1.02, 0.55, -0.50, 0.30, 2.28, 0.42, 0.76, 0.38, 1.80], // ocellaris
  [1.46, 0.82, 0.50, 0.31, 1.75, 0.08, 0.57, 0.68, 1.19],
  [1.13, 0.74, 0.05, 0.39, 1.88, 0.16, 0.57, 0.58, 1.33],
  [1.68, 0.59, 0.28, 0.36, 1.51, 0.20, 0.37, 0.28, 1.02],
  [1.21, 0.64, 0.65, 0.61, 1.78, 0.18, 0.53, 0.47, 1.30],
  [0.54, 0.83, 1.05, 0.27, 2.89, 0.15, 0.84, 1.18, 2.44],
  [1.04, 0.63, -0.65, 0.33, 2.16, 0.36, 0.63, 0.34, 1.74],
  [0.83, 0.38, -0.90, 0.36, 2.07, 0.67, 0.83, 0.86, 1.62],
  [1.87, 0.73, -0.32, 0.26, 1.45, 0.08, 0.49, 0.53, 1.12], // koi
  [1.23, 0.48, -0.18, 0.36, 1.74, 0.32, 0.55, 0.48, 1.37],
  [0.64, 0.88, 0.89, 0.25, 3.09, 0.19, 0.92, 1.37, 2.58], // neon tetra
  [1.18, 0.45, 0.34, 0.69, 1.69, 0.49, 0.47, 0.48, 1.06], // angelfish
  [1.23, 0.40, 0.06, 0.44, 1.58, 0.53, 0.44, 0.50, 0.99], // discus
  [0.78, 0.76, -0.53, 0.27, 2.96, 0.39, 1.00, 0.47, 2.34],
  [1.25, 0.37, 0.38, 0.39, 1.91, 0.61, 0.68, 0.11, 1.31], // betta
  [0.63, 0.92, 1.18, 0.22, 3.23, 0.06, 0.93, 1.24, 2.72],

].map(([length, speed, depth, height, agility, hover, burst, school, hz]) =>
  ({ length, speed, depth, height, agility, hover, burst, school, hz }));

const starts = [
  [[1.22,-0.78,2], [2.35,-1.16,1.55], [-3.13,0.18,-0.66], [-1.78,-1.12,0.62]],
  [[-1.81,1.15,1.12], [3.58,-0.15,-0.48]],
  [[2.16,0.65,0.4], [-3.12,-1.12,0.42], [0.04,0.24,1.13]],
  [[-0.89,-0.16,1.24]],
  [[3.85,1.48,-0.63], [-3.44,0.04,0.27]],
  [[-0.22,1.86,-0.7], [0.55,1.51,-0.52], [1.35,1.84,-0.99], [0.72,2.1,0.36],
   [1.43,1.39,0.1], [-0.23,1.13,-0.8], [-1.17,1.98,-0.48], [-0.62,1.55,-0.35], [-2.25,2.04,-0.27], [2.3,1.78,0.82], [-1.38,1.66,0.54], [0.38,0.96,-0.99]],
  [[-3.98,1.31,0.82], [3.52,-1.24,0.62]],
  [[-1.26,-1.33,-0.33], [-0.26,-1.13,0.29], [1.08,-1.29,-0.05], [1.95,-0.76,0.34], [0.58,-0.61,-0.55]],
  [[-1.86,-0.38,0.67], [2.92,0.58,0.43]],
  [[-3.58,0.78,0.52], [2.55,-0.66,1.11], [-0.12,0.78,0.73]],
  [[-1.7,1.27,0.35], [-0.96,1.44,0.53], [-0.31,1.18,0.42], [0.43,1.48,0.04],
   [0.89,1.07,0.12], [1.57,1.44,0.64], [1.12,1.68,0.07], [0.15,0.88,1.1], [1.79,0.85,0.23], [2.37,1.22,-0.32]],
  [[-2.38,0.44,1.32], [-3.65,0.89,0.85], [3.91,0.15,0.64]],
  [[1.66,-0.17,1.12], [2.95,0.39,1.25]],
  [[-0.96,-0.71,1.29], [-0.1,-0.99,0.77], [0.63,-0.55,1.17], [-1.37,-1.22,1.3]],
  [[-0.54,0.15,1.23]],
  [[3.19,1.36,0.33], [3.95,1.3,0.66], [4.56,0.97,0.42], [-1,1.58,0.73], [-1.79,1.39,0.75], [0.16,1.27,0.65], [0.65,1.47,0.84], [1.31,1.58,0.82], [-0.53,1.23,0.77]]
];

// Match Swift's unsigned 64-bit LCG. Each swimmer owns its stream, so editing
// a species count doesn't disturb the decisions of the rest of the school.
class FishRandom {
  constructor(seed, kind, index) {
    this.state = BigInt(seed) + BigInt(kind * 37 + index + 91) * 0x9e3779b97f4a7c15n;
  }
  next() {
    this.state = BigInt.asUintN(64, this.state * 6364136223846793005n + 1442695040888963407n);
    return Number(this.state >> 40n) / 16777216;
  }
  signed() { return this.next() * 2 - 1; }
}

function makeFish(s, kind, index, floor) {
  const sp = species[kind];
  const rng = new FishRandom(s.seed, kind, index);
  let x = rng.signed() * 4.37;
  let y = sp.depth + rng.signed() * 0.89;
  let z = rng.signed() * 1.15 + 0.23;
  let facing = x < 0;
  if (index < starts[kind].length) {
    [x, y, z] = starts[kind][index];
    facing = kind === 5 || kind === 10 || x < 0;
    if (kind === 9 && index > 0) facing = !facing;
    if (s.layout === 0 && (kind === 3 || kind === 0 && index === 1 || kind === 2 && index === 0)) {
      facing = !facing;
    }
  }
  const heading = (facing ? 0 : PI) + rng.signed() * 0.28;
  const size = index === 0 ? 1 : 0.68 + 0.26 * rng.next();
  const body = sp.length * size * s.sizes[kind];
  const extent = body * sp.height;
  const ceiling = s.level - extent - 0.09;
  const radius = body * 0.56 + 0.046;
  x = clamp(x, 5.57 - radius);
  z = clamp(z, 1.98 - radius);
  const ground = floor ? floor(x, z) : -2.26;
  y = min(ceiling, max(ground + extent + 0.072, swimHeight(y, s.level, s.depths[kind])));
  const bias = rng.next(), character = rng.next(), rate = 0.83 + 0.32 * rng.next();
  const pitch = rng.signed() * 0.102;
  const phase = TAU * rng.next(), breathing = TAU * rng.next();
  const timeLeft = 0.17 + 1.42 * rng.next();
  const speed = sp.speed * rate * s.paces[kind] * (0.49 + 0.55 * rng.next());
  return {
    kind, index, size, bias, character, rate, rng, x, y, z, heading, pitch, phase,
    breathing, speed, timeLeft, body, ceiling, radius,
    vx: cos(heading) * cos(pitch) * speed, vy: sin(pitch) * speed, vz: sin(heading) * cos(pitch) * speed,
    stroke: 'cruise', cruise: 1, drive: 0.61, braking: 0,
    wander: rng.signed() * 0.42, altitude: rng.signed() * 0.6, goalY: y, floorAhead: ground,
    pitchRate: 0, turn: 0, steering: 0, turnHistory: 0, delayedTurn: 0, bank: 0, bankRate: 0,
    commitment: 0, escapeX: 0, escapeZ: 0, turnSign: 0,
    // Cached social forces. Scalar components avoid allocating vectors in the pair loop.
    weight: 0, centerX: 0, centerY: 0, centerZ: 0, alignX: 0, alignZ: 0, sepX: 0, sepY: 0, sepZ: 0
  };
}

function chooseStroke(f, sp) {
  const r = f.rng;
  if (f.stroke === 'kick') {
    f.stroke = 'glide';
    f.timeLeft = 0.27 + r.next() * (0.26 + 0.64 * sp.burst);
  } else if (f.stroke === 'station') {
    f.stroke = 'kick';
    f.timeLeft = 0.24 + 0.45 * r.next();
  } else {
    const choice = r.next();
    if (choice < sp.hover * (0.66 + 0.51 * f.character)) {
      f.stroke = 'station';
      f.timeLeft = 0.44 + r.next() * (0.66 + 1.86 * sp.hover);
    } else if (choice > 1 - sp.burst * 0.57) {
      f.stroke = 'kick';
      f.timeLeft = 0.19 + 0.41 * r.next();
    } else {
      f.stroke = 'cruise';
      f.timeLeft = 0.63 + r.next() * (2.05 - 0.79 * sp.burst);
    }
  }
  f.cruise = 0.82 + 0.39 * r.next();
  f.wander = r.signed() * (0.32 + 0.49 * sp.burst);
  f.altitude = r.signed() * (0.46 + 0.26 * f.character);
}

// Observe each pair once at 15 Hz. Schoolmates share alignment and centre
// information. All fish separate according to predicted closest approach.
function observe(fish) {
  for (const f of fish) {
    f.weight = f.centerX = f.centerY = f.centerZ = f.alignX = f.alignZ = 0;
    f.sepX = f.sepY = f.sepZ = 0;
  }
  for (let i = 0; i < fish.length; ++i) {
    const a = fish[i];
    for (let j = i + 1; j < fish.length; ++j) {
      const b = fish[j];
      const x = b.x - a.x, y = b.y - a.y, z = b.z - a.z;
      const d2 = x*x + y*y + z*z;
      if (d2 > 13) continue;
      if (a.kind === b.kind) {
        const w = max(0, 1 - d2 * 0.079);
        a.weight += w; b.weight += w;
        a.centerX += w*x; a.centerY += w*y; a.centerZ += w*z;
        b.centerX -= w*x; b.centerY -= w*y; b.centerZ -= w*z;
        a.alignX += b.vx*w; a.alignZ += b.vz*w;
        b.alignX += a.vx*w; b.alignZ += a.vz*w;
      }
      const big = ease((min(a.body, b.body) - 0.6) * 2.2);
      const gap = 0.17 + (0.34 + 0.155 * big) * (a.body + b.body);
      const range = gap + 0.75;
      if (d2 > range * range) continue;
      const vx = b.vx - a.vx, vy = b.vy - a.vy, vz = b.vz - a.vz;
      const t = min(0.42 + 0.30 * big, max(0, -(x*vx + y*vy + z*vz) / (0.09 + vx*vx + vy*vy + vz*vz)));
      const nx = x + vx*t, ny = y + vy*t, nz = z + vz*t;
      const near2 = nx*nx + ny*ny + (1 - 0.40 * big) * nz*nz;
      if (near2 > gap * gap) continue;
      const vertical = ease((0.78 * gap - abs(ny)) / gap);
      const lane = clamp(ny * 5.4 + (b.bias > a.bias ? 0.48 : -0.48), 1);
      const ax = nx + 0.16*x;
      const ay = ny + 0.16*y + big * vertical * lane * 0.33;
      const az = (nz + 0.16*z) * (1 - 0.23 * big);
      const force = (1 - sqrt(near2) / gap) / (0.07 + sqrt(ax*ax + ay*ay + az*az));
      a.sepX -= ax*force; a.sepY -= ay*force; a.sepZ -= az*force;
      b.sepX += ax*force; b.sepY += ay*force; b.sepZ += az*force;
    }
  }
}

function advance(s, f, dt, floor) {
  const k = f.kind, sp = species[k], body = f.body;
  const pace = s.paces[k], tempo = f.rate * sqrt(pace);
  const nominal = sp.speed * pace * f.rate;
  const extent = body * sp.height;
  const limitY = s.level - extent - 0.09;
  const radius = 0.046 + 0.56 * body;
  const limitX = 5.57 - radius, limitZ = 1.98 - radius;
  const x = f.x, y = f.y, z = f.z;
  if (limitY < f.ceiling && y > limitY) {
    f.y = limitY;
    f.vy = min(0, f.vy);
  }
  if (radius > f.radius) {
    f.x = clamp(x, limitX);
    f.z = clamp(z, limitZ);
    f.y = max(f.y, -2.15 + extent);
  }
  f.ceiling = limitY;
  f.radius = radius;
  f.timeLeft -= dt * tempo;
  if (f.timeLeft <= 0) chooseStroke(f, sp);

  const fx = cos(f.heading), fz = sin(f.heading), sx = -fz, sz = fx;
  const school = s.schooling * sp.school;
  const norm = 1 / max(f.weight, 0.15);
  const gx = f.centerX * norm, gy = f.centerY * norm, gz = f.centerZ * norm;
  const ax = f.alignX * norm, az = f.alignZ * norm;
  const repulsion = 1 / sqrt(1 + f.sepX*f.sepX + f.sepY*f.sepY + f.sepZ*f.sepZ);
  const cx = f.sepX * repulsion, cy = f.sepY * repulsion, cz = f.sepZ * repulsion;
  const look = 0.23 * body + max(nominal * 0.47, f.speed * 0.86);
  const aheadX = x + fx*look, aheadZ = z + fz*look;
  const fromEnd = limitX - abs(x), fromSide = limitZ - abs(z);
  const exitX = x > 0 ? -1 : 1, exitZ = z > 0 ? -1 : 1, axisX = fx > 0 ? 1 : -1;
  const towardEnd = max(0, -exitX*fx), towardSide = max(0, -exitZ*fz);
  const endRange = 0.14 + 0.12*body + f.speed*(0.34 + 1.12/sp.agility);
  const sideRange = min(limitZ, 0.13 + 0.05*body + f.speed*(0.27 + 0.82/sp.agility));
  const endDanger = ease(1 - fromEnd/endRange) * towardEnd;
  const sideDanger = ease(1 - fromSide/sideRange) * towardSide;

  // Sample both the nose direction and the velocity through a bend. Smooth
  // the predicted elevation instead of snapping the model onto the scenery.
  let blocked = 0, detour = 0, nearFloor = -2.26, obstacleBrake = 0;
  if (floor) {
    const nearX = x + fx*look*0.55, nearZ = z + fz*look*0.55;
    const clearance = y - extent - 0.09;
    const here = floor(x, z);
    nearFloor = max(here, floor(nearX, nearZ));
    const far = floor(aheadX, aheadZ);
    const projected = max(floor(x + f.vx*0.29, z + f.vz*0.29), floor(x + f.vx*0.51, z + f.vz*0.51));
    const high = max(nearFloor, far, projected);
    obstacleBrake = ease((projected - here)/0.28) * ease((projected - clearance + 0.051)/0.31);
    f.floorAhead = filter(f.floorAhead, high, high > f.floorAhead ? 8.5 : 2.9, dt);
    const rise = max(nearFloor - clearance, (far - clearance)*0.72, projected - clearance);
    blocked = ease((rise + 0.02)/(0.33 + 0.18*body));
    if (blocked > 0.001) {
      const reach = 0.19 + 0.28*body;
      const left = floor(nearX - sx*reach, nearZ - sz*reach);
      const right = floor(nearX + sx*reach, nearZ + sz*reach);
      detour = clamp((left - right)*2.21, 1.8)*blocked;
      if (abs(detour) < 0.1) detour += blocked*sz*0.54;
    }
  }

  const impulse = (cx*sx + cz*sz)*2.75;
  const schoolYaw = (sx*(gx*0.58 + ax*1.45) + sz*(gz*0.58 + az*1.45))*school;
  const wander = f.wander + 0.18*sin(f.breathing*0.21 + f.bias*6.28);
  const lateral = (aheadZ - min(0.25, 0.24*limitZ))/limitZ;
  const centering = clamp(-lateral * abs(lateral) * 1.29, 2.6)*sz;
  const retreat = exitX*sx*endDanger*3 + exitZ*sz*sideDanger*3;
  let desired = wander + schoolYaw + impulse + detour + centering + retreat;
  const yawMax = sp.agility * tempo / max(0.83, sqrt(s.sizes[k]));
  const groupAlong = gx*fx + gz*fz;
  const returnToSchool = school > 0.38 && groupAlong < -1.42 && ax*fx + az*fz < -0.23;
  const endTurn = towardEnd > 0.30 && fromEnd < endRange;
  const avoidRock = blocked > 0.83 && nearFloor + extent > min(limitY, y + 0.4);
  const sideTurn = towardSide > 0.52 && fromSide < sideRange;
  // Hold the chosen arc until the fish faces away from the obstacle.
  if (f.commitment <= 0 && (endTurn || sideTurn || returnToSchool || avoidRock)) {
    let tx = axisX, tz = clamp(-z*1.02, 0.7);
    if (endTurn) tx = exitX;
    else if (sideTurn) {
      tz = exitZ * 0.46;
      if (fromEnd < 0.76) tx = exitX;
    } else if (returnToSchool) {
      tx = gx;
      tz = clamp(gz, 0.65);
    } else if (avoidRock) tx = -axisX;
    const inv = 1 / sqrt(tx*tx + tz*tz);
    f.escapeX = tx * inv;
    f.escapeZ = tz * inv;
    let choice = sx*f.escapeX + sz*f.escapeZ;
    if (fx*f.escapeX + fz*f.escapeZ < -0.76) {
      choice = -z*sz*1.68 + 0.28*f.turn + detour*0.32;
      if (abs(choice) < 0.077) choice = f.bias > 0.5 ? 1 : -1;
    }
    f.turnSign = choice > 0 ? 1 : -1;
    f.commitment = 0.65 + 3.6/yawMax;
  }
  if (f.commitment > 0) {
    const cross = sx*f.escapeX + sz*f.escapeZ;
    const along = fx*f.escapeX + fz*f.escapeZ;
    if (along > 0.91 || (along > 0 && cross*f.turnSign < 0)) {
      f.commitment = 0;
    } else {
      const remaining = atan2(cross, along);
      const arc = remaining*f.turnSign < 0 ? PI : abs(remaining);
      desired = f.turnSign * min(yawMax, arc*2.24) + impulse*0.13;
      f.commitment -= dt;
    }
  }
  f.steering = filter(f.steering, clamp(desired, yawMax), 9*tempo, dt);
  f.turn = filter(f.turn, f.steering, 6.7*tempo, dt);
  f.turnHistory = filter(f.turnHistory, f.turn, 6.6, dt);
  f.delayedTurn = filter(f.delayedTurn, f.turnHistory, 6.6, dt);
  f.heading += f.turn * dt;

  // Thrust pulses, passive coasting and fin-supported hovering.
  const turnLoad = saturate(abs(f.turn) / yawMax);
  const yielding = max(0, -(cx*fx + cz*fz));
  const brakeTarget = max(endDanger, sideDanger, blocked*0.81, yielding, obstacleBrake);
  f.braking = filter(f.braking, brakeTarget, brakeTarget > f.braking ? 10 : 4, dt);
  let effort = f.cruise;
  switch (f.stroke) {
    case 'kick': effort = 1.2 + 0.99*sp.burst; break;
    case 'glide': effort = 0.085; break;
    case 'station': effort = 0.023; break;
  }
  const demand = effort * (1 + clamp(groupAlong*0.28*school, 0.36)) * (1 - 0.86*f.braking);
  const amplitude = 0.077 + 0.60*demand + 0.47*turnLoad;
  f.drive = filter(f.drive, min(1.48, amplitude), amplitude > f.drive ? 10 : 5, dt);
  const frequency = sp.hz * tempo * (0.29 + 0.87*f.drive + 0.22*turnLoad);
  f.phase += dt * frequency * TAU;
  const fin = (1.24 + 0.77*f.character + 0.7*f.braking + 0.51*turnLoad)*tempo;
  f.breathing += dt * fin * TAU;
  const thrust = demand * (1 - 0.27*cos(2*f.phase - 0.75));
  const drag = 0.69 + 0.64*sp.burst;
  const gain = drag * tempo * (1 + 0.56*ease((thrust - 1.1)/0.72));
  const friction = drag*tempo + 3.78*f.braking + 0.72*turnLoad;
  const burstDrag = 1.75 * max(0, f.speed/nominal - 1.22);
  f.speed += dt * (nominal*thrust*gain - (friction + burstDrag + 5.2*obstacleBrake)*f.speed);

  // Pitch and roll lag changes of direction. The vertical lift term also
  // lets a stationary fish adjust its height using pectorals alone.
  let altitude = swimHeight(sp.depth, s.level, s.depths[k]) + f.altitude;
  altitude += 0.12*sin(f.breathing*0.127 + f.character*6);
  altitude += clamp((gy + y - altitude)*school*0.64, 0.62);
  const roam = ease((body - 0.67)*2);
  const preferred = k === 8 ? (f.index % 2 ? 0.74 : -0.42)
    : k === 9 ? (f.index % 2 ? -0.64 : 0.58) : (f.bias - 0.5)*1.38;
  altitude += roam*preferred + cy*(0.86 + roam*0.71);
  const floorGoal = max(-2.14, f.floorAhead + 0.09) + extent;
  const targetY = min(limitY - 0.032, max(floorGoal, altitude));
  f.goalY = filter(f.goalY, targetY, blocked > 0.15 ? 5.3 : 1.74, dt);
  const errorY = f.goalY - y;
  const slope = clamp(errorY*0.58 + cy*0.21, 0.36);
  f.pitchRate = filter(f.pitchRate, clamp((slope - f.pitch)*3, 0.65), 6.8, dt);
  f.pitch += f.pitchRate * dt;
  const bank = clamp(f.turn*(0.078 + 0.135*f.speed) + 0.023*f.steering, 0.38);
  f.bankRate += dt * ((bank - f.bank)*33 - 8.45*f.bankRate);
  f.bank += f.bankRate * dt;
  const speed = f.speed * cos(f.pitch);
  const slip = 1 - exp(-dt*(8.04 + 4.13*turnLoad + 4*f.braking));
  f.vx += (cos(f.heading)*speed - f.vx)*slip;
  f.vz += (sin(f.heading)*speed - f.vz)*slip;
  const lift = clamp(errorY*0.53, 0.31 + 0.21*blocked) + obstacleBrake*0.18;
  const rise = sin(f.pitch)*f.speed + lift + 0.022*sin(f.breathing*0.39);
  f.vy = filter(f.vy, rise, 3.54 + 3*blocked, dt);

  // Scale horizontal velocity as a whole to avoid sliding along the glass.
  const dx = f.vx > 0 ? limitX - f.x : limitX + f.x;
  const dz = f.vz > 0 ? limitZ - f.z : limitZ + f.z;
  const cap = min(1, max(0, dx)*3.1/max(0.001, abs(f.vx)), max(0, dz)*3.1/max(0.001, abs(f.vz)));
  f.vx *= cap;
  f.vz *= cap;
  f.vy = min(max(0, limitY - f.y)*3.6, max(min(0, extent - 2.15 - f.y)*3.6, f.vy));
  f.x += f.vx * dt;
  f.y += f.vy * dt;
  f.z += f.vz * dt;
}

function pose(f) {
  const ch = cos(f.heading), sh = sin(f.heading);
  const cp = cos(f.pitch), sp = sin(f.pitch);
  const cb = cos(f.bank), sb = sin(f.bank);
  const scale = f.body;
  // Forward, banked up, their cross product and origin. Column-major,
  // with the model's physical length already baked into the basis.
  const matrix = new Float32Array(16);
  matrix[0] = ch*cp*scale;
  matrix[1] = sp*scale;
  matrix[2] = sh*cp*scale;
  matrix[4] = (-ch*sp*cb - sh*sb)*scale;
  matrix[5] = cp*cb*scale;
  matrix[6] = (-sh*sp*cb + ch*sb)*scale;
  matrix[8] = (-sh*cb + ch*sp*sb)*scale;
  matrix[9] = -cp*sb*scale;
  matrix[10] = (ch*cb + sh*sp*sb)*scale;
  matrix[12] = f.x;
  matrix[13] = f.y;
  matrix[14] = f.z;
  matrix[15] = 1;
  const speed = sqrt(f.vx*f.vx + f.vy*f.vy + f.vz*f.vz);
  return {
    kind: f.kind, matrix,
    params: [f.kind, f.phase, f.bias, f.drive],
    motion: [f.turn, f.delayedTurn, f.pitchRate, f.breathing],
    gait: [speed/scale, f.braking, f.character, f.steering]
  };
}

export class School {
  constructor() {
    this.floorMap = null;
    this.fish = [];
    this.seed = null;
    this.counts = [];
    this.perception = 0;
  }

  spawn(s) {
    const existing = new Map();
    if (this.seed === s.seed) {
      for (const f of this.fish) existing.set(f.kind * 16 + f.index, f);
    }
    this.fish = [];
    for (let k = 0; k < species.length; ++k) {
      for (let j = 0; j < s.counts[k]; ++j) {
        this.fish.push(existing.get(k * 16 + j) ?? makeFish(s, k, j, this.floorMap));
      }
    }
    this.seed = s.seed;
    this.counts = s.counts.slice();
    this.perception = 0;
  }

  // Return a snapshot in stable species/index order. No renderer state is
  // needed here, so the simulation can be run in a worker or in Node.
  update(s, dt) {
    if (s.seed !== this.seed || s.counts.some((n, i) => n !== this.counts[i])) this.spawn(s);
    const fish = this.fish;
    if (!fish.length) return [];
    for (const f of fish) f.body = species[f.kind].length * f.size * s.sizes[f.kind];
    let time = !s.paused && Number.isFinite(dt) ? max(0, dt*s.speed) : 0;
    while (time > 1e-10) {
      const step = min(time, 1/60);
      if (this.perception <= 1e-10) {
        observe(fish);
        this.perception += 1/15;
      }
      for (const f of fish) advance(s, f, step, this.floorMap);
      this.perception -= step;
      time -= step;
    }
    return fish.map(pose);
  }
}
