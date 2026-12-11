// Generate a deterministic, playable Phigros-style chart for the web demo.
// BPM 120, ~50 seconds, 4 lanes via positionX in [-0.9,-0.3,0.3,0.9].
// Output: fixtures/playable.phi.json (also readable by the native/wasm CLI).
// Uses a fixed PRNG so the chart is reproducible.
//
// IMPORTANT: this project converts ticks to seconds as t * 1.875 / bpm.
// So to place a note at `sec` seconds: tick = sec * bpm / 1.875.
import { writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import path from "node:path";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const BPM = 120;
const OFFSET = 0.0; // lead-in handled by placing first note at ~1s
let seed = 20261210;
function rnd() {
  seed = (seed * 1664525 + 1013904223) >>> 0;
  return seed / 4294967296;
}
const secToTick = (sec) => Math.round(sec * BPM / 1.875);
const xFor = (lane) => [-0.9, -0.3, 0.3, 0.9][lane];

const notesAbove = [];
const notesBelow = [];
let sec = 1.0; // first note after a 1s lead-in
let lastLane = -1;

for (let i = 0; i < 96; i++) {
  let lane = Math.floor(rnd() * 4);
  if (lane === lastLane && rnd() < 0.7) lane = (lane + 1) % 4;
  lastLane = lane;
  const x = xFor(lane);
  const tick = secToTick(sec);

  const roll = rnd();
  if (roll < 0.12 && sec > 6) {
    // hold for 0.6s
    notesAbove.push({ type: 3, time: tick, holdTime: secToTick(0.6), positionX: x });
    sec += 1.1;
  } else if (roll < 0.22 && sec > 4) {
    // flick
    (lane < 2 ? notesBelow : notesAbove).push({ type: 4, time: tick, positionX: x });
    sec += 0.8;
  } else {
    (lane < 2 ? notesBelow : notesAbove).push({ type: 1, time: tick, positionX: x });
    if (rnd() < 0.12) {
      const l2 = (lane + 2) % 4;
      (l2 < 2 ? notesBelow : notesAbove).push({ type: 1, time: tick, positionX: xFor(l2) });
    }
    sec += rnd() < 0.25 ? 0.8 : 0.55;
  }
}

notesAbove.sort((a, b) => a.time - b.time);
notesBelow.sort((a, b) => a.time - b.time);

const chart = {
  formatVersion: 3,
  offset: OFFSET,
  judgeLineList: [{ bpm: BPM, notesAbove, notesBelow }],
};

const out = path.join(root, "fixtures", "playable.phi.json");
writeFileSync(out, JSON.stringify(chart));
const total = notesAbove.length + notesBelow.length;
console.log(`wrote ${out}`);
console.log(`${total} notes, BPM ${BPM}, last note ~${sec.toFixed(1)}s`);
