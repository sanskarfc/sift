// Converts the app captures in shots-src/ into AVIF + WebP at several widths (spec §9) and writes
// content/shots.json. Also renders apple-icon.png and favicon.ico from the icon drawing.
import sharp from "sharp";
import { existsSync, mkdirSync, readFileSync, writeFileSync, statSync } from "node:fs";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const src = join(root, "shots-src");
const out = join(root, "public", "shots");
mkdirSync(out, { recursive: true });

// Crops in source pixels (2× window captures with shadow, 2464 × 1664).
const CONTENT = { left: 556, top: 77, width: 1794, height: 1434 }; // sidebar removed
const LIST = { left: 556, top: 77, width: 1156, height: 1434 }; // review list only
const WINDOW = { left: 70, top: 70, width: 2324, height: 1478 };
const jobs = [
  { id: "s1", file: "s1", crop: WINDOW, widths: [640, 960, 1280, 1920, 2240] },
  { id: "s1m", file: "s1", crop: LIST, widths: [640, 960] },
  { id: "s4", file: "s4", crop: CONTENT, widths: [640, 960, 1280] },
  { id: "s5", file: "s5", crop: CONTENT, widths: [640, 960, 1280] },
  { id: "s6", file: "s6", crop: CONTENT, widths: [640, 960, 1280] },
];

const manifest = {};
for (const j of jobs) {
  manifest[j.id] = {};
  for (const theme of ["light", "dark"]) {
    const f = join(src, `${j.file}-${theme}.png`);
    if (!existsSync(f)) continue;
    const meta = await sharp(f).metadata();
    const c = j.crop && meta.width >= j.crop.left + j.crop.width ? j.crop : null;
    const base = () => (c ? sharp(f).extract(c) : sharp(f));
    const W = c ? c.width : meta.width;
    const H = c ? c.height : meta.height;
    const entry = { w: W, h: H, avif: [], webp: [], ph: "" };
    for (const w of j.widths.filter((w) => w <= W)) {
      for (const fmt of ["avif", "webp"]) {
        const name = `${j.id}-${theme}-${w}.${fmt}`;
        const dest = join(out, name);
        if (!existsSync(dest) || statSync(dest).mtimeMs < statSync(f).mtimeMs) {
          const img = base().resize({ width: w });
          await (fmt === "avif" ? img.avif({ quality: 50, effort: 6 }) : img.webp({ quality: 60 })).toFile(dest);
        }
        entry[fmt].push([`/shots/${name}`, w]);
      }
    }
    const ph = await base().resize({ width: 16 }).webp({ quality: 40 }).toBuffer();
    entry.ph = `data:image/webp;base64,${ph.toString("base64")}`;
    manifest[j.id][theme] = entry;
  }
}
writeFileSync(join(root, "content", "shots.json"), JSON.stringify(manifest, null, 1));

// apple-icon.png (180, full-bleed square, the seven-dot icon) and favicon.ico (32 px, from icon.svg)
const full = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="100 100 824 824" width="180" height="180">
<defs><linearGradient id="g" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#0E9AA0"/><stop offset="1" stop-color="#06565C"/></linearGradient>
<radialGradient id="s" cx="512" cy="120" r="620" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#fff" stop-opacity=".28"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></radialGradient></defs>
<rect x="100" y="100" width="824" height="824" fill="url(#g)"/><rect x="100" y="100" width="824" height="824" fill="url(#s)"/>
<g fill="#fff" opacity=".7"><circle cx="300" cy="250" r="34"/><circle cx="430" cy="205" r="22"/><circle cx="560" cy="275" r="40"/><circle cx="700" cy="225" r="26"/><circle cx="370" cy="365" r="26"/><circle cx="505" cy="400" r="18"/><circle cx="650" cy="375" r="32"/></g>
<rect x="190" y="486" width="644" height="28" rx="14" fill="#fff" opacity=".22"/>
<g fill="#fff" opacity=".96"><rect x="270" y="583" width="484" height="54" rx="27"/><rect x="270" y="673" width="360" height="54" rx="27"/><rect x="270" y="763" width="420" height="54" rx="27"/>
<circle cx="222" cy="610" r="27"/><circle cx="222" cy="700" r="27"/><circle cx="222" cy="790" r="27"/></g></svg>`;
await sharp(Buffer.from(full)).png().toFile(join(root, "app", "apple-icon.png"));
const png32 = await sharp(readFileSync(join(root, "app", "icon.svg"))).resize(32, 32).png().toBuffer();
const ico = Buffer.alloc(22);
ico.writeUInt16LE(0, 0);
ico.writeUInt16LE(1, 2);
ico.writeUInt16LE(1, 4);
ico.writeUInt8(32, 6);
ico.writeUInt8(32, 7);
ico.writeUInt16LE(1, 10);
ico.writeUInt16LE(32, 12);
ico.writeUInt32LE(png32.length, 14);
ico.writeUInt32LE(22, 18);
writeFileSync(join(root, "app", "favicon.ico"), Buffer.concat([ico, png32]));
console.log("prepare: shots", Object.keys(manifest).join(", "));

// The repo's llms.txt is served at /llms.txt (spec §5.7). Copied so the build works from site/ alone.
import { copyFileSync } from "node:fs";
const llms = join(root, "..", "llms.txt");
if (existsSync(llms)) copyFileSync(llms, join(root, "content", "llms.txt"));
