import { jsonLd } from "@/content/jsonld";

export const dynamic = "force-static";

/** Build-time only: postbuild inlines this into index.html and deletes the file. */
export function GET() {
  return Response.json(jsonLd);
}
