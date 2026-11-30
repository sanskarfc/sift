// Reports compressed sizes of the static export against the spec §9 budget.
import { readFileSync, readdirSync, statSync, writeFileSync, existsSync, rmSync } from "node:fs";
import { brotliCompressSync } from "node:zlib";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import { gzipSync } from "node:zlib";

const out = join(dirname(fileURLToPath(import.meta.url)), "..", "out");
let html = readFileSync(join(out, "index.html"), "utf8");
// Inline the JSON-LD (SoftwareApplication + FAQPage) where the layout left a placeholder.
const ld = join(out, "jsonld.json");
if (existsSync(ld)) {
  const json = readFileSync(ld, "utf8").replace(/</g, "\\u003c");
  html = html.replace(/<meta name="sift-jsonld" content=""\/?>/, `<script type="application/ld+json">${json}</script>`);
  writeFileSync(join(out, "index.html"), html);
  rmSync(ld);
}
// Inline the symbol sprites where the layout left a placeholder.
const sp = join(out, "sprites.svg");
if (existsSync(sp)) {
  html = html.replace(/<\/body>/, readFileSync(sp, "utf8") + "</body>");
  writeFileSync(join(out, "index.html"), html);
  rmSync(sp);
}
// Source captures never ship; only the converted AVIF/WebP do.
const gz = (b) => gzipSync(b, { level: 9 }).length;
const kb = (n) => (n / 1024).toFixed(1) + " KB";
const scripts = [...html.matchAll(/<script[^>]+src="([^"]+)"[^>]*>/g)].filter((m) => !/nomodule/i.test(m[0])).map((m) => m[1]);
const css = [...html.matchAll(/<link[^>]+href="([^"]+\.css)"/g)].map((m) => m[1]);
// Vercel appends ?dpl=… for skew protection; measure the file, not the URL.
const file = (p) => join(out, p.split("?")[0].replace(/^\//, ""));
const size = (p) => gz(readFileSync(file(p)));
const js = scripts.reduce((a, s) => a + size(s), 0);
const cs = css.reduce((a, s) => a + size(s), 0);
console.log(`budget: HTML ${kb(gz(Buffer.from(html)))} + CSS ${kb(cs)} = ${kb(gz(Buffer.from(html)) + cs)} gzip (≤ 40 KB)`);
const br = (b) => brotliCompressSync(b).length;
const cssBr = css.reduce((a, s) => a + br(readFileSync(file(s))), 0);
console.log(`budget: HTML ${kb(br(Buffer.from(html)))} + CSS ${kb(cssBr)} = ${kb(br(Buffer.from(html)) + cssBr)} brotli, as Vercel serves it (≤ 40 KB)`);
console.log(`budget: first-load JS ${kb(js)} over ${scripts.length} files (≤ 130 KB)`);
const fonts = readdirSync(join(out, "_next/static/media")).filter((f) => f.endsWith(".woff2"));
fonts.forEach((f) => console.log(`budget: font ${f} ${kb(statSync(join(out, "_next/static/media", f)).size)} (≤ 60 KB)`));
