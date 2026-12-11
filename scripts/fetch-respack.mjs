// Fetch the phira default respack textures into web/public/respack/.
//
// The textures are NOT redistributed in this repository (they are upstream
// artwork under their own terms). This script downloads them at setup time so
// the demo can render with 1:1 artwork locally; `web/public/respack/` is
// gitignored.
//
// Usage: node scripts/fetch-respack.mjs [--force]

import { mkdir, writeFile, stat } from "node:fs/promises";
import { join } from "node:path";

const REPO = "TeamFlos/phira";
const COMMIT = "36d2669e2e3a2c17dba21bf7d1f868d00b1052ce";
const BASES = [
  `https://cdn.jsdelivr.net/gh/${REPO}@${COMMIT}/assets/respack`,
  `https://raw.githubusercontent.com/${REPO}/${COMMIT}/assets/respack`,
];
const FILES = ["info.yml", "click.png", "drag.png", "flick.png", "hold.png", "hit_fx.png"];
const OUT = "web/public/respack";
const force = process.argv.includes("--force");

async function exists(p) {
  try {
    const s = await stat(p);
    return s.size > 0;
  } catch {
    return false;
  }
}

async function fetchOne(name) {
  const dest = join(OUT, name);
  if (!force && (await exists(dest))) return "cached";

  let lastErr = null;
  for (const base of BASES) {
    try {
      const res = await fetch(`${base}/${name}`);
      if (!res.ok) throw new Error(`HTTP ${res.status}`);
      const buf = Buffer.from(await res.arrayBuffer());
      if (buf.length === 0) throw new Error("empty body");
      await writeFile(dest, buf);
      return `${buf.length} bytes`;
    } catch (e) {
      lastErr = e;
    }
  }
  throw new Error(`failed to download ${name}: ${lastErr?.message || "unknown"}`);
}

await mkdir(OUT, { recursive: true });
for (const f of FILES) {
  try {
    console.log(`${f.padEnd(12)} ${await fetchOne(f)}`);
  } catch (e) {
    console.error(`${f.padEnd(12)} ERROR ${e.message}`);
    process.exitCode = 1;
  }
}
console.log(`\nrespack -> ${OUT}`);
