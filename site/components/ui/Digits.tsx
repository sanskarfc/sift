"use client";

import { useLayoutEffect, useRef, useState } from "react";
import { anim, reduced } from "@/lib/motion";

/** Per-digit vertical roll (200 ms). Old digit slides out, new slides in. Static under reduced motion. */
function Digit({ ch, dir }: { ch: string; dir: number }) {
  const [prev, setPrev] = useState<string | null>(null);
  const last = useRef(ch);
  const inRef = useRef<HTMLSpanElement>(null);
  const outRef = useRef<HTMLSpanElement>(null);
  useLayoutEffect(() => {
    if (last.current !== ch) {
      const p = last.current;
      last.current = ch;
      if (!reduced()) setPrev(p);
    }
  }, [ch]);
  useLayoutEffect(() => {
    if (prev === null) return;
    const d = dir >= 0 ? 1 : -1;
    anim(inRef.current, { transform: [`translateY(${100 * d}%)`, "none"] }, { d: 200, e: "out" });
    const a = anim(outRef.current, { transform: ["none", `translateY(${-100 * d}%)`], opacity: [1, 0] }, { d: 200, e: "out" });
    if (a) a.onfinish = () => setPrev(null);
  }, [prev, dir]);
  return (
    <span style={{ position: "relative", display: "inline-block" }}>
      <span ref={inRef} style={{ display: "inline-block" }}>
        {ch}
      </span>
      {prev !== null && (
        <span ref={outRef} style={{ position: "absolute", left: 0, top: 0 }} aria-hidden="true">
          {prev}
        </span>
      )}
    </span>
  );
}

export function Digits({ value, className }: { value: string; className?: string }) {
  const prev = useRef(value);
  const num = (s: string) => Number(s.replace(/[^\d.]/g, "")) || 0;
  const dir = num(value) >= num(prev.current) ? 1 : -1;
  useLayoutEffect(() => {
    prev.current = value;
  }, [value]);
  const chars = value.split("");
  return (
    <span className={"roll tab" + (className ? " " + className : "")}>
      {chars.map((c, i) => (
        <Digit key={chars.length - i} ch={c} dir={dir} />
      ))}
    </span>
  );
}
