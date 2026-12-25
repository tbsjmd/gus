// Decides what Gus does: where he sits, how he lands, and who he moves for.
import { createScene, pileTop, linear, EYES } from './gus.js';

const $ = (q, el = document) => el.querySelector(q);
const $$ = (q, el = document) => [...el.querySelectorAll(q)];
const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
const mix = (a, b, t) => a + (b - a) * t;
const root = document.documentElement;

/* ---------- Things that work with or without the 3D stage ---------- */

// The download starts where you are, so show the steps you'll need next.
for (const a of $$('[data-download]')) a.addEventListener('click', () =>
  setTimeout(() => $('#first-time').scrollIntoView({ block: 'start' }), 700));

const top = $('.top'), limits = $('.limits'), sheet = $('.sheet');
let lastY = scrollY;
const tint = () => {
  top.classList.toggle('moved', scrollY > 20);
  // The bar gets out of the way going down, and comes back going up.
  if (Math.abs(scrollY - lastY) > 6) {
    top.classList.toggle('away', scrollY > lastY && scrollY > 120);
    lastY = scrollY;
  }
  const r = limits.getBoundingClientRect();
  top.classList.toggle('on-dark', r.top < 40 && r.bottom > 40);
};
addEventListener('scroll', tint, { passive: true });
tint();

const yours = $('.yours'), touch = $('.touch'), label = $('.touch-label');
let isOpen = false, onOpen = () => {}, onRefuse = () => {};
function setOpen(open) {
  if (open === isOpen) return;
  isOpen = open;
  yours.classList.toggle('is-open', open);
  $('.ask').hidden = open;
  $('.open').hidden = !open;
  touch.classList.toggle('done', open);
  label.textContent = open ? 'Put him back' : 'Press and hold';
  onOpen(open);
}
let holding = 0, usedPress = false;
const press = () => {
  if (holding) return;
  if (isOpen) return setOpen(false);
  touch.classList.add('held');
  holding = setTimeout(() => { holding = 0; touch.classList.remove('held'); setOpen(true); }, 1000);
};
const release = () => {
  if (!holding) return;
  clearTimeout(holding);
  holding = 0;
  touch.classList.remove('held');
  onRefuse();
};
touch.addEventListener('pointerdown', (e) => { if (e.button === 0) { usedPress = true; touch.setPointerCapture(e.pointerId); press(); } });
for (const type of ['pointerup', 'pointercancel', 'blur']) touch.addEventListener(type, release);
touch.addEventListener('contextmenu', (e) => e.preventDefault());
touch.addEventListener('keydown', (e) => {
  if (e.key !== ' ' && e.key !== 'Enter') return;
  e.preventDefault();
  if (!e.repeat) press();
});
touch.addEventListener('keyup', (e) => { if (e.key === ' ' || e.key === 'Enter') release(); });
// Screen readers and voice control send a click with no press before it. They can't hold, so a click is enough.
touch.addEventListener('click', () => { if (!usedPress) setOpen(!isOpen); usedPress = false; });

/* ---------- The stage ---------- */

if (root.classList.contains('gl')) {
  try { start(); } catch (e) { console.warn('Showing still pictures instead.', e); root.classList.remove('gl'); }
}

function start() {
  const canvas = $('#stage');
  const scene = createScene(canvas);
  canvas.addEventListener('webglcontextlost', () => root.classList.remove('gl'));
  document.fonts.load('700 62px "Inclusive Sans"').then(scene.repaint, () => {});

  const LOOK = {
    hero: { bg: '#DBD0EE', turn: 0.04, yaw: -0.3, pitch: 0.15, eyes: 'duty' },
    borrow: { bg: '#F3F4BE', turn: 0, yaw: 0.02, pitch: 0.12, eyes: 'awake' },
    hand: { bg: '#EDA4B5', turn: 0.62, yaw: 0.34, pitch: 0.2, eyes: 'duty' },
    yours: { bg: '#DBD0EE', turn: -0.3, yaw: -0.16, pitch: 0.13, eyes: 'hold' },
    home: { bg: '#DBD0EE', turn: -0.36, yaw: -0.24, pitch: 0.15, eyes: 'asleep' },
  };
  const acts = $$('.act').map((el) => ({ el, name: el.dataset.act, ...LOOK[el.dataset.act], bg: linear(LOOK[el.dataset.act].bg) }));
  const guests = $$('[data-guest]');
  let vw = 0, vh = 0, stageH = 0, dpr = Math.min(devicePixelRatio || 1, 2);

  // Where Gus belongs in each part of the page, measured from the empty .spot boxes.
  function measure() {
    vw = root.clientWidth; vh = innerHeight; stageH = canvas.clientHeight;
    for (const a of acts) {
      const box = a.el.getBoundingClientRect(), hold = $('.hold', a.el).getBoundingClientRect(), s = $('.spot', a.el).getBoundingClientRect();
      a.top = box.top + scrollY;
      a.end = a.top + Math.max(0, box.height - vh);
      a.scrolls = getComputedStyle($('.hold', a.el)).position !== 'sticky';
      a.x = s.left + s.width / 2;
      a.floor = s.bottom - hold.top;
      a.scale = Math.min(s.width / 2.55, s.height / 2.62);
    }
  }
  measure();
  new ResizeObserver(measure).observe(document.body);
  addEventListener('resize', measure);
  document.fonts.ready.then(measure);

  /** 0 is the first part of the page, 1 the second. Halfway through a move is 0.5. */
  function place() {
    let i = acts.length - 1;
    while (i > 0 && scrollY < acts[i].top) i--;
    if (i === acts.length - 1) return i;
    let t = clamp((scrollY - acts[i].end) / vh);
    if (acts[i].name === 'yours') t = t < 0.98 ? 0 : 1; // the sheet covers this move
    return i + t * t * (3 - 2 * t);
  }

  /* ---------- Gus's body ---------- */

  const G = 17;
  const g = { mode: 'wait', press: 0, vp: 0, x: 0, y: 7, z: 0, vx: 0, vy: 0, vz: 0, squash: 0, vs: 0, leanX: 0, vlx: 0, leanZ: 0, vlz: 0, roll: 0, to: 'pile', crouch: 0, next: null };
  const seat = () => pileTop(g.press) - 0.045;

  function jump(to, height) {
    if (g.mode === 'air' || g.mode === 'wait') { g.next = [to, height]; return; } // he can't turn round in mid-air
    Object.assign(g, { mode: 'crouch', crouch: 0.2, to, height });
  }
  function leap() {
    const x = g.to === 'floor' ? 2.14 : 0, y = g.to === 'floor' ? 0 : pileTop(0);
    const peak = Math.max(g.y, y) + g.height;
    const vy = Math.sqrt(2 * G * (peak - g.y)), time = vy / G + Math.sqrt(2 * (peak - y) / G);
    Object.assign(g, { mode: 'air', vy, vx: (x - g.x) / time, vz: ((g.to === 'floor' ? 0.3 : 0) - g.z) / time, vs: -2.4 });
    if (g.to === 'floor') g.vp = -5;
  }
  function land(speed) {
    g.vx = 0; g.roll = 0;
    g.vs += Math.min(speed * 0.62, 5.6);
    if (g.to === 'floor') { g.mode = 'floor'; g.x = 2.14; g.y = 0; } else { g.mode = 'sit'; g.x = g.z = 0; g.vp += Math.min(speed * 1.25, 12); }
    thud(speed);
    const next = g.next;
    g.next = null;
    if (next && next[0] !== g.to) jump(...next);
  }
  // He's heavy: when he lands, the words nearby jump.
  function thud(speed) {
    const act = acts[Math.round(at)];
    if (!act) return;
    const lift = clamp(speed / 12, 0.25, 1) * 20;
    $$('[data-thud]', act.el).forEach((el, i) => el.animate(
      { translate: ['0 0', `0 ${-lift / (1 + i * 0.35)}px`, '0 0'] },
      { duration: 460, delay: i * 26, easing: 'cubic-bezier(.3, .7, .4, 1)' }));
  }

  function step(dt) {
    const sitting = g.mode === 'sit' || g.mode === 'crouch' && g.y > 0.1;
    g.vp += (170 * ((sitting ? 1 : 0) - g.press) - 9.5 * g.vp) * dt;
    g.press = clamp(g.press + g.vp * dt, -0.6, 2);
    const squashTo = g.mode === 'crouch' ? 0.2 : drag ? drag.squash : 0;
    g.vs += ((drag ? 260 : 230) * (squashTo - g.squash) - (drag ? 24 : 11) * g.vs) * dt;
    g.squash = clamp(g.squash + g.vs * dt, -0.24, 0.4);
    const k = drag ? 260 : 150, c = drag ? 24 : 6.5;
    g.vlx += (k * ((drag ? drag.lean : 0) - g.leanX) - c * g.vlx) * dt;
    g.leanX += g.vlx * dt;
    if (g.mode === 'crouch') {
      g.crouch -= dt;
      if (g.crouch <= 0) leap();
    } else if (g.mode === 'air') {
      g.vy -= G * dt; g.y += g.vy * dt; g.x += g.vx * dt; g.z += g.vz * dt;
      g.roll = -g.vx * 0.045 * clamp(g.vy / 4, -1, 1);
      if (g.vy < 0 && g.y <= (g.to === 'floor' ? 0 : seat())) land(-g.vy);
    }
    if (g.mode === 'sit' || g.mode === 'crouch' && g.y > 0.1) g.y = seat();
  }

  /* ---------- His eyes ---------- */

  const eyes = structuredClone(EYES.hold);
  let open = 1, nextBlink = 3, blink = 0, awake = false;
  const look = { x: 0, y: 0 };
  function see(dt, now, act) {
    const pose = g.mode === 'air' && g.to === 'pile' && !settled ? 'hold'
      : drag ? 'hold' : isOpen && act.name === 'yours' ? 'welcome' : act.name === 'home' && awake ? 'awake' : act.eyes;
    const k = 1 - Math.exp(-dt * 16);
    EYES[pose].forEach((to, i) => {
      to.p.forEach((v, j) => { eyes[i].p[j] = mix(eyes[i].p[j], v, k); });
      eyes[i].r = mix(eyes[i].r, to.r, k);
    });
    if (now > nextBlink) { blink = now; nextBlink = now + 2.4 + Math.random() * 4; }
    const b = (now - blink) / 0.17;
    open = b < 1 && pose !== 'asleep' && pose !== 'welcome' ? mix(0.1, 1, Math.abs(b * 2 - 1)) : 1;
    // He watches the owner's windows, never the guest: he only follows your pointer while it's near the pile.
    const near = mouse && !drag && pose === 'duty' && mouse.y > screen.y + screen.s * 0.2 && Math.abs(mouse.x - screen.x) < screen.s * 1.6;
    const e = 1 - Math.exp(-dt * 8);
    look.x = mix(look.x, near ? clamp((mouse.x - screen.x) / screen.s, -1, 1) * 26 + 10 : 0, e);
    look.y = mix(look.y, near ? 12 : 0, e);
  }
  for (const a of $$('[data-wake]')) {
    for (const type of ['pointerenter', 'focus']) a.addEventListener(type, () => { awake = true; });
    for (const type of ['pointerleave', 'blur']) a.addEventListener(type, () => { awake = false; });
  }

  /* ---------- Try to move him ---------- */

  const grab = $('.grab'), quip = $('.quip');
  const NOPE = ['Nope.', 'Still nope.', 'Are you the owner?', 'He’s comfy.', 'Nice try.'];
  let drag = null, mouse = null, tries = 0, quiet = 0;
  const screen = { x: 0, y: 0, s: 1 };
  const rubber = (x, max) => Math.sign(x) * max * (1 - 1 / (Math.abs(x) * 0.8 / max + 1));
  const say = (text) => {
    quip.textContent = text;
    quip.classList.add('on');
    clearTimeout(quiet);
    quiet = setTimeout(() => quip.classList.remove('on'), 1300);
  };
  addEventListener('pointermove', (e) => { mouse = e.pointerType === 'mouse' ? { x: e.clientX, y: e.clientY } : null; }, { passive: true });
  grab.addEventListener('pointerdown', (e) => {
    if (drag || e.button !== 0 || g.mode === 'air') return;
    grab.setPointerCapture(e.pointerId);
    grab.classList.add('held');
    drag = { id: e.pointerId, x: e.clientX, y: e.clientY, lean: 0, squash: 0.05 };
  });
  grab.addEventListener('pointermove', (e) => {
    if (drag?.id !== e.pointerId) return;
    drag.lean = rubber((e.clientX - drag.x) / screen.s, 0.62);
    drag.squash = -rubber((drag.y - e.clientY) / screen.s, 0.2);
  });
  const drop = (e) => {
    if (drag?.id !== e.pointerId) return;
    const tried = Math.abs(drag.lean) + Math.abs(drag.squash) > 0.1;
    drag = null;
    grab.classList.remove('held');
    if (tried && g.mode === 'sit') say(NOPE[tries++ % NOPE.length]);
  };
  grab.addEventListener('pointerup', drop);
  grab.addEventListener('pointercancel', drop);

  onOpen = (open) => jump(open ? 'floor' : 'pile', open ? 0.75 : 0.9);
  onRefuse = () => { g.vlx += 5; say('Not you.'); };

  /* ---------- Every frame ---------- */

  let at = place(), was = Math.round(at), last = 0, settled = false, spread = 0, slow = 0;
  const tilt = { x: 0, y: 0 };
  setTimeout(() => { g.mode = 'air'; g.vy = -3; }, 260);

  function frame(ms) {
    requestAnimationFrame(frame);
    const now = ms / 1000, dt = Math.min(now - last, 0.05);
    last = now;
    const cover = sheet.getBoundingClientRect();
    const goal = place();
    if (cover.top <= 0 && cover.bottom >= stageH) {
      if (at === goal) return;
      at = goal; // draw once more, so the right colour shows round the sheet's corners
    }
    at = Math.abs(goal - at) > 1.5 ? goal : mix(at, goal, 1 - Math.exp(-dt * 11));
    const i = Math.min(Math.floor(at), acts.length - 2), t = at - i, a = acts[i], b = acts[i + 1], act = acts[Math.round(at)];

    if (Math.round(at) !== was) {
      was = Math.round(at);
      if (act.name !== 'yours') setOpen(false);
      if (act.name === 'hand' && g.mode === 'sit') jump('pile', 0.55);
    }
    // On phones the last Gus scrolls away with the page, so he's never behind the words.
    const gone = b.scrolls && t > 0.99 ? Math.max(0, scrollY - b.top) : 0;
    if (gone > stageH) return;
    const borrow = acts[1], p = (scrollY - borrow.top) / (borrow.end - borrow.top);
    guests.forEach((el, n) => el.classList.toggle('on', p > 0.02 + n * 0.17 && p < 1.5));

    for (let s = 0, n = Math.ceil(dt / 0.004); s < n; s++) step(dt / n);
    if (g.mode === 'sit') settled = true;

    // When he hops off, step back so there's room for him beside the pile.
    spread = mix(spread, isOpen && act.name === 'yours' ? 1 : 0, 1 - Math.exp(-dt * 5));
    const scale = mix(a.scale, b.scale, t) * mix(1, 0.6, spread);
    tilt.x = mix(tilt.x, mouse ? mouse.x / vw - 0.5 : 0, 1 - Math.exp(-dt * 4));
    tilt.y = mix(tilt.y, mouse ? mouse.y / vh - 0.5 : 0, 1 - Math.exp(-dt * 4));
    const view = {
      w: vw, h: stageH, dpr, scale,
      cx: mix(a.x, b.x, t),
      cy: mix(a.floor, b.floor, t) - 1.2 * scale - gone,
      yaw: mix(a.yaw, b.yaw, t) + tilt.x * 0.16,
      pitch: mix(a.pitch, b.pitch, t) + tilt.y * 0.06,
      atX: spread * 1.04, atY: 1.15,
      bg: a.bg.map((c, n) => mix(c, b.bg[n], t)),
    };
    see(dt, now, act);
    const breath = g.mode === 'sit' || g.mode === 'floor' ? Math.sin(now * (act.name === 'home' && !awake ? 1.3 : 1.9)) * 0.009 : 0;
    scene.draw({
      press: g.press, x: g.x, y: g.y, z: g.z, yaw: mix(a.turn, b.turn, t), roll: g.roll,
      squash: g.squash + breath, leanX: g.leanX, leanZ: g.leanZ,
      contact: g.mode === 'air' ? clamp(1 - (g.y - (g.x > 1 ? 0 : seat())) * 3) : 1,
      open, eyes: eyes.map((e) => ({ r: e.r, p: e.p.map((v, j) => v + (j % 2 ? look.y : look.x)) })),
    }, view);

    screen.s = scale;
    screen.x = view.cx + (g.x - view.atX) * scale * Math.cos(view.yaw);
    screen.y = view.cy - (g.y + 0.82 - view.atY) * scale;
    grab.style.transform = `translate(${screen.x - 0.92 * scale}px, ${screen.y - 0.82 * scale}px) scale(${1.84 * scale / 100}, ${1.62 * scale / 100})`;
    quip.style.transform = `translate(${Math.min(screen.x + 0.5 * scale, vw - quip.offsetWidth - 16)}px, ${Math.max(84, screen.y - 1.02 * scale)}px)`;

    // If this machine can't keep up, draw fewer pixels.
    if (settled) {
      slow = mix(slow, dt > 0.024 ? 1 : 0, 0.03);
      if (slow > 0.6 && dpr > 1) { dpr = Math.max(1, dpr - 0.5); slow = 0; }
    }
  }
  requestAnimationFrame((ms) => { last = ms / 1000; frame(ms); });
}
