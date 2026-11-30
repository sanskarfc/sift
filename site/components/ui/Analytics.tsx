"use client";

import { useEffect } from "react";
import { startAnalytics, track } from "@/lib/analytics";
import { arrivedVia, isTouchDevice } from "@/lib/platform";
import { REPO_URL } from "@/content/links";

/** Starts PostHog lazily and reports GitHub link clicks anywhere on the page. */
export default function Analytics() {
  useEffect(() => {
    startAnalytics();
    // Phones and tablets get the send-to-Mac flow (spec §6.1); a Mac opening a sent link closes the loop.
    if (isTouchDevice()) track("send_to_mac_shown", { can_share: "share" in navigator, os: /Android/.test(navigator.userAgent) ? "android" : "ios" });
    const via = arrivedVia();
    if (via) track("send_to_mac_arrived", { method: via });
    const onClick = (e: MouseEvent) => {
      const a = (e.target as HTMLElement).closest?.("a");
      if (a && a.href.startsWith(REPO_URL)) {
        const where = a.closest("[data-where]")?.getAttribute("data-where") ?? a.closest("section,header,footer")?.id ?? "page";
        track("github_click", { location: where, href: a.href });
      }
    };
    document.addEventListener("click", onClick);
    return () => document.removeEventListener("click", onClick);
  }, []);
  return null;
}
