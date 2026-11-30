import { readFile } from "node:fs/promises";
import { join } from "node:path";

export const dynamic = "force-static";

/** Serves the repo's llms.txt, copied at build time. */
export async function GET() {
  const text = await readFile(join(process.cwd(), "content", "llms.txt"), "utf8");
  return new Response(text, { headers: { "Content-Type": "text/plain; charset=utf-8" } });
}
