"use client";

import { useCallback, useEffect, useRef, useState } from "react";
import { search as copy } from "@/content/copy";
import { run, without, spokenTotal, type Result } from "@/lib/search";
import { reduced } from "@/lib/motion";
import { track } from "@/lib/analytics";
import { SearchView } from "./SearchView";

export default function SearchDemo() {
  const [q, setQ] = useState("");
  const [res, setRes] = useState<Result | null>(null);
  const [live, setLive] = useState("");
  const root = useRef<HTMLDivElement>(null);
  const deb = useRef(0);
  const typing = useRef(0);
  const autoDone = useRef(false);

  const exec = useCallback((v: string) => {
    clearTimeout(deb.current);
    deb.current = window.setTimeout(() => {
      if (!v.trim()) {
        setRes(null);
        setLive("");
        return;
      }
      const r = run(v);
      setRes(r);
      const n = r.keyword.length + r.related.length;
      setLive(n ? `${r.summary}${r.total ? ", " + spokenTotal(r.total) + " total" : ""}.` : `Nothing matches ${v.trim()}.`);
    }, 120);
  }, []);

  const stopTyping = () => {
    clearInterval(typing.current);
    typing.current = 0;
  };

  const typeIn = useCallback(
    (text: string) => {
      stopTyping();
      if (reduced()) {
        setQ(text);
        exec(text);
        return;
      }
      let i = 0;
      setQ("");
      typing.current = window.setInterval(() => {
        i++;
        const v = text.slice(0, i);
        setQ(v);
        if (i >= text.length) {
          stopTyping();
          exec(v);
        }
      }, 28);
    },
    [exec],
  );

  // First time in view: the first preset types itself, once. Any keystroke stops it for good.
  useEffect(() => {
    const el = root.current;
    if (!el || reduced()) return;
    const stop = () => {
      autoDone.current = true;
      if (typing.current) stopTyping();
    };
    window.addEventListener("keydown", stop, { once: true });
    const io = new IntersectionObserver(
      ([e]) => {
        if (!e.isIntersecting || autoDone.current) return;
        autoDone.current = true;
        io.disconnect();
        typeIn(copy.presets[0]);
      },
      { threshold: 0.6 },
    );
    io.observe(el.querySelector(".search-panel") ?? el);
    return () => {
      io.disconnect();
      window.removeEventListener("keydown", stop);
      stopTyping();
    };
  }, [typeIn]);

  const sig = res ? [...res.keyword, ...res.related].map((s) => s.n).join(",") : "";

  return (
    <div ref={root}>
      <SearchView
        q={q}
        res={res}
        sig={sig}
        live={live}
        h={{
          input: (v) => {
            stopTyping();
            autoDone.current = true;
            setQ(v);
            exec(v);
          },
          clear: () => {
            stopTyping();
            setQ("");
            exec("");
            root.current?.querySelector<HTMLInputElement>("input")?.focus();
          },
          removeChip: (w) => {
            const v = without(q, w);
            track("demo_interaction", { demo: "search", action: "remove_chip" });
            setQ(v);
            exec(v);
            root.current?.querySelector<HTMLInputElement>("input")?.focus();
          },
          preset: (p) => {
            autoDone.current = true;
            track("demo_interaction", { demo: "search", action: "preset", query: p });
            typeIn(p);
          },
          keyDown: (e) => {
            if (e.key === "Escape" && q) {
              e.preventDefault();
              setQ("");
              exec("");
            }
          },
        }}
      />
    </div>
  );
}
