"use client";

import { useEffect, useRef, useState, type ComponentType, type ReactNode } from "react";

/**
 * Renders the server-rendered resting state until the demo is within 600 px of the viewport,
 * then swaps in the interactive island (same markup, so nothing shifts). Spec §9.
 */
const loaders: Record<string, () => Promise<{ default: ComponentType }>> = {
  sort: () => import("./SortDemo"),
  inbox: () => import("./InboxDemo"),
  auto: () => import("./AutoSortDemo"),
  search: () => import("./SearchDemo"),
  ask: () => import("./AskDemo"),
  term: () => import("./Terminal"),
};

export default function Lazy({ name, children }: { name: keyof typeof loaders; children: ReactNode }) {
  const ref = useRef<HTMLDivElement>(null);
  const [C, setC] = useState<ComponentType | null>(null);
  useEffect(() => {
    const el = ref.current;
    if (!el) return;
    let done = false;
    const load = () => {
      if (done) return;
      done = true;
      loaders[name]().then((m) => setC(() => m.default));
    };
    // a review request from the toast needs the inbox now
    const w = window as Window & { __siftReview?: boolean };
    if (name === "inbox") window.addEventListener("sift:review", load, { once: true });
    if (name === "inbox" && w.__siftReview) load();
    const io = new IntersectionObserver((es) => es.some((e) => e.isIntersecting) && load(), { rootMargin: "600px 0px" });
    io.observe(el);
    return () => {
      io.disconnect();
      window.removeEventListener("sift:review", load);
    };
  }, [name]);
  return <div ref={ref}>{C ? <C /> : children}</div>;
}
