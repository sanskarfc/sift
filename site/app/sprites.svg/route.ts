import { createElement, Fragment } from "react";
import { Sprite } from "@/components/ui/Icon";
import { ThumbSprite } from "@/components/ui/Thumb";

export const dynamic = "force-static";

/** Build-time only: postbuild inlines the two symbol sprites into index.html (kept out of the RSC payload). */
export async function GET() {
  const { renderToStaticMarkup } = await import("react-dom/server");
  const html = renderToStaticMarkup(createElement(Fragment, null, createElement(Sprite), createElement(ThumbSprite)));
  return new Response(html, { headers: { "Content-Type": "image/svg+xml" } });
}
