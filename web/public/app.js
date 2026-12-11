/*
 * MoonBeat web demo, driven by the ported phira play core (MoonBit).
 *
 * Per frame the host asks the kernel for two things:
 *   mb_port_frame(id, t, ...) -> the exact state phira would submit to the GPU
 *   mb_judge_update(id, t)    -> the judgements phira's Judge::update produced
 * JavaScript only rasterises the returned matrices, plays audio and forwards
 * input. There is no note timing, hit window, combo or scoring math here.
 *
 * Drawing follows prpr/src/core/note.rs and core/line.rs:
 *   - click / drag / flick: draw_center, dest = 2 * note_width wide
 *   - hold: body / head / tail sliced out of hold.png with the respack atlas
 *   - judgement line: solid quad of half_thickness, length 4.0 * scale
 * The textures are phira's default respack, fetched by scripts/fetch-respack.mjs
 * (not redistributed here). Without them the renderer falls back to vector art.
 */
(() => {
  "use strict";

  const canvas = document.getElementById("game");
  const ctx = canvas.getContext("2d");
  const W = canvas.width, H = canvas.height;

  // phira `NOTE_WIDTH_RATIO_BASE` (prpr/src/core.rs) × config.note_scale
  const NOTE_SCALE = 0.13175016;
  // phira camera: zoom (1, -asp) with W = asp * H, so both axes scale by W / 2.
  const PROJ = W / 2;

  const COLORS = {
    gold: "#ecdc9f",       // phira colorPerfect
    blue: "#b4e1ff",       // phira colorGood
    white: "#ffffff",
    click: "#3b8ed0",
    drag: "#e0c336",
    flick: "#d8302f",
    hold: "#4aa3e0",
  };

  // --- DOM refs ------------------------------------------------------------
  const overlay = document.getElementById("overlay");
  const overlayBody = document.getElementById("overlay-body");
  const startBtn = document.getElementById("start-btn");
  const engineStatus = document.getElementById("engine-status");
  const elScore = document.getElementById("score");
  const elAcc = document.getElementById("acc");
  const elCombo = document.getElementById("combo");
  const elComboWrap = document.getElementById("combo-wrap");
  const elBar = document.getElementById("progress-bar");
  const elPause = document.getElementById("pause");

  // --- Kernel bridge -------------------------------------------------------
  const kernelReady =
    typeof globalThis.mb_port_load === "function" &&
    typeof globalThis.mb_port_frame === "function" &&
    typeof globalThis.mb_judge_update === "function";
  engineStatus.textContent = kernelReady
    ? `内核已就绪 · v${globalThis.mb_version()} · phira 移植版`
    : "内核加载失败，请确认 web.js 与 index.html 同目录";
  startBtn.disabled = !kernelReady;

  // --- Respack -------------------------------------------------------------
  // phira's default respack (assets/respack). `holdAtlas: [50, 50]` marks the
  // head / tail band heights inside hold.png, `hitFx: [8, 7]` the hit spark
  // atlas grid.
  const RES = {
    ready: false,
    click: null, drag: null, flick: null, hold: null, hitFx: null,
    holdAtlas: [50, 50],
    hitFxGrid: [8, 7],
    hitFxScale: 0.9,
  };

  function loadImage(src) {
    return new Promise((resolve) => {
      const img = new Image();
      img.onload = () => resolve(img);
      img.onerror = () => resolve(null);
      img.src = src;
    });
  }

  async function loadRespack() {
    const [info, click, drag, flick, hold, hitFx] = await Promise.all([
      fetch("respack/info.yml").then((r) => (r.ok ? r.text() : "")).catch(() => ""),
      loadImage("respack/click.png"),
      loadImage("respack/drag.png"),
      loadImage("respack/flick.png"),
      loadImage("respack/hold.png"),
      loadImage("respack/hit_fx.png"),
    ]);
    if (!click || !drag || !flick || !hold || !hitFx) return false;

    // info.yml is flat `key: [a, b]` / `key: value` — no yaml dependency needed.
    const pair = (key, fallback) => {
      const m = info.match(new RegExp(`^\\s*${key}\\s*:\\s*\\[\\s*(\\d+)\\s*,\\s*(\\d+)\\s*\\]`, "m"));
      return m ? [Number(m[1]), Number(m[2])] : fallback;
    };
    const scalar = (key, fallback) => {
      const m = info.match(new RegExp(`^\\s*${key}\\s*:\\s*([\\d.]+)`, "m"));
      return m ? Number(m[1]) : fallback;
    };
    RES.holdAtlas = pair("holdAtlas", RES.holdAtlas);
    RES.hitFxGrid = pair("hitFx", RES.hitFxGrid);
    RES.hitFxScale = scalar("hitFxScale", RES.hitFxScale);

    Object.assign(RES, { click, drag, flick, hold, hitFx, ready: true });
    return true;
  }

  // Tinted copies are cached: chart colours are few and repetitious.
  const tintCache = new Map();
  function tinted(img, r, g, b) {
    if (r > 0.999 && g > 0.999 && b > 0.999) return img;
    const key = `${img.src}|${r.toFixed(3)}|${g.toFixed(3)}|${b.toFixed(3)}`;
    let out = tintCache.get(key);
    if (out) return out;
    out = document.createElement("canvas");
    out.width = img.width; out.height = img.height;
    const c = out.getContext("2d");
    c.drawImage(img, 0, 0);
    c.globalCompositeOperation = "multiply";
    c.fillStyle = `rgb(${Math.round(r * 255)},${Math.round(g * 255)},${Math.round(b * 255)})`;
    c.fillRect(0, 0, out.width, out.height);
    c.globalCompositeOperation = "destination-in";
    c.drawImage(img, 0, 0);
    tintCache.set(key, out);
    return out;
  }

  // --- Audio ---------------------------------------------------------------
  let audioCtx = null;
  function initAudio() {
    if (!audioCtx) audioCtx = new (window.AudioContext || window.webkitAudioContext)();
    if (audioCtx.state === "suspended") audioCtx.resume();
  }
  function beep(freq, when, dur, vol, type) {
    if (!audioCtx) return;
    const osc = audioCtx.createOscillator();
    const gain = audioCtx.createGain();
    osc.type = type || "triangle";
    osc.frequency.setValueAtTime(freq, when);
    gain.gain.setValueAtTime(0.0001, when);
    gain.gain.linearRampToValueAtTime(vol, when + 0.006);
    gain.gain.exponentialRampToValueAtTime(0.0001, when + dur);
    osc.connect(gain).connect(audioCtx.destination);
    osc.start(when); osc.stop(when + dur + 0.02);
  }

  // --- State ---------------------------------------------------------------
  let chartId = -1;
  let total = 0;
  let stats = null;
  let startTime = 0, running = false, paused = false, songEnd = 0, rafId = 0;
  let hitFx = [];         // hit spark animations
  let shake = 0, motes = [];
  let heldKeys = 0;
  let lastFrame = null;   // last kernel frame (for hit fx placement)
  // `frame.l` is z-sorted, so its array position is NOT the judge-line id.
  let frameLineMap = new Map();
  let comboPulse = 0;

  const KEY_LANE = { d: 0, f: 1, j: 2, k: 3 };
  const LANE_PITCH = [392, 440, 494, 587];
  // phira's `res.config.speed`; feeds both the touch hit window and the commit
  // offset (the kernel divides `t - note.time` by it).
  const SPEED = 1.0;
  // RPE notes carry no colour of their own; the respack artwork is already
  // tinted, so phira draws them with a white tint.
  const NOTE_TINT = { r: 1, g: 1, b: 1 };

  for (let i = 0; i < 40; i++) {
    motes.push({
      x: Math.random() * W, y: Math.random() * H,
      r: 0.4 + Math.random() * 1.6, s: 0.05 + Math.random() * 0.18,
      a: 0.08 + Math.random() * 0.28,
    });
  }

  function laneFromX(x) {
    return Math.max(0, Math.min(3, Math.floor(((x + 1) / 2) * 4)));
  }

  function loadChart() {
    const src = window.CHART_RPE || "";
    chartId = globalThis.mb_port_load(src);
    if (chartId < 0) throw new Error(globalThis.mb_port_error());
    if (globalThis.mb_judge_new(chartId) < 0) throw new Error("judge session 创建失败");
    // `res.config.speed` + screen aspect: the touch path inverts each line's
    // transform with this aspect, so it must match `mb_port_frame`.
    globalThis.mb_judge_config(chartId, SPEED, W / H);
    total = globalThis.mb_port_count(chartId);
    songEnd = globalThis.mb_port_end(chartId);
  }

  function reset() {
    globalThis.mb_judge_reset(chartId);
    globalThis.mb_judge_config(chartId, SPEED, W / H);
    stats = null;
    hitFx = [];
    shake = 0; heldKeys = 0; comboPulse = 0; lastFrame = null; frameLineMap = new Map();
    activePointers.clear();
    elScore.textContent = "0000000";
    elAcc.textContent = "100.00%";
    elCombo.textContent = "0";
    elComboWrap.classList.remove("show");
  }

  function nowSec() { return audioCtx ? audioCtx.currentTime - startTime : 0; }

  function startGame() {
    if (!kernelReady) return;
    initAudio();
    try {
      if (chartId < 0) loadChart();
    } catch (e) {
      engineStatus.textContent = "谱面解析失败: " + e.message;
      return;
    }
    reset();
    overlay.classList.add("hidden");
    startTime = audioCtx.currentTime + 1.15;
    running = true;
    paused = false;
    cancelAnimationFrame(rafId);
    rafId = requestAnimationFrame(loop);
  }

  // --- Judgement -----------------------------------------------------------
  // Everything below only reacts to what the kernel already decided.
  function lineColor() {
    // phira: the judgement line doubles as the AP / FC indicator
    if (!stats) return COLORS.gold;
    if (stats.g === 0 && stats.b === 0 && stats.m === 0) return COLORS.gold;
    if (stats.b === 0 && stats.m === 0) return COLORS.blue;
    return COLORS.white;
  }

  // World (x, 0) on the given line -> screen pixels.
  function linePointToScreen(lineId, x) {
    const l = frameLineMap.get(lineId);
    if (!l) return { x: W / 2 + x * PROJ, y: H / 2 };
    const wx = l.a * x + l.c * 0 + l.tx;
    const wy = l.b * x + l.d * 0 + l.ty;
    return { x: W / 2 + wx * PROJ, y: H / 2 - wy * PROJ };
  }

  // Exact screen point of a note's origin: line matrix * note local origin.
  // The kernel emits `li` (line id) and `n` (note index) with every event.
  function noteScreenPoint(ev) {
    const f = lastFrame;
    const l = f && frameLineMap.get(ev.li);
    if (l) {
      for (const n of f.n) {
        if (n.li === ev.li && n.id === ev.n) {
          const wx = l.a * n.e + l.c * n.f + l.tx;
          const wy = l.b * n.e + l.d * n.f + l.ty;
          return { x: W / 2 + wx * PROJ, y: H / 2 - wy * PROJ };
        }
      }
    }
    return linePointToScreen(ev.li || 0, ev.x);
  }

  function hexToRgb(hex) {
    const n = parseInt(hex.slice(1), 16);
    return { r: ((n >> 16) & 255) / 255, g: ((n >> 8) & 255) / 255, b: (n & 255) / 255 };
  }

  function applyEvent(ev) {
    const grade = ev.g;
    // -2: hold spark. phira emits one every 0.15/speed while the hold is live;
    // it carries no grade, so no beep, no shake, just a small gold spark.
    if (grade === -2) {
      const p = noteScreenPoint(ev);
      hitFx.push({
        x: p.x, y: p.y,
        age: 0,
        life: HITFX_LIFE * 0.55,
        rgb: hexToRgb(COLORS.gold),
        scale: 0.58,
      });
      return;
    }
    const lane = laneFromX(ev.x);
    if (grade < 0) {
      beep(LANE_PITCH[lane], audioCtx.currentTime, 0.05, 0.05);
      return;
    }
    if (grade === 3) return; // miss: phira relies on the line colour
    const p = noteScreenPoint(ev);
    const tint = grade === 0 ? COLORS.gold : COLORS.blue;
    hitFx.push({
      x: p.x, y: p.y,
      age: 0,
      life: HITFX_LIFE,
      rgb: hexToRgb(tint),
      scale: 1,
    });    beep(LANE_PITCH[lane], audioCtx.currentTime, 0.08, 0.09);
    if (grade === 0) shake = Math.min(shake + 1.2, 3);
  }

  function updateHud() {
    if (!stats) return;
    elScore.textContent = String(stats.score).padStart(7, "0");
    elAcc.textContent = (stats.acc * 100).toFixed(2) + "%";
    // phira shows combo only from 3 upward
    if (stats.combo >= 3) {
      elComboWrap.classList.add("show");
      if (elCombo.dataset.v !== String(stats.combo)) {
        elCombo.dataset.v = String(stats.combo);
        elCombo.textContent = String(stats.combo);
        comboPulse = 1;
      }
    } else {
      elComboWrap.classList.remove("show");
    }
  }

  // --- Rendering -----------------------------------------------------------
  // World space (phira): x in [-1, 1], y up, judge line at y = 0.
  // Screen: x_px = W/2 + x*W/2, y_px = H/2 - y*W/2  (uniform: y also uses W/2).
  function applyMatrix(a, b, c, d, e, f) {
    ctx.setTransform(PROJ * a, -PROJ * b, PROJ * c, -PROJ * d,
      W / 2 + PROJ * e, H / 2 - PROJ * f);
  }

  // Draw a texture slice into the world rect whose BOTTOM-LEFT corner is
  // (x, y) and which spans w to the right and h upward. Inside the note matrix
  // local +y points up on screen, so the slice is drawn with a negative height
  // to keep the artwork upright (phira's `flip_y: true`).
  function texRect(img, sx, sy, sw, sh, x, y, w, h) {
    if (h <= 0 || w <= 0) return;
    ctx.drawImage(img, sx, sy, sw, sh, x, y + h, w, -h);
  }

  function drawBackground(t) {
    const base = ctx.createLinearGradient(0, 0, 0, H);
    base.addColorStop(0, "#121b20");
    base.addColorStop(0.5, "#0a1013");
    base.addColorStop(1, "#05080a");
    ctx.fillStyle = base; ctx.fillRect(0, 0, W, H);

    const blobs = [
      { x: 0.34 * W + Math.sin(t * 0.07) * 16, y: 0.30 * H, r: 260, c: "rgba(72,120,132,0.16)" },
      { x: 0.70 * W + Math.cos(t * 0.05) * 20, y: 0.62 * H, r: 300, c: "rgba(132,110,70,0.10)" },
    ];
    for (const b of blobs) {
      const g = ctx.createRadialGradient(b.x, b.y, 0, b.x, b.y, b.r);
      g.addColorStop(0, b.c);
      g.addColorStop(1, "rgba(0,0,0,0)");
      ctx.fillStyle = g; ctx.fillRect(0, 0, W, H);
    }

    for (const m of motes) {
      m.y -= m.s;
      if (m.y < -3) { m.y = H + 3; m.x = Math.random() * W; }
      ctx.fillStyle = `rgba(255,255,255,${m.a})`;
      ctx.beginPath(); ctx.arc(m.x, m.y, m.r, 0, Math.PI * 2); ctx.fill();
    }
    const v = ctx.createRadialGradient(W / 2, H / 2, H * 0.28, W / 2, H / 2, H * 0.8);
    v.addColorStop(0, "rgba(0,0,0,0)");
    v.addColorStop(1, "rgba(0,0,0,0.5)");
    ctx.fillStyle = v; ctx.fillRect(0, 0, W, H);
  }

  // --- Vector fallback (used when the respack is not fetched) ---------------
  function hexCap(cx, cy, r, fill) {
    ctx.beginPath();
    for (let i = 0; i < 6; i++) {
      const a = Math.PI / 6 + i * Math.PI / 3;
      const px = cx + Math.cos(a) * r, py = cy + Math.sin(a) * r;
      if (i === 0) ctx.moveTo(px, py); else ctx.lineTo(px, py);
    }
    ctx.closePath();
    ctx.fillStyle = fill; ctx.fill();
    ctx.strokeStyle = "rgba(255,255,255,.9)"; ctx.lineWidth = r * 0.14; ctx.stroke();
  }
  function noteBar(x, y, w, h, color) {
    const L = x - w / 2, R = x + w / 2, inset = h * 0.75;
    ctx.beginPath();
    ctx.moveTo(L + inset, y - h / 2);
    ctx.lineTo(R - inset, y - h / 2);
    ctx.lineTo(R, y);
    ctx.lineTo(R - inset, y + h / 2);
    ctx.lineTo(L + inset, y + h / 2);
    ctx.lineTo(L, y);
    ctx.closePath();
    ctx.fillStyle = color; ctx.fill();
    ctx.strokeStyle = "rgba(255,255,255,.85)"; ctx.lineWidth = h * 0.10; ctx.stroke();
  }

  function drawVectorNote(kind, s) {
    const h = s * 0.17;
    // kernel numbering (`kind_int`): 0 click, 1 hold, 2 drag, 3 flick
    if (kind === 3) {           // flick
      noteBar(-s * 0.54, 0, s * 0.92, h * 2, COLORS.flick);
      noteBar(s * 0.54, 0, s * 0.92, h * 2, COLORS.flick);
      hexCap(-s, 0, h * 0.72, COLORS.flick);
      hexCap(s, 0, h * 0.72, COLORS.flick);
    } else if (kind === 2) {    // drag
      noteBar(0, 0, s * 2, h * 2, COLORS.drag);
      hexCap(-s, 0, h * 0.72, COLORS.drag);
      hexCap(s, 0, h * 0.72, COLORS.drag);
    } else {                    // click
      noteBar(0, 0, s * 2, h * 2, COLORS.click);
      hexCap(-s, 0, h * 0.72, COLORS.click);
      hexCap(s, 0, h * 0.72, COLORS.click);
    }
  }

  // --- Sprite notes --------------------------------------------------------
  function drawSpriteNote(kind, s, color) {
    // kernel numbering (`kind_int`): 0 click, 1 hold, 2 drag, 3 flick
    const img = kind === 3 ? RES.flick : kind === 2 ? RES.drag : RES.click;
    const tex = tinted(img, color.r, color.g, color.b);
    const hw = s;
    const hh = s * img.height / img.width;
    texRect(tex, 0, 0, img.width, img.height, -hw, -hh, hw * 2, hh * 2);
  }

  function drawHold(s, bottom, top, headOn, color) {
    const img = RES.hold;
    const tex = tinted(img, color.r, color.g, color.b);
    const ratio = img.height / img.width;
    const [tailBand, headBand] = RES.holdAtlas;  // atlas[0] = tail, atlas[1] = head
    const headH = (headBand / img.height) * s * ratio;
    const tailH = (tailBand / img.height) * s * ratio;

    // body: middle band
    const bodySrcY = headBand;
    const bodySrcH = img.height - headBand - tailBand;
    texRect(tex, 0, bodySrcY, img.width, bodySrcH, -s, bottom, s * 2, top - bottom);

    // head: the light rounded cap, drawn just below the body
    if (headOn) {
      texRect(tex, 0, 0, img.width, headBand, -s, bottom - headH * 2, s * 2, headH * 2);
    }
    // tail: the deeper cap, drawn upward from the top of the body
    texRect(tex, 0, img.height - tailBand, img.width, tailBand, -s, top, s * 2, tailH * 2);
  }

  // --- Hit sparks (hit_fx.png swing animation) -----------------------------
  const HITFX_LIFE = 0.34;
  function drawHitFx(dt) {
    if (!RES.ready) return;
    const [cols, rows] = RES.hitFxGrid;
    const fw = RES.hitFx.width / cols;
    const fh = RES.hitFx.height / rows;
    const frames = cols * rows;

    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.globalCompositeOperation = "lighter";
    hitFx = hitFx.filter((f) => f.age < f.life);
    for (const f of hitFx) {
      f.age += dt;
      const p = Math.min(1, f.age / f.life);
      const frame = Math.min(frames - 1, Math.floor(p * frames));
      const col = frame % cols, row = Math.floor(frame / cols);
      // grows fast then settles, fades out on the tail of the animation
      const grow = 0.55 + 0.85 * Math.sqrt(p);
      const r = PROJ * NOTE_SCALE * grow * 1.15 * RES.hitFxScale * (f.scale || 1);
      const alpha = p < 0.55 ? 1 : 1 - (p - 0.55) / 0.45;
      ctx.globalAlpha = alpha * 0.85;
      const tex = tinted(RES.hitFx, f.rgb.r, f.rgb.g, f.rgb.b);
      ctx.drawImage(tex, col * fw, row * fh, fw, fh, f.x - r, f.y - r, r * 2, r * 2);
    }
    ctx.globalAlpha = 1;
    ctx.globalCompositeOperation = "source-over";
  }

  // --- Frame ---------------------------------------------------------------
  function drawFrame(frame) {
    for (const l of frame.l) {
      if (l.al <= 0.004) continue;
      const color = l.hc
        ? `rgba(${Math.round(l.cr * 255)},${Math.round(l.cg * 255)},${Math.round(l.cb * 255)},1)`
        : lineColor();
      applyMatrix(l.a, l.b, l.c, l.d, l.tx, l.ty);
      ctx.globalAlpha = Math.max(0, Math.min(1, l.al));
      ctx.fillStyle = color;
      // phira: draw_line(-len, 0, len, 0, thickness, color)
      ctx.fillRect(-l.ln, -l.th, l.ln * 2, l.th * 2);
      // soft bloom (phira does this in a post-process pass, we fake it inline)
      if (l.ty > -2) {
        const g = ctx.createLinearGradient(0, -l.th * 5, 0, l.th * 5);
        g.addColorStop(0, "rgba(0,0,0,0)");
        g.addColorStop(0.42, color);
        g.addColorStop(0.58, color);
        g.addColorStop(1, "rgba(0,0,0,0)");
        ctx.save();
        ctx.globalCompositeOperation = "lighter";
        ctx.globalAlpha = Math.min(1, l.al) * 0.34;
        ctx.fillStyle = g;
        ctx.fillRect(-l.ln, -l.th * 5, l.ln * 2, l.th * 10);
        ctx.restore();
      }
      ctx.globalAlpha = 1;
    }

    const ordered = frame.n.slice().sort((p, q) => p.o - q.o);
    for (const n of ordered) {
      if (n.al <= 0.004) continue;
      applyMatrix(n.a, n.b, n.c, n.d, n.e, n.f);
      ctx.globalAlpha = Math.max(0, Math.min(1, n.al));
      const color = NOTE_TINT;
      if (n.k === 1) {
        if (RES.ready) drawHold(n.s, n.hb, n.ht, n.hh, color);
        else {
          const bw = n.s * 0.46;
          const g = ctx.createLinearGradient(0, n.hb, 0, n.ht);
          g.addColorStop(0, "rgba(74,163,224,0.95)");
          g.addColorStop(1, "rgba(255,255,255,0.9)");
          ctx.fillStyle = g;
          ctx.fillRect(-bw, n.hb, bw * 2, n.ht - n.hb);
        }
      } else if (RES.ready) {
        drawSpriteNote(n.k, n.s, color);
      } else {
        drawVectorNote(n.k, n.s);
      }
      ctx.globalAlpha = 1;
    }
    ctx.setTransform(1, 0, 0, 1, 0, 0);
  }

  function frameAt(t) {
    return JSON.parse(globalThis.mb_port_frame(chartId, Math.max(0, t), W / H, 1.0, NOTE_SCALE));
  }

  // --- Main loop -----------------------------------------------------------
  let prevFrame = 0;
  function loop(ts) {
    if (!running) return;
    const dt = prevFrame ? Math.min(0.05, (ts - prevFrame) / 1000) : 0.016;
    prevFrame = ts;
    const t = nowSec();

    if (!paused) {
      const events = JSON.parse(globalThis.mb_judge_update(chartId, t));
      for (const ev of events) applyEvent(ev);
      stats = JSON.parse(globalThis.mb_judge_stats(chartId));
      updateHud();
    }

    ctx.setTransform(1, 0, 0, 1, 0, 0);
    drawBackground(t);
    ctx.save();
    if (shake > 0.2) {
      ctx.translate((Math.random() - 0.5) * shake, (Math.random() - 0.5) * shake);
      shake *= 0.86;
    }
    if (chartId >= 0) {
      if (!paused) {
        lastFrame = frameAt(t);
        frameLineMap = new Map();
        for (const l of lastFrame.l) frameLineMap.set(l.id, l);
      }
      if (lastFrame) drawFrame(lastFrame);
    }
    ctx.restore();
    if (!paused) drawHitFx(dt);

    if (comboPulse > 0) {
      comboPulse = Math.max(0, comboPulse - dt * 5);
      const s = 1 + 0.16 * comboPulse;
      elCombo.style.transform = `scale(${s.toFixed(3)})`;
    }

    elBar.style.width = (Math.max(0, Math.min(1, t / songEnd)) * 100).toFixed(2) + "%";

    if (t > songEnd + 0.8) { finish(); return; }
    rafId = requestAnimationFrame(loop);
  }

  function finish() {
    running = false;
    cancelAnimationFrame(rafId);
    stats = stats || JSON.parse(globalThis.mb_judge_stats(chartId));
    const rank = stats.acc >= 0.999 ? "φ" : stats.acc >= 0.98 ? "EX" : stats.acc >= 0.92 ? "AA" : "A";
    overlay.classList.remove("hidden");
    overlayBody.innerHTML = `
      <div class="result-score">${String(stats.score).padStart(7, "0")}</div>
      <div class="result-line">RANK <b>${rank}</b> · ACCURACY <b>${(stats.acc * 100).toFixed(2)}%</b></div>
      <div class="result-line">MAX COMBO <b>${stats.max}/${stats.total}</b></div>
      <div class="result-line">PERFECT <b>${stats.p}</b> · GOOD <b>${stats.g}</b> · BAD <b>${stats.b}</b> · MISS <b>${stats.m}</b></div>
      <div class="result-line">判定 / 计分 / 音符位置均由 <b>MoonBit 移植内核</b>计算</div>
    `;
    startBtn.textContent = "REPLAY";
    engineStatus.textContent = `内核 v${globalThis.mb_version()} · ${total} 音符`;
  }

  // --- Input ---------------------------------------------------------------
  // phira routes pointer / mouse input through the touch path (the "clicks &
  // flicks" block of `Judge::update`) and keys through the `keys_down` path.
  // Both are live at the same time; nothing here decides a judgement itself.
  const activePointers = new Set();

  function canPlay() {
    // the 1.15 s lead-in runs with negative music time
    return running && !paused && nowSec() >= 0;
  }

  function emit(raw) {
    for (const ev of JSON.parse(raw)) applyEvent(ev);
  }

  function press() {
    if (!canPlay()) return;
    heldKeys++;
    globalThis.mb_judge_key(chartId, nowSec());
  }

  function release() {
    if (heldKeys > 0) heldKeys--;
    if (!running || paused) return;
    globalThis.mb_judge_release(chartId);
  }

  window.addEventListener("keydown", (e) => {
    const k = e.key.toLowerCase();
    if (k in KEY_LANE && !e.repeat) {
      e.preventDefault();
      press();
    }
  });
  window.addEventListener("keyup", (e) => {
    const k = e.key.toLowerCase();
    if (k in KEY_LANE) release();
  });

  // Normalised device coordinates, (-1,-1) bottom-left .. (1,1) top-right,
  // which is what the kernel inverts into each line's local frame.
  function ndcOf(e) {
    const r = canvas.getBoundingClientRect();
    const w = Math.max(1, r.width);
    const h = Math.max(1, r.height);
    return {
      x: ((e.clientX - r.left) / w) * 2 - 1,
      y: 1 - ((e.clientY - r.top) / h) * 2,
    };
  }

  // phira converts pointer timestamps with `t - (uptime - event_time) * spd`.
  // We need the same: several pointermoves can land inside one animation frame,
  // and with a single frame time they would all report dt = 0 and the flick
  // tracker would never fire.
  function eventSec(e) {
    const lag = (performance.now() - e.timeStamp) / 1000;
    const v = nowSec() - lag;
    return v > 0 ? v : 0;
  }

  canvas.addEventListener("pointerdown", (e) => {
    if (!canPlay()) return;
    e.preventDefault();
    if (canvas.setPointerCapture) {
      try { canvas.setPointerCapture(e.pointerId); } catch (_) { /* ignore */ }
    }
    activePointers.add(e.pointerId);
    const p = ndcOf(e);
    emit(globalThis.mb_judge_touch_down(chartId, e.pointerId, p.x, p.y, eventSec(e)));
  });

  canvas.addEventListener("pointermove", (e) => {
    if (!activePointers.has(e.pointerId) || !canPlay()) return;
    const p = ndcOf(e);
    emit(globalThis.mb_judge_touch_move(chartId, e.pointerId, p.x, p.y, eventSec(e)));
  });

  function pointerEnd(e) {
    if (!activePointers.has(e.pointerId)) return;
    activePointers.delete(e.pointerId);
    if (!running) return;
    globalThis.mb_judge_touch_up(chartId, e.pointerId);
  }
  canvas.addEventListener("pointerup", pointerEnd);
  canvas.addEventListener("pointercancel", pointerEnd);
  // a finger can lift outside the canvas
  window.addEventListener("pointerup", pointerEnd);

  startBtn.addEventListener("click", startGame);
  elPause.addEventListener("click", () => {
    if (!running) return;
    paused = !paused;
    if (paused) {
      while (heldKeys > 0) { heldKeys--; globalThis.mb_judge_release(chartId); }
      for (const id of activePointers) globalThis.mb_judge_touch_up(chartId, id);
      activePointers.clear();
    }
    if (!audioCtx) return;
    if (paused) audioCtx.suspend(); else audioCtx.resume();
  });
  window.addEventListener("blur", () => {
    while (heldKeys > 0) { heldKeys--; globalThis.mb_judge_release(chartId); }
    for (const id of activePointers) globalThis.mb_judge_touch_up(chartId, id);
    activePointers.clear();
  });

  // --- Boot ----------------------------------------------------------------
  // Small read-only hook for the headless e2e script.
  globalThis.__moonbeat = {
    time: () => (running ? nowSec() : -1),
    frame: () => (chartId >= 0 ? frameAt(Math.max(0, nowSec())) : null),
    respack: () => RES.ready,
    fx: () => hitFx.length,
    pointers: () => activePointers.size,
    chartId: () => chartId,
  };
  (async () => {
    const ok = await loadRespack();
    try {
      loadChart();
      engineStatus.textContent =
        `内核已就绪 · v${globalThis.mb_version()} · ${total} 音符 · phira 移植版` +
        (ok ? "" : " · 贴图未加载（向量回退）");
    } catch (e) {
      engineStatus.textContent = "谱面解析失败: " + e.message;
    }
    drawBackground(0);
  })();
})();
