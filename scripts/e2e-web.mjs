// Headless end-to-end check of the web demo using a locally installed Chrome.
// Verifies: kernel globals load, the chart parses via MoonBit, the ported core
// produces frames, pointer (touch) input drives real judgements, and the HUD
// numbers come from the kernel.
//
// Prerequisites (dev-only, not needed to play):
//   npm install --no-save playwright-core
//   start the server first: sh scripts/play.sh / scripts/play.ps1
// Override paths with env vars CHROME_PATH and PLAYWRIGHT_CORE_PATH.
import { createRequire } from "node:module";
const require = createRequire(import.meta.url);

let playwrightCore;
try {
  playwrightCore = require("playwright-core");
} catch (e) {
  const custom = process.env.PLAYWRIGHT_CORE_PATH;
  if (custom) playwrightCore = require(custom);
  else throw new Error("playwright-core not found. Run: npm install --no-save playwright-core");
}
const { chromium } = playwrightCore;

const CHROME = process.env.CHROME_PATH ||
  "C:/Program Files/Google/Chrome/Application/chrome.exe";
const URL = "http://127.0.0.1:8765/index.html";

const browser = await chromium.launch({ executablePath: CHROME, headless: true });
const page = await browser.newPage({ viewport: { width: 600, height: 820 } });
const errors = [];
page.on("pageerror", (e) => errors.push("pageerror: " + e.message));
page.on("console", (m) => { if (m.type() === "error") errors.push("console: " + m.text()); });

await page.goto(URL, { waitUntil: "domcontentloaded" });

const status = await page.locator("#engine-status").textContent();
console.log("engine status:", status);
const globals = await page.evaluate(() => ({
  portLoad: typeof globalThis.mb_port_load,
  portFrame: typeof globalThis.mb_port_frame,
  judgeNew: typeof globalThis.mb_judge_new,
  judgeUpdate: typeof globalThis.mb_judge_update,
  judgeStats: typeof globalThis.mb_judge_stats,
  touchDown: typeof globalThis.mb_judge_touch_down,
  touchMove: typeof globalThis.mb_judge_touch_move,
  touchUp: typeof globalThis.mb_judge_touch_up,
  judgeConfig: typeof globalThis.mb_judge_config,
  version: typeof globalThis.mb_version === "function" ? globalThis.mb_version() : null,
  chartNotes: typeof window.CHART_RPE === "string"
    ? JSON.parse(window.CHART_RPE).judgeLineList[0].notes.length
    : -1,
}));
console.log("kernel globals:", JSON.stringify(globals));

// The ported core must parse the RPE chart inside the browser, produce a frame,
// run a judgement frame and expose the pointer API the page drives.
const ported = await page.evaluate(() => {
  const id = globalThis.mb_port_load(window.CHART_RPE);
  if (id < 0) return { ok: false, err: globalThis.mb_port_error() };
  const frame = globalThis.mb_port_frame(id, 12.0, 0.72, 1.0, 0.13175016);
  const judgeId = globalThis.mb_judge_new(id);
  const events = globalThis.mb_judge_update(judgeId, 12.0);
  const stats = globalThis.mb_judge_stats(judgeId);
  return {
    ok: true,
    id,
    count: globalThis.mb_port_count(id),
    lines: globalThis.mb_port_lines(id),
    end: globalThis.mb_port_end(id),
    frameOk: typeof frame === "string" && frame.length > 20,
    judgeId,
    eventsOk: typeof events === "string" && events.startsWith("["),
    statsOk: typeof stats === "string" && stats.includes("\"score\""),
    ...(() => {
      // Hold sparks: press a hold note and count GRADE_HOLD_PARTICLE (-2)
      // against real commits (>= 0). Sparks must never score.
      const sched = JSON.parse(globalThis.mb_port_schedule(id));
      const hold = sched.find((n) => n.k === 1);
      if (!hold) return { holdSparks: -1, holdCommits: -1 };
      globalThis.mb_judge_reset(judgeId);
      globalThis.mb_judge_update(judgeId, hold.t - 0.2);
      globalThis.mb_judge_key(judgeId, hold.t);
      let sparks = 0, commits = 0;
      for (let t = hold.t; t < hold.t + 0.5; t += 0.01) {
        for (const e of JSON.parse(globalThis.mb_judge_update(judgeId, t))) {
          if (e.g === -2) sparks++;
          else if (e.g >= 0) commits++;
        }
      }
      globalThis.mb_judge_reset(judgeId);
      return { holdSparks: sparks, holdCommits: commits };
    })(),
  };
});
console.log("ported core:", JSON.stringify(ported));

// Start the game and play it with the pointer only, so the touch path (the
// clicks & flicks block of phira's Judge::update) is what produces the hits.
await page.locator("#start-btn").click();
await page.waitForTimeout(1500); // count-in

let pointerHits = 0;
let flicks = 0;
for (let i = 0; i < 700; i++) {
  const tgt = await page.evaluate(() => {
    const f = globalThis.__moonbeat && globalThis.__moonbeat.frame();
    if (!f) return null;
    // slight lead so the click lands inside the perfect window after the round-trip
    const cand = f.n.filter((n) => n.al > 0.45 && n.f > 0 && n.f < 0.055);
    if (!cand.length) return null;
    // prefer clicks; a hold would need to stay pressed past its tail
    const n = cand.find((x) => x.k === 3) || cand.find((x) => x.k === 0) || cand[0];
    const r = document.getElementById("game").getBoundingClientRect();
    return {
      x: r.left + ((n.e + 1) / 2) * r.width,
      y: r.top + ((1 - n.f) / 2) * r.height,
      k: n.k,
      tx: n.e,
    };
  });
  if (tgt) {
    if (tgt.k === 3) {
      // flick: press slightly off to the side, then swipe through the note
      const side = tgt.tx >= 0 ? 90 : -90;
      await page.mouse.move(tgt.x + side, tgt.y);
      await page.mouse.down();
      await page.mouse.move(tgt.x + side * 0.4, tgt.y);
      await page.mouse.move(tgt.x + side * 0.05, tgt.y);
      await page.mouse.up();
      flicks++;
    } else {
      await page.mouse.click(tgt.x, tgt.y);
      pointerHits++;
    }
  }
  await page.waitForTimeout(12);
  const over = await page.evaluate(() => {
    const st = JSON.parse(globalThis.mb_judge_stats(0));
    return { done: st.p + st.g + st.b + st.m, total: st.total };
  });
  if (over.total > 0 && over.done >= Math.min(60, over.total)) break;
}

const hud = await page.evaluate(() => {
  const st = JSON.parse(globalThis.mb_judge_stats(0));
  return {
    score: document.getElementById("score").textContent,
    acc: document.getElementById("acc").textContent,
    combo: document.getElementById("combo").textContent,
    raw: st,
    respack: globalThis.__moonbeat.respack(),
    canvasW: document.getElementById("game").width,
    pointers: globalThis.__moonbeat.pointers(),
  };
});
console.log("pointer hits:", pointerHits, "flick swipes:", flicks);
console.log("HUD after play:", JSON.stringify(hud));

// Keyboard must stay live alongside the pointer path.
await page.keyboard.press("j");
await page.waitForTimeout(120);

const ok =
  status.includes("内核已就绪") &&
  globals.portLoad === "function" && globals.judgeUpdate === "function" &&
  globals.touchDown === "function" && globals.touchMove === "function" &&
  globals.touchUp === "function" && globals.judgeConfig === "function" &&
  globals.chartNotes > 50 &&
  ported.ok === true && ported.count > 50 && ported.lines >= 1 &&
  ported.end > 30 && ported.frameOk === true &&
  ported.judgeId >= 0 && ported.eventsOk === true && ported.statsOk === true &&
  ported.holdSparks > 0 && ported.holdCommits === 0 &&
  hud.respack === true && hud.canvasW >= 1000 &&
  hud.raw.p + hud.raw.g > 0 &&
  hud.pointers === 0 &&
  hud.score !== "0000000" && hud.acc !== "100.00%";

await page.screenshot({ path: "scripts/web-e2e-screenshot.png" });
console.log("screenshot: scripts/web-e2e-screenshot.png");
console.log("page errors:", errors.length ? JSON.stringify(errors) : "none");
console.log("E2E RESULT:", ok ? "PASS" : "FAIL");
await browser.close();
process.exit(ok && errors.length === 0 ? 0 : 1);
