// Convert the project's Phigros-style fixture into an RPE chart so the web demo
// is rendered by the ported phira core (port/rpe.mbt) instead of hand-rolled JS.
//
// Mapping (from phira's own parsers):
//   Phi `time` is in 1/32-beat T units: seconds = t * 1.875 / bpm  =>  beats = t / 32
//   Phi `positionX` is in [-1, 1]; RPE `positionX` is in [-675, 675] (RPE_WIDTH/2)
//
// Note type ids differ between the two formats (phira parses each separately):
//   Phi:  1 = tap,  2 = drag, 3 = hold, 4 = flick
//   RPE:  1 = click, 2 = hold, 3 = flick, 4 = drag
const TYPE_MAP = { 1: 1, 2: 4, 3: 2, 4: 3 };
import fs from "node:fs";

const src = JSON.parse(fs.readFileSync("fixtures/playable.phi.json", "utf8"));
const line = src.judgeLineList[0];
const bpm = line.bpm || 120;

const triple = (beats) => {
  // beats = i + n/d with d = 32 keeps the original resolution exactly
  const i = Math.floor(beats + 1e-9);
  const n = Math.round((beats - i) * 32);
  return [i, n, 32];
};

const toRpe = (n, above) => {
  const t = n.time / 32;
  const isHold = n.type === 3; // phi hold
  const out = {
    type: TYPE_MAP[n.type] || 1,
    above: above ? 1 : 0,
    startTime: triple(t),
    endTime: triple(isHold ? (n.time + (n.holdTime || 0)) / 32 : t),
    positionX: (n.positionX || 0) * 675,
    yOffset: 0,
    alpha: 255,
    size: 1,
    speed: 1,
    isFake: 0,
    visibleTime: 99999,
    judgeArea: 1,
  };
  return out;
};

const notes = [
  ...(line.notesAbove || []).map((n) => toRpe(n, true)),
  ...(line.notesBelow || []).map((n) => toRpe(n, false)),
];

// end of chart in beats, plus a margin
const lastBeat = Math.max(...notes.map((n) => n.endTime[0] + n.endTime[1] / 32));
const endBeat = Math.ceil(lastBeat) + 2;

const constant = (start, end, type = 1) => [
  { start, end, startTime: [0, 0, 1], endTime: [endBeat, 0, 1], easingType: type },
];

const chart = {
  formatVersion: 3,
  offset: src.offset || 0,
  bpmList: [{ bpm, startTime: [0, 0, 1] }],
  judgeLineList: [
    {
      Name: "line",
      Texture: "line.png",
      eventLayers: [
        {
          alphaEvents: constant(255, 255),
          moveXEvents: constant(0, 0),
          moveYEvents: constant(0, 0),
          rotateEvents: constant(0, 0),
          speedEvents: constant(1, 1),
        },
      ],
      notes,
      extended: {
        scaleXEvents: constant(1, 1),
        scaleYEvents: constant(1, 1),
      },
      isCover: 0,
      zOrder: 0,
    },
  ],
};

const out = "fixtures/playable.rpe.json";
fs.writeFileSync(out, JSON.stringify(chart));
fs.mkdirSync("web/public", { recursive: true });
fs.writeFileSync("web/public/chart-rpe.js", "window.CHART_RPE = " + JSON.stringify(JSON.stringify(chart)) + ";\n");
console.log(`wrote ${out} (${notes.length} notes, ${endBeat} beats, bpm ${bpm})`);
console.log(`wrote web/public/chart-rpe.js`);
