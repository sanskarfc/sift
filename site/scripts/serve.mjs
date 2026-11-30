// Minimal static server for out/ (gzip, correct types). `pnpm start [port]`.
import { createServer } from "node:http";
import { readFile, stat } from "node:fs/promises";
import { join, extname, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import { gzipSync } from "node:zlib";

const out = join(dirname(fileURLToPath(import.meta.url)), "..", "out");
const port = Number(process.argv[2] ?? process.env.PORT ?? 3000);
const types = { ".html": "text/html; charset=utf-8", ".js": "text/javascript", ".css": "text/css", ".json": "application/json", ".svg": "image/svg+xml", ".png": "image/png", ".ico": "image/x-icon", ".woff2": "font/woff2", ".avif": "image/avif", ".webp": "image/webp", ".txt": "text/plain; charset=utf-8", ".xml": "application/xml" };
createServer(async (req, res) => {
  let p = decodeURIComponent(new URL(req.url, "http://x").pathname);
  if (p.endsWith("/")) p += "index.html";
  let f = join(out, p);
  try {
    if ((await stat(f)).isDirectory()) f = join(f, "index.html");
  } catch {
    try { await stat(f + ".html"); f += ".html"; } catch { res.writeHead(404); return res.end("Not found"); }
  }
  const body = await readFile(f);
  const type = types[extname(f)] ?? (p.endsWith("llms.txt") ? "text/plain; charset=utf-8" : "application/octet-stream");
  const zip = /gzip/.test(req.headers["accept-encoding"] ?? "") && /text|javascript|json|svg|xml/.test(type);
  res.writeHead(200, { "Content-Type": type, "Cache-Control": p.includes("/_next/static/") ? "public, max-age=31536000, immutable" : "no-cache", ...(zip ? { "Content-Encoding": "gzip" } : {}) });
  res.end(zip ? gzipSync(body) : body);
}).listen(port, () => console.log(`http://localhost:${port}`));
