"use client";

import { useCallback, useEffect, useRef, useState } from "react";
import { auto as copy } from "@/content/copy";
import { byN } from "@/content/samples";
import { toast } from "@/lib/toast";
import { anim, reduced, wait } from "@/lib/motion";
import { track } from "@/lib/analytics";
import { AutoView, initialAuto, type AutoState, type TrayItem } from "./AutoView";
import { REVIEW_EVT } from "@/lib/toast";

const item = (n: number, state: TrayItem["state"], folder?: TrayItem["folder"]): TrayItem => {
  const s = byN(n);
  return { key: `${n}`, kind: s.kind, was: s.was, s, state, folder };
};
const BATCH = [2, 3, 4, 5, 11, 12];

export default function AutoSortDemo() {
  const [st, setSt] = useState<AutoState>(initialAuto);
  const root = useRef<HTMLDivElement>(null);
  const alive = useRef(true);
  const stRef = useRef(st);
  stRef.current = st;
  useEffect(() => () => void (alive.current = false), []);

  const set = (p: Partial<AutoState>) => alive.current && setSt((x) => ({ ...x, ...p }));

  const undo = useCallback(() => {
    const cur = stRef.current;
    if (cur.undone) return null;
    track("demo_interaction", { demo: "auto", action: "undo" });
    const wasItems = cur.items.map((i) => ({ ...i, folder: undefined, state: "arrived" as const }));
    set({ items: wasItems, undone: true, live: "Put back." });
    const first = wasItems[0];
    return {
      line1: copy.putBack,
      line2: wasItems.length === 1 ? first.was : `${wasItems.length} files`,
      announce: "Put back.",
    };
  }, []);

  const review = useCallback(() => {
    track("demo_interaction", { demo: "auto", action: "review" });
    const w = window as Window & { __siftReview?: boolean };
    w.__siftReview = true;
    document.getElementById("sure")?.scrollIntoView({ behavior: reduced() ? "auto" : "smooth", block: "start" });
    window.dispatchEvent(new Event(REVIEW_EVT));
    toast.hide();
  }, []);

  const send = useCallback(async () => {
    const cur = stRef.current;
    if (cur.running) return;
    const press = cur.press % 3;
    track("demo_interaction", { demo: "auto", action: "send", step: press + 1 });
    const rm = reduced();
    set({ running: true, press: cur.press + 1, items: [], action: null, undone: false, live: "" });
    toast.hide();
    await wait(60);

    if (press === 0) {
      set({ items: [item(1, "downloading")] });
      await wait(30);
      const bar = root.current?.querySelector(".pbar i");
      if (bar) await anim(bar, { transform: ["scaleX(0)", "scaleX(1)"] }, { d: rm ? 200 : 900, e: "linear", fill: "forwards" })?.finished;
      set({ items: [item(1, "waiting")] });
      await wait(rm ? 200 : 600);
      set({ items: [item(1, "named", "Finance")], action: "Undo" });
      await wait(rm ? 100 : 500);
      const s = byN(1);
      toast.show({
        line1: s.tokens.map((t) => t.t).join(" "),
        line2: "Filed in Finance",
        button: "Undo",
        thumb: "invoice",
        announce: "Nimbus Cloud Services Invoice, filed in Finance. Undo available.",
        onAction: undo,
      });
    } else if (press === 1) {
      const arrived = BATCH.map((n) => item(n, "arrived"));
      for (let i = 0; i < arrived.length; i++) {
        set({ items: arrived.slice(0, i + 1) });
        await wait(rm ? 0 : 100);
      }
      await wait(rm ? 200 : 700);
      set({ items: BATCH.map((n) => item(n, "named", byN(n).folder!)), action: "Undo" });
      await wait(rm ? 100 : 500);
      toast.show({
        line1: "6 new files sorted",
        line2: "Finance 4 · Screenshots 2",
        button: "Undo",
        thumb: "invoice",
        announce: "6 new files sorted. Finance 4, Screenshots 2. Undo available.",
        onAction: undo,
      });
    } else {
      set({ items: [item(7, "arrived")] });
      await wait(rm ? 200 : 900);
      set({ items: [item(7, "unsure")], action: "Review" });
      await wait(rm ? 100 : 300);
      toast.show({
        line1: "IMG_4100.JPG",
        line2: "Sift is not sure about this one",
        button: "Review",
        thumb: "photoReceipt",
        announce: "IMG_4100.JPG. Sift is not sure about this one. Review available.",
        onAction: () => review(),
      });
    }
    set({ running: false });
  }, [undo, review]);

  const onAction = () => {
    if (stRef.current.action === "Review") review();
    else {
      const r = undo();
      if (r) toast.hide();
    }
  };

  return (
    <div ref={root}>
      <AutoView st={st} onSend={send} onAction={onAction} />
    </div>
  );
}
