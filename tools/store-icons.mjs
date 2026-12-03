// store-icons.mjs - renders the 512x512 Creator Hub icons for every game pass and developer
// product (Shared/Monetization) into assets-src/store-icons/<Id>.png.
//
// Each icon is an HTML card (gradient, big emoji, short label) screenshotted by headless
// Chrome, so emoji use the system colour font. Roblox shows pass icons in a circle, so
// everything important stays inside the middle circle.
//
//   node tools/store-icons.mjs            (all icons)
//   node tools/store-icons.mjs VIP Cash30 (only these)

import { execFileSync } from "node:child_process";
import { mkdirSync, writeFileSync, existsSync, rmSync } from "node:fs";
import { join, resolve } from "node:path";
import { pathToFileURL } from "node:url";

const ROOT = resolve(import.meta.dirname, "..");
const OUT = join(ROOT, "assets-src", "store-icons");
const TMP = join(OUT, ".html");

const CHROME = [
    "C:/Program Files/Google/Chrome/Application/chrome.exe",
    "C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe",
].find(existsSync);

// Id: [emoji, label, colour, second colour?]
const ICONS = {
    // game passes
    DoubleMoney: ["\u{1F4B5}", "2X MONEY", "#ffc43d", "#ff8a00"],
    VIP: ["\u{1F451}", "VIP", "#966eff", "#ffcc33"],
    FastWarden: ["\u{1F45F}", "2X SPEED", "#5a8cff", "#2ad4ff"],
    DoubleLuck: ["\u{1F340}", "LUCK", "#2fbf62", "#a8f050"],
    ChiefOffice: ["\u{1F4BC}", "CHIEF", "#aa6eff", "#5a3cc8"],
    OfflineEarnings: ["\u{1F319}", "NIGHT SHIFT", "#1e3c8c", "#3cc8e6"],
    TycoonStyle: ["\u{1F3A8}", "STYLE", "#ff4fa8", "#7a5cff"],
    // featured packs
    ProPack: ["\u{1F4B5}", "PRO PACK", "#3c8cff", "#1e50c8"],
    UltraPack: ["\u{1F3CE}\u{FE0F}", "ULTRA PACK", "#2a2d3a", "#8c1e1e"],
    PromotionPack: ["\u{1F4BC}", "PROMOTION", "#ffb428", "#c86e00"],
    LegendPetPack: ["\u{1F984}", "LEGEND PACK", "#9b5cff", "#ff8ad8"],
    // pets and auras
    PetDragon: ["\u{1F409}", "DRAGON", "#ff7a30", "#c83c14"],
    PetUnicorn: ["\u{1F984}", "UNICORN", "#ff8ad8", "#9b5cff"],
    PetPhoenix: ["\u{1F525}", "PHOENIX", "#ff5a1e", "#ffc43d"],
    AuraMoney: ["\u{1F4B0}", "MONEY AURA", "#3eda86", "#138a50"],
    AuraGalaxy: ["\u{1F30C}", "GALAXY AURA", "#6a4cff", "#14143c"],
    // boosts
    PatrolPack: ["\u{26A1}", "PATROL", "#ffcd3c", "#ff8a00"],
    TycoonPack: ["\u{26A1}", "TYCOON", "#aa6eff", "#ff4fa8"],
    Money5: ["\u{1F4B5}", "2X \u00B7 5 MIN", "#ffc43d", "#c88a00"],
    Money60: ["\u{1F4B5}", "2X \u00B7 1 H", "#ffc43d", "#c88a00"],
    Money360: ["\u{1F4B5}", "2X \u00B7 6 H", "#ffc43d", "#c88a00"],
    Money1440: ["\u{1F4B5}", "2X \u00B7 24 H", "#ffc43d", "#c88a00"],
    Walk5: ["\u{1F45F}", "2X \u00B7 5 MIN", "#5a8cff", "#1e50c8"],
    Staff5: ["\u{1F46E}", "2X \u00B7 5 MIN", "#ff9a3c", "#c85a14"],
    Xp10: ["\u{2B50}", "XP \u00B7 10 MIN", "#3cc8e6", "#1e78b4"],
    // whole server
    Payday: ["\u{1F389}", "PAYDAY", "#ffcd3c", "#3eda86"],
    MoneyRain: ["\u{1F4B8}", "MONEY RAIN", "#3eda86", "#1e8c5a"],
    // extras
    LegendaryCar: ["\u{1F31F}", "LEGENDARY", "#ffaa28", "#c85a00"],
    Level1: ["\u{2B06}\u{FE0F}", "+1 LEVEL", "#3cc8e6", "#1e64b4"],
    Level4: ["\u{23EB}", "+4 LEVELS", "#3cc8e6", "#5a3cc8"],
    // cash
    Cash30: ["\u{1F4B5}", "CASH S", "#3eda86", "#138a50"],
    Cash60: ["\u{1F4B0}", "CASH M", "#3eda86", "#138a50"],
    Cash180: ["\u{1F4B0}", "CASH L", "#2fbf62", "#0f6e3c"],
    Cash360: ["\u{1F3E6}", "CASH XL", "#2fbf62", "#0f6e3c"],
    Cash720: ["\u{1F3E6}", "CASH XXL", "#ffc43d", "#138a50"],
};

function html([emoji, label, a, b]) {
    const size = label.length > 11 ? 50 : label.length > 8 ? 60 : 72;
    return `<!doctype html><html><head><meta charset="utf-8"><style>
html,body{margin:0;width:512px;height:512px;overflow:hidden;background:#000}
.card{position:relative;width:512px;height:512px;
  background:radial-gradient(circle at 50% 38%, ${a} 0%, ${b ?? a} 78%, #0b0d14 120%)}
.stripes{position:absolute;inset:0;opacity:.12;
  background:repeating-linear-gradient(135deg,#fff 0 22px,transparent 22px 56px)}
.ring{position:absolute;left:56px;top:40px;width:400px;height:400px;border-radius:50%;
  background:radial-gradient(circle, rgba(255,255,255,.35) 0%, rgba(255,255,255,0) 68%)}
.emoji{position:absolute;left:0;right:0;top:78px;text-align:center;font-size:230px;line-height:1;
  font-family:"Segoe UI Emoji","Noto Color Emoji",sans-serif;
  filter:drop-shadow(0 10px 14px rgba(0,0,0,.45))}
.label{position:absolute;left:66px;right:66px;top:356px;height:80px;display:flex;align-items:center;
  justify-content:center;text-align:center;font:900 ${size}px/1 "Arial Black","Segoe UI Black",sans-serif;
  color:#fff;letter-spacing:1px;-webkit-text-stroke:3px #141824;paint-order:stroke fill;
  text-shadow:0 5px 0 #141824, 0 8px 14px rgba(0,0,0,.5);white-space:nowrap}
</style></head><body><div class="card"><div class="stripes"></div><div class="ring"></div>
<div class="emoji">${emoji}</div><div class="label"><span id="t">${label}</span></div></div>
<script>
// shrink the label until it fits inside the circle Roblox crops pass icons to
const t = document.getElementById("t");
let px = ${size};
while (t.getBoundingClientRect().width > 330 && px > 30) { px -= 2; t.style.fontSize = px + "px"; }
</script></body></html>`;
}

if (!CHROME) {
    console.error("Chrome or Edge not found");
    process.exit(1);
}
mkdirSync(TMP, { recursive: true });
const wanted = process.argv.slice(2);
for (const [id, spec] of Object.entries(ICONS)) {
    if (wanted.length && !wanted.includes(id)) continue;
    const page = join(TMP, `${id}.html`);
    writeFileSync(page, html(spec));
    execFileSync(CHROME, [
        "--headless=new",
        "--disable-gpu",
        "--hide-scrollbars",
        "--force-device-scale-factor=1",
        "--window-size=512,512",
        `--screenshot=${join(OUT, `${id}.png`)}`,
        pathToFileURL(page).href,
    ], { stdio: "ignore" });
    console.log("rendered", id);
}
rmSync(TMP, { recursive: true, force: true });
