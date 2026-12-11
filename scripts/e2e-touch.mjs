// Headless multi-pointer check: drives two real CDP touch points into the page
// and verifies both pointers reach the kernel (phira `Judge::trackers`) and are
// released independently.
//
// Prerequisites: npm install --no-save playwright-core, server running.
import { createRequire } from "node:module";
const require = createRequire(import.meta.url);
const { chromium } = require("playwright-core");
const browser = await chromium.launch({ executablePath: "C:/Program Files/Google/Chrome/Application/chrome.exe", headless: true });
const page = await browser.newPage({ viewport: { width: 600, height: 820 }, hasTouch: true });
const errors = [];
page.on("pageerror", (e) => errors.push(e.message));
await page.goto("http://127.0.0.1:8765/index.html", { waitUntil: "domcontentloaded" });
await page.waitForTimeout(400);
await page.locator("#start-btn").click();
// let the count-in finish so pointer input is accepted
await page.waitForFunction(() => globalThis.__moonbeat.time() > 0.2, null, { timeout: 6000 });

const cdp = await page.context().newCDPSession(page);
const rect = await page.evaluate(() => document.getElementById("game").getBoundingClientRect().toJSON());
const px = (x) => rect.left + ((x + 1) / 2) * rect.width;
const py = (y) => rect.top + ((1 - y) / 2) * rect.height;

await cdp.send("Input.dispatchTouchEvent", {
  type: "touchStart",
  touchPoints: [
    { x: px(-0.45), y: py(0), id: 11 },
    { x: px(0.45), y: py(0), id: 12 },
  ],
});
await page.waitForTimeout(150);
const down = await page.evaluate(() => ({
  pagePointers: globalThis.__moonbeat.pointers(),
}));

// hold both, then lift one and check the other is still tracked
await cdp.send("Input.dispatchTouchEvent", {
  type: "touchEnd",
  touchPoints: [{ x: px(0.45), y: py(0), id: 12 }],
});
await page.waitForTimeout(120);
const one = await page.evaluate(() => globalThis.__moonbeat.pointers());

await cdp.send("Input.dispatchTouchEvent", { type: "touchEnd", touchPoints: [] });
await page.waitForTimeout(120);
const none = await page.evaluate(() => globalThis.__moonbeat.pointers());

console.log("two fingers down:", JSON.stringify(down), "after lifting one:", one, "all up:", none);
console.log("errors:", errors.length ? errors.join(" | ") : "none");
console.log("MULTITOUCH:", down.pagePointers === 2 && one === 1 && none === 0 ? "PASS" : "FAIL");
await browser.close();
