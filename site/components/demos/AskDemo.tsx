"use client";

import { useEffect, useRef, useState } from "react";
import { ask as copy } from "@/content/copy";
import { answers } from "@/content/ask";
import { reduced } from "@/lib/motion";
import { track } from "@/lib/analytics";
import { AskView, initialAsk, type AskState } from "./AskView";

const spoken = (i: number) => {
  const a = answers[i];
  if (a.route === "none") return `${copy.routes.none.chip}. ${copy.noneTitle}`;
  return `${a.big}. ${a.text} ${copy.routes[a.route].chip}. Source: ${a.sources[0].name}, ${a.sources[0].page}, quote: ${a.sources[0].quote}`;
};

/** The question types itself, then the answer and its cited line arrive together (spec §5.5b). */
export default function AskDemo() {
  const [st, setSt] = useState<AskState>(initialAsk);
  const [live, setLive] = useState("");
  const timer = useRef(0);
  useEffect(() => () => clearInterval(timer.current), []);

  const pick = (i: number) => {
    clearInterval(timer.current);
    track("demo_interaction", { demo: "ask", action: "preset", query: answers[i].q });
    const done = () => {
      setSt({ i, src: 0, q: answers[i].q, busy: false });
      setLive(spoken(i));
    };
    if (reduced()) return done();
    const text = answers[i].q;
    let n = 0;
    setSt((s) => ({ ...s, q: "", busy: true }));
    timer.current = window.setInterval(() => {
      n++;
      if (n >= text.length) {
        clearInterval(timer.current);
        done();
      } else setSt((s) => ({ ...s, q: text.slice(0, n) }));
    }, 22);
  };

  return (
    <AskView
      st={st}
      live={live}
      h={{
        pick,
        src: (n) => {
          track("demo_interaction", { demo: "ask", action: "source" });
          setSt((s) => ({ ...s, src: n }));
        },
      }}
    />
  );
}
