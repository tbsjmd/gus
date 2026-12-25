// Draws Gus and his pile of windows in WebGL2. No libraries.
// Gus's outline and eyes come from Assets/Mascot: 100 units there are 1 unit here.
// site.js decides what he does; this file only draws the state it is given.

/* ---------- The pile. The shader below and site.js both use these numbers. ---------- */
const H = [0.34, 0.32, 0.3];    // thickness of each window, bottom to top
const DENT = [0.03, 0.06, 0.1]; // how far Gus sinks into each one
const PUFF = 0.28;              // how much they swell when he gets off
const GAP = 0.012;

export const pileTop = (press) =>
  H.reduce((y, h, i) => y + Math.max(0.07, h * (1 + PUFF * (1 - press)) - DENT[i] * press), 2 * GAP);

const glsl = (n) => n.toFixed(4);
const DEFORM = `
uniform int uKind;          // 0 window, 1 Gus, 2 floor
uniform float uPress;       // 0 nobody on the pile, 1 Gus sitting
uniform vec4 uSlab;         // index, yaw, x, z
uniform float uWide;
uniform vec4 uGus;          // x, y, z, yaw
uniform vec4 uBend;         // squash, lean x, lean z, roll
const float H[3] = float[3](${H.map(glsl)});
const float DENT[3] = float[3](${DENT.map(glsl)});

float thick(int k, vec2 q) {
  return max(.07, H[k] * (1. + ${glsl(PUFF)} * (1. - uPress)) - DENT[k] * uPress * exp(-dot(q, q) / .5));
}
vec3 slab(vec3 p) {
  int i = int(uSlab.x);
  float v = p.y / ${glsl(0.33)} + .5;
  float bulge = 1. + .04 * uPress * sin(clamp(v, 0., 1.) * 3.1416);
  float c = cos(uSlab.y), s = sin(uSlab.y);
  vec2 q = mat2(c, s, -s, c) * (p.xz * vec2(uWide, 1.) * bulge) + uSlab.zw;
  float y = 0.;
  for (int k = 0; k < i; k++) y += thick(k, q) + ${glsl(GAP)};
  y += .03 * uPress * float(i) * q.x * q.x;
  return vec3(q.x, y + v * thick(i, q), q.y);
}
vec3 gus(vec3 p) {
  float h = p.y / 1.64;
  p.y *= 1. - uBend.x;
  p.xz *= 1. + uBend.x * (.75 - .35 * h);
  p.xz += uBend.yz * h * h;
  p.y -= dot(uBend.yz, uBend.yz) * h * .25;
  float c = cos(uBend.w), s = sin(uBend.w);
  p.xy = mat2(c, s, -s, c) * p.xy;
  c = cos(uGus.w); s = sin(uGus.w);
  p.xz = mat2(c, -s, s, c) * p.xz;
  return p + uGus.xyz;
}
vec3 deform(vec3 p) { return uKind == 0 ? slab(p) : uKind == 1 ? gus(p) : p; }
`;

const VERT = `#version 300 es
precision highp float;
layout(location=0) in vec3 aP;
layout(location=1) in vec3 aN;
layout(location=2) in vec2 aT;
uniform mat4 uVP;
${DEFORM}
out vec3 vW, vN; out vec2 vT; out float vFront, vH;
void main() {
  vec3 t = normalize(abs(aN.y) < .9 ? cross(aN, vec3(0, 1, 0)) : cross(aN, vec3(1, 0, 0)));
  vec3 b = cross(aN, t);
  const float e = .01;
  vW = deform(aP);
  vN = uKind == 2 ? vec3(0, 1, 0) : cross(deform(aP + t * e) - vW, deform(aP + b * e) - vW);
  vT = aT; vFront = aN.z; vH = aP.y;
  gl_Position = uVP * vec4(vW, 1.);
}`;

const FRAG = `#version 300 es
precision highp float;
precision highp int;
precision highp sampler2DShadow;
in vec3 vW, vN; in vec2 vT; in float vFront, vH;
uniform int uKind;
uniform float uPress, uContact;
uniform vec4 uSlab, uGus;
uniform vec3 uCam, uBg;
uniform mat4 uLight;
uniform sampler2D uTex;
uniform sampler2DShadow uShadow;
uniform vec2 uEye[6];       // two eyes, three points each
uniform vec3 uEyeC[2];      // centre and how open it is
uniform float uEyeR[2];
out vec4 o;

const vec3 L = vec3(-.3806, .8011, .4617);

float ign(vec2 p) { return fract(52.9829189 * fract(dot(p, vec2(.06711056, .00583715)))); }

float shade(vec3 w, vec3 n, float soft) {
  vec3 q = (uLight * vec4(w + n * .025, 1.)).xyz * .5 + .5;
  float a = ign(gl_FragCoord.xy) * 6.2832, s = 0.;
  for (int i = 0; i < 20; i++) {
    float r = sqrt((float(i) + .5) / 20.) * soft, t = a + float(i) * 2.39996;
    s += texture(uShadow, vec3(q.xy + r * vec2(cos(t), sin(t)), q.z - .0016));
  }
  return s / 20.;
}

float box(vec3 d, vec3 c, vec2 size, float r) {
  vec3 x = normalize(cross(vec3(0, 1, 0), c)), y = cross(c, x);
  float k = dot(d, c);
  vec2 q = abs(vec2(dot(d, x), dot(d, y)) / max(k, .05));
  return step(0., k) * smoothstep(size.x + r, size.x - r, q.x) * smoothstep(size.y + r, size.y - r, q.y);
}
// A studio: the page colour all round, one big soft light, one tall strip.
vec3 studio(vec3 d, float r) {
  vec3 c = mix(uBg * .7, vec3(1), smoothstep(-.5, 1., d.y));
  c += 5.5 * box(d, normalize(vec3(-.62, .72, .52)), vec2(.42, .3), .06 + r * .7);
  c += 1.7 * box(d, normalize(vec3(.95, .3, .12)), vec2(.13, .7), .05 + r * .5);
  return c;
}

// Distance to an eye, and the direction out of it.
vec3 eye(vec2 q, int i) {
  vec3 m = uEyeC[i];
  q.y = m.y + (q.y - m.y) / m.z;
  vec2 a = uEye[i * 3], b = uEye[i * 3 + 1], c = uEye[i * 3 + 2], p = a, near = a;
  float d = 1e4;
  for (int k = 1; k <= 8; k++) {
    float t = float(k) / 8.;
    vec2 n = mix(mix(a, b, t), mix(b, c, t), t), e = n - p;
    vec2 at = p + e * clamp(dot(q - p, e) / max(dot(e, e), 1e-5), 0., 1.);
    float l = length(q - at);
    if (l < d) { d = l; near = at; }
    p = n;
  }
  return vec3(d - uEyeR[i], (q - near) / uEyeR[i]);
}

vec3 toSRGB(vec3 c) { return mix(12.92 * c, 1.055 * pow(max(c, 0.), vec3(1. / 2.4)) - .055, step(.0031308, c)); }

void main() {
  vec3 n = normalize(vN), v = normalize(uCam - vW), alb, col;
  float rough = .55, ao = 1., f0 = .04, sheen = .2, gloss = 0.;

  if (uKind == 2) {
    float s = 1. - shade(vW, n, .035);
    vec2 q = abs(vW.xz) - vec2(.98, .68);
    float d = length(max(q, 0.));
    float a = s * .5 + .42 * exp(-d * 6.);
    a += .5 * exp(-max(length((vW.xz - uGus.xz) * vec2(1., 1.1)) - .5, 0.) * 7.) * exp(-uGus.y * 4.);
    a *= smoothstep(5.5, 2.5, length(vW.xz));
    col = uBg * (1. - min(a, .92) * vec3(.62, .68, .5));
  } else {
    if (uKind == 0) {
      alb = texture(uTex, vT).rgb;
      float top = smoothstep(.3, .9, n.y);
      if (uSlab.x > 1.5) {
        float r = length((vW.xz - uGus.xz) * vec2(1., 1.12));
        ao *= 1. - .6 * uContact * top * smoothstep(1.2, .5, r);
      } else {
        ao *= 1. - .6 * top;
      }
      ao *= mix(uSlab.x < .5 ? .6 : .5, 1., smoothstep(0., .3, vT.y));
    } else {
      alb = vec3(.716, .0823, .0194); // #DC5126
      rough = .42; sheen = .14; alb *= .9;
      ao *= mix(1., mix(.42, 1., smoothstep(0., .5, vH)), uContact);
      ao *= mix(.62, 1., smoothstep(-1., .3, n.y));
      if (vFront > 0.) {
        vec3 e0 = eye(vT, 0), e1 = eye(vT, 1), e = e0.x < e1.x ? e0 : e1;
        float w = max(fwidth(vT.x) + fwidth(vT.y), .2) * .6;
        float m = smoothstep(w, -w, e.x);
        alb *= 1. - .22 * smoothstep(5., 0., e.x) * (1. - m);
        alb = mix(alb, vec3(.0232, .0086, .006), m); // #2A1712
        rough = mix(rough, .1, m); sheen *= 1. - m; f0 = mix(.03, .06, m); gloss = m;
        n = normalize(n + m * .75 * vec3(e.y, -e.z, 0.));
      }
    }
    float nl = dot(n, L), s = shade(vW, n, .02);
    float dif = clamp((nl + .3) / 1.3, 0., 1.) * mix(1., s, smoothstep(-.3, .15, nl));
    vec3 amb = mix(uBg * .5, mix(vec3(1), uBg, .3) * .86, n.y * .5 + .5) * ao;
    col = alb * (amb * .74 + vec3(1.02, 1., .97) * dif * .86 * mix(1., ao, .45));
    if (uKind == 1) col += alb * vec3(.3, .1, .05) * (1. - dif) * ao;
    float nv = max(dot(n, v), 0.), fr = pow(1. - nv, 5.);
    vec3 mirror = studio(reflect(-v, n), rough);
    col += mix(mirror, max(mirror - .8, 0.) * 1.3, gloss) * (f0 + (1. - f0) * fr * (1. - rough) * .5) * ao * mix(.45, 1., s);
    col += sheen * pow(1. - nv, 3.) * mix(uBg, vec3(1), .4) * ao * .6;
    col = mix(col, .72 + .28 * tanh((col - .72) / .28), step(.72, col));
  }
  o = vec4(toSRGB(col) + (ign(gl_FragCoord.xy + 7.) - .5) / 255., 1.);
}`;

/* ---------- Meshes ---------- */

const bez = (p, t) => [0, 1].map((k) =>
  (1 - t) ** 3 * p[0][k] + 3 * (1 - t) ** 2 * t * p[1][k] + 3 * (1 - t) * t * t * p[2][k] + t ** 3 * p[3][k]);

/** One side of the mascot's outline, as a function from height to x. */
function side(...curves) {
  const pts = curves.flatMap((c) => Array.from({ length: 161 }, (_, i) => bez(c, i / 160)));
  for (let i = 1; i < pts.length; i++) pts[i][1] = Math.max(pts[i][1], pts[i - 1][1] + 1e-6);
  return (y) => {
    let i = pts.findIndex((p) => p[1] >= y);
    if (i < 0) return pts.at(-1)[0];
    if (i === 0) return pts[0][0];
    const [a, b] = [pts[i - 1], pts[i]];
    return a[0] + (b[0] - a[0]) * (y - a[1]) / (b[1] - a[1]);
  };
}

function gusMesh(rings = 72, around = 96) {
  const right = side([[98, 8], [150, 4], [186, 46], [192, 104]], [[192, 104], [197, 152], [178, 172], [104, 172]]);
  const left = side([[98, 8], [48, 12], [14, 54], [9, 110]], [[9, 110], [5, 156], [30, 172], [104, 172]]);
  const at = (j, i) => {
    const y = 8 + 164 * (1 - Math.cos(Math.PI * j / rings)) / 2;
    const l = left(y), r = right(y), a = j === 0 || j === rings ? 0 : (r - l) / 2, f = 2 * Math.PI * i / around;
    const mid = j === 0 ? 98 : j === rings ? 104 : (l + r) / 2;
    return [mid + a * Math.cos(f), y, a * 0.9 * Math.sin(f)];
  };
  const v = [], idx = [];
  for (let j = 0; j <= rings; j++) for (let i = 0; i <= around; i++) {
    const p = at(j, i);
    const du = sub(at(j, i + 0.5), at(j, i - 0.5)), dv = sub(at(Math.min(rings, j + 0.5), i), at(Math.max(0, j - 0.5), i));
    let n = j === 0 ? [0, 1, 0] : j === rings ? [0, -1, 0] : norm(cross([du[0], -du[1], du[2]], [dv[0], -dv[1], dv[2]]));
    if (j > 0 && j < rings && n[0] * Math.cos(2 * Math.PI * i / around) + n[2] * Math.sin(2 * Math.PI * i / around) < 0) n = n.map((x) => -x);
    v.push((p[0] - 104) / 100, (172 - p[1]) / 100, p[2] / 100, ...n, p[0], p[1]);
  }
  grid(idx, 0, rings, around);
  return { v, idx };
}

/** A window: a slab with every edge rounded. */
function slabMesh(half = [1.06, 0.165, 0.76], r = 0.1) {
  const line = (h, n) => {
    const edge = Array.from({ length: 6 }, (_, i) => h - r + r * Math.tan(Math.PI / 4 * (i + 1) / 6));
    const mid = Array.from({ length: n + 1 }, (_, i) => (h - r) * (2 * i / n - 1));
    return [...edge.map((x) => -x).reverse(), ...mid, ...edge];
  };
  const lines = [line(half[0], 40), line(half[1], 4), line(half[2], 28)];
  const v = [], idx = [];
  for (let n = 0; n < 3; n++) for (const s of [1, -1]) {
    const [a, b] = [(n + 1) % 3, (n + 2) % 3], base = v.length / 8;
    for (const x of lines[a]) for (const y of lines[b]) {
      const p = []; p[n] = s * half[n]; p[a] = x; p[b] = y;
      const inner = p.map((c, k) => Math.max(r - half[k], Math.min(half[k] - r, c)));
      const d = norm(sub(p, inner)), q = inner.map((c, k) => c + d[k] * r);
      v.push(...q, ...d, q[0] / half[0] / 2 + 0.5, q[1] / half[1] / 2 + 0.5);
    }
    grid(idx, base, lines[a].length - 1, lines[b].length - 1);
  }
  return { v, idx };
}

function grid(idx, base, rows, cols) {
  for (let j = 0; j < rows; j++) for (let i = 0; i < cols; i++) {
    const a = base + j * (cols + 1) + i, b = a + cols + 1;
    idx.push(a, b, a + 1, a + 1, b, b + 1);
  }
}

/* ---------- What's on the windows ---------- */

export const SLABS = [
  { name: 'Work', body: '#FFFFFF', bar: '#EDA4B5', wide: 1.02, yaw: 0.06, x: -0.05, z: 0 },
  { name: 'Photos', body: '#F3F4BE', bar: '#D9DB8F', wide: 0.93, yaw: -0.09, x: 0.05, z: 0.02 },
  { name: 'Messages', body: '#EDA4B5', bar: '#D9869A', wide: 0.97, yaw: 0.1, x: -0.04, z: -0.01 },
];

function paint({ name, body, bar }) {
  const c = document.createElement('canvas'), g = c.getContext('2d');
  c.width = 2048; c.height = 320;
  g.fillStyle = body; g.fillRect(0, 0, 2048, 320);
  g.fillStyle = bar; g.fillRect(0, 0, 2048, 150);
  g.fillStyle = '#47312B';
  for (let i = 0; i < 3; i++) { g.beginPath(); g.arc(150 + i * 52, 104, 15, 0, 7); g.fill(); }
  g.font = '700 62px "Inclusive Sans", system-ui, sans-serif';
  g.textBaseline = 'middle'; g.fillText(name, 318, 106);
  g.globalAlpha = 0.16;
  const pill = (x, y, w, h) => { g.beginPath(); g.roundRect(x, y, w, h, Math.min(h / 2, 18)); g.fill(); };
  if (name === 'Messages') { pill(130, 190, 420, 46); pill(130, 250, 260, 46); pill(1330, 190, 560, 46); }
  if (name === 'Photos') for (let i = 0; i < 9; i++) pill(130 + i * 200, 186, 170, 120);
  if (name === 'Work') { pill(130, 190, 980, 24); pill(130, 232, 1240, 24); pill(130, 274, 760, 24); }
  return c;
}

/* ---------- Eyes, from the mascot files ---------- */

const pill = (x, y, half, r) => {
  const d = [half * Math.sin(Math.PI / 30), -half * Math.cos(Math.PI / 30)];
  return { p: [x + d[0], y + d[1], x, y, x - d[0], y - d[1]], r };
};
export const EYES = {
  awake: [pill(82, 72, 10, 7), pill(124, 70, 10, 7)],
  duty: [pill(52, 78, 10, 7), pill(92, 76, 10, 7)],
  hold: [pill(80, 68, 10.5, 9.5), pill(126, 66, 10.5, 9.5)],
  asleep: [{ p: [68, 76, 80, 88, 92, 77], r: 5.5 }, { p: [114, 76, 126, 88, 138, 76], r: 5.5 }],
  welcome: [{ p: [70, 78, 82, 60, 94, 77], r: 5.5 }, { p: [114, 76, 126, 58, 138, 75], r: 5.5 }],
};

/* ---------- Small maths ---------- */

const sub = (a, b) => a.map((x, i) => x - b[i]);
const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const norm = (a) => { const l = Math.hypot(...a) || 1; return a.map((x) => x / l); };
const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const mul = (a, b) => Float32Array.from({ length: 16 }, (_, i) =>
  [0, 1, 2, 3].reduce((s, k) => s + a[k * 4 + i % 4] * b[(i >> 2) * 4 + k], 0));
function look(eye, at) {
  const z = norm(sub(eye, at)), x = norm(cross([0, 1, 0], z)), y = cross(z, x);
  return [x[0], y[0], z[0], 0, x[1], y[1], z[1], 0, x[2], y[2], z[2], 0, -dot(x, eye), -dot(y, eye), -dot(z, eye), 1];
}
const linear = (hex) => [1, 3, 5].map((i) => {
  const c = parseInt(hex.slice(i, i + 2), 16) / 255;
  return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
});
export { linear };

/* ---------- The renderer ---------- */

const DISTANCE = 9;
const SHADOW = 2048;

export function createScene(canvas) {
  const gl = canvas.getContext('webgl2', { antialias: true, alpha: false, powerPreference: 'high-performance' });
  if (!gl) throw new Error('No WebGL2');

  const program = (vs, fs) => {
    const p = gl.createProgram();
    for (const [type, src] of [[gl.VERTEX_SHADER, vs], [gl.FRAGMENT_SHADER, fs]]) {
      const s = gl.createShader(type);
      gl.shaderSource(s, src); gl.compileShader(s); gl.attachShader(p, s);
      if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s));
    }
    gl.linkProgram(p);
    if (!gl.getProgramParameter(p, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(p));
    const u = {};
    for (let i = gl.getProgramParameter(p, gl.ACTIVE_UNIFORMS) - 1; i >= 0; i--) {
      const name = gl.getActiveUniform(p, i).name.replace('[0]', '');
      u[name] = gl.getUniformLocation(p, name);
    }
    return { p, u };
  };
  const main = program(VERT, FRAG);
  const depth = program(VERT, '#version 300 es\nprecision highp float;void main(){}');

  const mesh = ({ v, idx }) => {
    const vao = gl.createVertexArray();
    gl.bindVertexArray(vao);
    gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(v), gl.STATIC_DRAW);
    [[3, 0], [3, 12], [2, 24]].forEach(([n, o], i) => {
      gl.enableVertexAttribArray(i); gl.vertexAttribPointer(i, n, gl.FLOAT, false, 32, o);
    });
    gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, gl.createBuffer());
    gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, new Uint16Array(idx), gl.STATIC_DRAW);
    return { vao, n: idx.length };
  };
  const body = mesh(gusMesh()), windowMesh = mesh(slabMesh());
  const floor = mesh({ v: [[-6, -6], [6, -6], [-6, 6], [6, 6]].flatMap(([x, z]) => [x, 0, z, 0, 1, 0, 0, 0]), idx: [0, 2, 1, 1, 2, 3] });

  const aniso = gl.getExtension('EXT_texture_filter_anisotropic');
  const textures = SLABS.map(() => gl.createTexture());
  const paintAll = () => SLABS.forEach((s, i) => {
    gl.bindTexture(gl.TEXTURE_2D, textures[i]);
    gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, true);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.SRGB8_ALPHA8, gl.RGBA, gl.UNSIGNED_BYTE, paint(s));
    gl.generateMipmap(gl.TEXTURE_2D);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    if (aniso) gl.texParameteri(gl.TEXTURE_2D, aniso.TEXTURE_MAX_ANISOTROPY_EXT, 8);
  });
  paintAll();

  const map = gl.createTexture(), fbo = gl.createFramebuffer();
  gl.bindTexture(gl.TEXTURE_2D, map);
  gl.texStorage2D(gl.TEXTURE_2D, 1, gl.DEPTH_COMPONENT24, SHADOW, SHADOW);
  for (const [k, x] of [['MIN_FILTER', 'LINEAR'], ['MAG_FILTER', 'LINEAR'], ['WRAP_S', 'CLAMP_TO_EDGE'],
    ['WRAP_T', 'CLAMP_TO_EDGE'], ['COMPARE_MODE', 'COMPARE_REF_TO_TEXTURE'], ['COMPARE_FUNC', 'LEQUAL']])
    gl.texParameteri(gl.TEXTURE_2D, gl['TEXTURE_' + k], gl[x]);
  gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
  gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.TEXTURE_2D, map, 0);
  gl.drawBuffers([gl.NONE]); gl.readBuffer(gl.NONE);
  gl.bindFramebuffer(gl.FRAMEBUFFER, null);

  const R = 3.6;
  const light = mul([1 / R, 0, 0, 0, 0, 1 / R, 0, 0, 0, 0, -1 / 8, 0, 0, 0, -1, 1], look([-0.3806 * 8, 0.8011 * 8 + 0.8, 0.4617 * 8], [0, 0.8, 0]));

  gl.enable(gl.DEPTH_TEST);

  const objects = (u, s) => {
    gl.uniform1f(u.uPress, s.press);
    gl.uniform4f(u.uGus, s.x, s.y, s.z, s.yaw);
    gl.uniform4f(u.uBend, s.squash, s.leanX, s.leanZ, s.roll);
    gl.uniform1i(u.uKind, 0);
    gl.bindVertexArray(windowMesh.vao);
    SLABS.forEach((w, i) => {
      gl.uniform4f(u.uSlab, i, w.yaw, w.x, w.z);
      gl.uniform1f(u.uWide, w.wide);
      if (u.uTex) gl.bindTexture(gl.TEXTURE_2D, textures[i]);
      gl.drawElements(gl.TRIANGLES, windowMesh.n, gl.UNSIGNED_SHORT, 0);
    });
    gl.uniform1i(u.uKind, 1);
    gl.bindVertexArray(body.vao);
    gl.drawElements(gl.TRIANGLES, body.n, gl.UNSIGNED_SHORT, 0);
  };

  return {
    repaint: paintAll,
    /** s: what Gus is doing. view: { w, h, dpr, cx, cy, scale, yaw, pitch, atX, atY, bg } with cx, cy and scale in CSS pixels. */
    draw(s, view) {
      const W = Math.round(view.w * view.dpr), Hpx = Math.round(view.h * view.dpr);
      if (canvas.width !== W || canvas.height !== Hpx) { canvas.width = W; canvas.height = Hpx; }

      gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
      gl.viewport(0, 0, SHADOW, SHADOW);
      gl.clear(gl.DEPTH_BUFFER_BIT);
      gl.useProgram(depth.p);
      gl.uniformMatrix4fv(depth.u.uVP, false, light);
      objects(depth.u, s);

      // The lens moves instead of the camera, so Gus looks the same wherever he is on the page.
      const at = [view.atX, view.atY, 0], cp = Math.cos(view.pitch);
      const cam = [at[0] + DISTANCE * Math.sin(view.yaw) * cp, at[1] + DISTANCE * Math.sin(view.pitch), DISTANCE * Math.cos(view.yaw) * cp];
      const f = view.scale * DISTANCE / (view.h / 2), near = 3, far = 22;
      const proj = [f * view.h / view.w, 0, 0, 0, 0, f, 0, 0,
        1 - 2 * view.cx / view.w, 2 * view.cy / view.h - 1, (far + near) / (near - far), -1, 0, 0, 2 * far * near / (near - far), 0];

      gl.bindFramebuffer(gl.FRAMEBUFFER, null);
      gl.viewport(0, 0, W, Hpx);
      const enc = view.bg.map((c) => (c <= 0.0031308 ? 12.92 * c : 1.055 * c ** (1 / 2.4) - 0.055));
      gl.clearColor(...enc, 1);
      gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
      const u = main.u;
      gl.useProgram(main.p);
      gl.uniformMatrix4fv(u.uVP, false, mul(proj, look(cam, at)));
      gl.uniformMatrix4fv(u.uLight, false, light);
      gl.uniform3fv(u.uCam, cam); gl.uniform3fv(u.uBg, view.bg);
      gl.uniform1f(u.uContact, s.contact);
      gl.uniform2fv(u.uEye, s.eyes.flatMap((e) => e.p));
      gl.uniform3fv(u.uEyeC, s.eyes.flatMap((e) => [(e.p[0] + e.p[4]) / 2, (e.p[1] + e.p[5]) / 4 + e.p[3] / 2, s.open]));
      gl.uniform1fv(u.uEyeR, s.eyes.map((e) => e.r));
      gl.activeTexture(gl.TEXTURE1); gl.bindTexture(gl.TEXTURE_2D, map); gl.uniform1i(u.uShadow, 1);
      gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, textures[0]); gl.uniform1i(u.uTex, 0);
      gl.uniform4f(u.uGus, s.x, s.y, s.z, s.yaw);
      gl.uniform1i(u.uKind, 2);
      gl.bindVertexArray(floor.vao);
      gl.drawElements(gl.TRIANGLES, floor.n, gl.UNSIGNED_SHORT, 0);
      objects(u, s);
    },
  };
}
