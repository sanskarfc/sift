"use client";

import { useCallback, useEffect, useRef, useState } from "react";
import { script, undoLines, TOAST_AT, agentToast } from "@/content/terminal";
import { toast } from "@/lib/toast";
import { reduced, wait } from "@/lib/motion";
import { track } from "@/lib/analytics";
import { TermView, type TermState } from "./TermView";

export const initialTerm: TermState = { tab: 0, lines: script, shown: 0, typing: -1, clip: 100, spin: null, phase: "idle" };
const FRAMES = "⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏";

export default function Terminal() {
  const [st, setSt] = useState<TermState>(initialTerm);
  const root = useRef<HTMLDivElement>(null);
  const runId = useRef(0);
  const undone = useRef(false);

  const set = (p: Partial<TermState> | ((x: TermState) => Partial<TermState>)) =>
    setSt((x) => ({ ...x, ...(typeof p === "function" ? p(x) : p) }));

  // keep the newest line in view
  useEffect(() => {
    const b = root.current?.querySelector<HTMLElement>("#tpanel-0");
    if (b && st.phase === "running") b.scrollTop = b.scrollHeight;
  }, [st.shown, st.spin, st.phase]);

  const onUndo = useCallback(() => {
    if (undone.current) return;
    undone.current = true;
    track("demo_interaction", { demo: "terminal", action: "toast_undo" });
    setSt((x) => {
      const lines = [...x.lines, ...undoLines];
      return { ...x, lines, shown: lines.length };
    });
    return { line1: "Put back", line2: "7 files", announce: "Put back 7 files." };
  }, []);

  const run = useCallback(async () => {
    const id = ++runId.current;
    track("demo_interaction", { demo: "terminal", action: "run" });
    undone.current = false;
    const rm = reduced();
    const alive = () => runId.current === id;
    set({ lines: script, shown: 0, typing: -1, clip: 100, spin: null, phase: "running" });
    await wait(250);
    for (let i = 0; i < script.length; i++) {
      if (!alive()) return;
      const l = script[i];
      if (l.k === "user" && !rm) {
        set({ shown: i + 1, typing: i, clip: 100 });
        const n = l.t.length;
        for (let c = 1; c <= n; c++) {
          await wait(24);
          if (!alive()) return;
          set({ clip: (1 - c / n) * 100 });
        }
        set({ typing: -1 });
        await wait(350);
      } else if (l.k === "tool" && !rm) {
        const t0 = performance.now();
        let f = 0;
        while (performance.now() - t0 < 500) {
          set({ spin: FRAMES[f++ % FRAMES.length] });
          await wait(80);
          if (!alive()) return;
        }
        set({ spin: null, shown: i + 1 });
        await wait(200);
      } else {
        set({ shown: i + 1 });
        await wait(rm ? 120 : l.k === "blank" ? 60 : l.k === "say" ? 380 : 220);
      }
      if (i === TOAST_AT) {
        toast.show({
          ...agentToast,
          button: "Undo",
          thumb: "invoice",
          announce: "An agent sorted 7 files. Undo available.",
          onAction: onUndo,
        });
      }
    }
    if (alive()) set({ phase: "ended" });
  }, [onUndo]);

  useEffect(() => () => void runId.current++, []);

  const tabKey = (e: React.KeyboardEvent) => {
    const dir = e.key === "ArrowRight" ? 1 : e.key === "ArrowLeft" ? -1 : 0;
    if (!dir && e.key !== "Home" && e.key !== "End") return;
    e.preventDefault();
    setSt((x) => {
      const t = e.key === "Home" ? 0 : e.key === "End" ? 2 : (x.tab + dir + 3) % 3;
      requestAnimationFrame(() => root.current?.querySelector<HTMLElement>(`#ttab-${t}`)?.focus());
      return { ...x, tab: t };
    });
  };

  return (
    <div ref={root}>
      <TermView st={st} h={{ tab: (i) => set({ tab: i }), tabKey, run }} />
    </div>
  );
}
