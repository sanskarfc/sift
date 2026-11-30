"use client";

import { useEffect } from "react";
import { startAnalytics, track } from "@/lib/analytics";
import { REPO_URL } from "@/content/links";

/** Starts PostHog lazily and reports GitHub link clicks anywhere on the page. */
export default function Analytics() {
  useEffect(() => {
    startAnalytics();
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
