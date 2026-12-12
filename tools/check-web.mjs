// Run from a checkout with Node 22. No browser, npm install or Swift build required.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { gunzipSync } from 'node:zlib';
import { camera, shell } from '../apps/web/src/camera.js';
import { Vector3 } from '../apps/web/vendor/three.module.min.js';
import { School } from '../apps/web/src/school.js';

const asset = name => readFileSync(new URL('../apps/web/assets/' + name, import.meta.url));
const scenes = JSON.parse(asset('presets.json'));
const presets = [
  // Preview, layout, seed, room, fish
  ['Planted', 0, 213, 0, 22], ['Stone', 1, 9281, 2, 14], ['Reef', 2, 1841, 0, 20],
  ['Twilight', 0, 611, 1, 10], ['Empty', 0, 482, 1, 0],
];
assert.equal(scenes.length, presets.length);

// export-web.sh encodes opaque WebP previews, backgrounds and a 16:9 poster.
function checkPhoto(name, expectedWidth) {
  const b = asset(name + '.webp');
  assert.equal(b.toString('ascii', 8, 16), 'WEBPVP8 ', name);
  assert.equal(b.readUInt32LE(4) + 8, b.length, name);
  const w = b.readUInt16LE(26) & 0x3fff, h = b.readUInt16LE(28) & 0x3fff;
  assert(w > 0 && Math.abs(h - w * 9 / 16) <= 1, name + ': expected a 16:9 image');
  if (expectedWidth) assert.equal(w, expectedWidth, name);
}

function checkPack(name, scene) {
  // Export.swift writes planar Float16 fields, then UInt32 index deltas, little endian.
  const b = gunzipSync(asset(name + '.pack'));
  let offset = 0;
  function mesh(id) {
    const label = name + ' mesh ' + id;
    const vertices = b.readUInt32LE(offset), count = b.readUInt32LE(offset + 4);
    offset += 8;
    const start = offset;
    const indexStart = start + vertices * 24;
    offset = indexStart + count * 4;
    assert(vertices && count && count % 3 === 0 && offset <= b.length, label + ': invalid mesh size');
    for (let i = start; i < indexStart; i += 2) {
      if ((b.readUInt16LE(i) & 0x7c00) === 0x7c00) assert.fail(label + ': nonfinite vertex field at byte ' + i);
    }
    let index = 0;
    for (let i = indexStart; i < offset; i += 4) {
      index = (index + b.readUInt32LE(i)) >>> 0;
      if (index >= vertices) assert.fail(label + ': index out of range at byte ' + i);
    }
    if (!scene) return;
    const bits = (field, i) => b.readUInt16LE(start + 2 * (field * vertices + i));
    if (id === 0) {
      // Material 0 is the substrate. Its U field encodes the preset's layout.
      let sand = 0;
      for (let i = 0; i < vertices; i++) {
        if (bits(11, i) !== 0) continue;
        sand++;
        assert.equal(bits(6, i), [0, 0x3c00, 0x4000][scene.layout], label + ': wrong substrate');
      }
      assert(sand > 0, label + ': missing substrate');
    } else {
      // Fixture.swift emits a 40-segment lens (3 quads per segment) for each light.
      let lenses = 0;
      for (let i = 0; i < vertices; i++) if (bits(8, i) === 0x4500) lenses++; // Float16(5)
      assert.equal(lenses, scene.lamps.length * 40 * 12, label + ': fixture mismatch');
    }
  }
  for (let i = 0; i < (scene ? 2 : 16); i++) mesh(i);
  const width = 53, depth = 25;
  assert.equal(b.length - offset, scene ? width * depth * 4 : 0, name + ': unexpected payload size');
  if (!scene) return;
  const heights = Float32Array.from({ length: width * depth }, (_, i) => b.readFloatLE(offset + i * 4));
  assert(heights.every(y => y >= -2.65 && y <= scene.level), name + ': invalid obstacle height');
  // Same quarter-unit grid and bilinear interpolation as ReefFloor.height(at:).
  return (x, z) => {
    x = Math.max(0, Math.min(width - 1.01, x * 4 + 26));
    z = Math.max(0, Math.min(depth - 1.01, z * 4 + 10));
    const i = Math.floor(z) * width + Math.floor(x);
    const u = x % 1, v = z % 1;
    const row = k => heights[k] + (heights[k + 1] - heights[k]) * u;
    return row(i) * (1 - v) + row(i + width) * v;
  };
}

function checkCamera(label, s) {
  // Perspective foreshortens an oblique face. Only a frontal view should measure
  // exactly 16:9, even when the viewport itself is portrait or ultrawide.
  for (const [w, h] of [[1920, 1080], [2560, 1080], [390, 844]]) {
    for (const immersive of [false, true]) {
      const { vp } = camera({ ...s, yaw: 0, pitch: 0, zoom: 1 }, w, h, immersive);
      const lo = new Vector3(-shell.x, shell.y, shell.w).applyMatrix4(vp);
      const hi = new Vector3(shell.x, shell.z, shell.w).applyMatrix4(vp);
      const aspect = (hi.x - lo.x) * w / ((hi.y - lo.y) * h);
      assert(Math.abs(aspect - 16 / 9) < 1e-6, label + ': distorted front glass ' + aspect);
      const view = camera(s, w, h, immersive);
      for (const x of [-5.76, 5.76]) for (const z of [-2.155, 2.155]) {
        for (const y of [-2.86, shell.z, s.lamps.length ? 5.19 : shell.z]) {
          const point = new Vector3(x, y, z);
          const projected = point.clone().applyMatrix4(view.vp);
          assert(projected.toArray().every(n => Math.abs(n) <= 1), label + ': clipped at ' + w + '×' + h);
          assert(projected.applyMatrix4(view.inv).distanceTo(point) < 1e-6, label + ': invalid inverse camera');
        }
      }
    }
  }
}

function simulate(label, s, floorMap, frames) {
  const school = new School();
  school.floorMap = floorMap;
  const kinds = s.counts.flatMap((n, k) => Array(n).fill(k));
  const initial = school.update(s, 0);
  assert.deepEqual(initial.map(p => p.kind), kinds, label + ': initial population');
  let poses;
  for (let frame = 1; frame <= frames; frame++) {
    poses = school.update(s, 1 / 30);
    assert.equal(poses.length, kinds.length, label);
    for (const [i, { kind, matrix, params, motion, gait }] of poses.entries()) {
      if (kind !== kinds[i] || params[0] !== kind || matrix.length !== 16 || matrix[15] !== 1 ||
          !matrix.every(Number.isFinite) || ![params, motion, gait].every(a => a.length === 4 && a.every(Number.isFinite)) ||
          Math.abs(matrix[12]) > 5.57 || Math.abs(matrix[14]) > 1.98 || matrix[13] < -2.34 || matrix[13] > s.level) {
        assert.fail(label + ': invalid pose for fish ' + i + ' at frame ' + frame);
      }
    }
    if (frame === Math.floor(frames / 2)) {
      const stopped = structuredClone(poses);
      const paused = { ...s, paused: true };
      for (const dt of [1 / 30, 1, 5]) {
        assert.deepEqual(school.update(paused, dt), stopped, label + ': motion during pause');
      }
      assert.deepEqual(school.update(s, 0), stopped, label + ': jump on resume');
    }
  }
  for (const [i, pose] of poses.entries()) {
    assert.notDeepEqual(pose.matrix.slice(12, 15), initial[i].matrix.slice(12, 15), label + ': stationary fish ' + i);
    assert(pose.params[1] > initial[i].params[1], label + ': stalled tail animation');
  }
  console.log(label + ': ' + kinds.length + ' fish, ' + frames + ' frames, pause/resume OK');
}

checkPack('fish');
checkPhoto('poster', 1600);
for (const name of ['Rain', 'Amber', 'Garden']) checkPhoto(name);
for (const [i, s] of scenes.entries()) {
  const [label, ...expected] = presets[i];
  checkPhoto(label, 360);
  assert.deepEqual([s.layout, s.seed, s.backdrop, s.counts.reduce((a, b) => a + b, 0)], expected, label);
  assert.equal(s.formatVersion, 3, label);
  assert.equal(s.paused, false, label);
  for (const [key, lo, hi] of [['counts', 0, 16], ['sizes', 0.5, 1.6], ['paces', 0.4, 1.6], ['depths', -1, 1]]) {
    assert.equal(s[key].length, 16, label + ': ' + key);
    assert(s[key].every(x => Number.isFinite(x) && x >= lo && x <= hi), label + ': ' + key);
  }
  assert(s.counts.every(Number.isInteger), label + ': non-integer population');
  checkCamera(label, s);
  const floor = checkPack('tank-' + i, s);
  simulate(label, s, floor, 300);
  if (i === 0) simulate('Full population', { ...s, counts: Array(16).fill(16) }, floor, 30);
}
console.log('All packs, presets, images and 16:9 camera projections OK');
