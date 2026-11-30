"use client";

import { useCallback, useEffect, useRef, useState } from "react";
import { CATEGORIES, type Category, type Sample } from "@/content/samples";
import { sort as copy } from "@/content/copy";
import { anim, curve, D, reduced, wait } from "@/lib/motion";
import { track } from "@/lib/analytics";
import { SortView, initialSort, actionable, zero, type SortState } from "./SortView";

const ordered: Sample[] = CATEGORIES.flatMap((c) => actionable.filter((s) => s.folder === c));

function layer() {
  let l = document.querySelector<HTMLElement>(".flight-layer");
  if (!l) {
    l = document.createElement("div");
    l.className = "flight-layer";
    l.setAttribute("aria-hidden", "true");
    document.body.appendChild(l);
  }
  return l;
}

function center(r: DOMRect) {
  return { x: r.left + r.width / 2, y: r.top + r.height / 2 };
}

/** Clone of a 34 × 44 thumbnail (or a stack of three) placed in the fixed flight layer. */
function makeFlyer(src: SVGElement | null, at: DOMRect, stack = 0) {
  const el = document.createElement("div");
  el.className = "fl";
  el.style.left = at.left + at.width / 2 - 17 + "px";
  el.style.top = at.top + at.height / 2 - 22 + "px";
  const n = stack || 1;
  for (let i = 0; i < n; i++) {
    const c = (src?.cloneNode(true) as SVGElement) ?? document.createElementNS("http://www.w3.org/2000/svg", "svg");
    c.style.position = "absolute";
    c.style.inset = "0";
    c.style.width = "34px";
    c.style.height = "44px";
    if (stack) c.style.transform = `translate(${(i - 1) * 5}px, ${(1 - i) * 4}px) rotate(${(i - 1) * 4}deg)`;
    el.appendChild(c);
  }
  layer().appendChild(el);
  return el;
}

export default function SortDemo() {
  const [st, setSt] = useState<SortState>(initialSort);
  const root = useRef<HTMLDivElement>(null);
  const capTimer = useRef(0);
  const stRef = useRef(st);
  stRef.current = st;

  useEffect(() => () => clearTimeout(capTimer.current), []);

  const q = (sel: string) => root.current!.querySelector<HTMLElement>(sel);
  const qa = (sel: string) => Array.from(root.current!.querySelectorAll<HTMLElement>(sel));

  const bump = (c: Category, by: number) => {
    setSt((p) => ({ ...p, counts: { ...p.counts, [c]: Math.max(0, p.counts[c] + by) }, progress: p.progress + Math.abs(by) }));
    const tile = q(`.tile[data-c="${c}"]`);
    if (tile && !reduced()) {
      anim(tile, { transform: ["scale(1)", "scale(1.1)", "scale(1)"] }, { d: D.settle, e: "settle", fill: "none" });
      tile.classList.add("hot");
      setTimeout(() => tile.classList.remove("hot"), 200);
    }
  };

  const toggle = useCallback((n: number) => {
    setSt((p) =>
      p.phase !== "review" ? p : { ...p, checked: p.checked.includes(n) ? p.checked.filter((x) => x !== n) : [...p.checked, n] },
    );
  }, []);
  const toggleBand = useCallback((c: Category) => {
    setSt((p) => {
      if (p.phase !== "review") return p;
      const ns = actionable.filter((s) => s.folder === c).map((s) => s.n);
      const all = ns.every((n) => p.checked.includes(n));
      return { ...p, checked: all ? p.checked.filter((n) => !ns.includes(n)) : [...new Set([...p.checked, ...ns])] };
    });
  }, []);

  const sort = useCallback(async () => {
    const p = stRef.current;
    if (p.phase !== "review" || !p.checked.length) return;
    const go = ordered.filter((s) => p.checked.includes(s.n));
    track("demo_interaction", { demo: "sort", action: "sort", files: go.length });
    setSt((x) => ({ ...x, phase: "sorting", total: go.length, progress: 0, counts: zero, caption: false, live: "" }));
    clearTimeout(capTimer.current);
    const list = q(".list")!;
    const lr = list.getBoundingClientRect();
    const rm = reduced();

    if (rm) {
      go.forEach((s) => anim(q(`.row[data-n="${s.n}"]`), { opacity: [1, 0] }, { d: D.reduced, e: "fade", fill: "forwards" }));
      await wait(D.reduced);
      const counts = { ...zero };
      go.forEach((s) => (counts[s.folder as Category] += 1));
      setSt((x) => ({ ...x, counts, progress: go.length }));
    } else {
      const cap = window.innerWidth < 768 ? 8 : 99;
      const vis: Sample[] = [];
      const hidden: Sample[] = [];
      for (const s of go) {
        const r = q(`.row[data-n="${s.n}"]`)!.getBoundingClientRect();
        const cy = r.top + r.height / 2;
        if (cy > lr.top + 8 && cy < lr.bottom - 8 && vis.length < cap) vis.push(s);
        else hidden.push(s);
      }
      const flights: Promise<unknown>[] = [];
      vis.forEach((s, i) => {
        const row = q(`.row[data-n="${s.n}"]`)!;
        const th = row.querySelector<SVGElement>("svg.thumb");
        const from = th!.getBoundingClientRect();
        const tile = q(`.tile[data-c="${s.folder}"] .cat`)!;
        const to = tile.getBoundingClientRect();
        const fl = makeFlyer(th, from);
        th!.style.opacity = "0";
        const delay = i * 40;
        anim(fl, { transform: ["none", "scale(1.08)"] }, { d: 120, e: "out", delay, fill: "none" });
        const a = anim(fl, curve(center(from), center(to), { rot: i % 2 ? 4 : -4 }), { d: D.fly, e: "fly", delay: delay + 120, fill: "forwards" })!;
        anim(row, { height: ["56px", "0px"], opacity: [1, 0] }, { d: D.glide, e: "glide", delay: delay + 160, fill: "forwards" });
        flights.push(
          a.finished.then(() => {
            fl.remove();
            bump(s.folder as Category, 1);
          }),
        );
      });
      // Rows out of view travel as one stack of three per category
      const byCat = new Map<Category, Sample[]>();
      hidden.forEach((s) => byCat.set(s.folder as Category, [...(byCat.get(s.folder as Category) ?? []), s]));
      let k = vis.length;
      for (const [c, ss] of byCat) {
        const above = q(`.row[data-n="${ss[0].n}"]`)!.getBoundingClientRect().top < lr.top;
        const from = new DOMRect(lr.left + lr.width / 2 - 17, above ? lr.top + 4 : lr.bottom - 52, 34, 44);
        const src = q(`.row[data-n="${ss[0].n}"] svg.thumb`) as unknown as SVGElement;
        const to = q(`.tile[data-c="${c}"] .cat`)!.getBoundingClientRect();
        const fl = makeFlyer(src, from, 3);
        const delay = k++ * 40;
        anim(fl, { opacity: [0, 1] }, { d: 120, e: "fade", delay, fill: "backwards" });
        const a = anim(fl, curve(center(from), center(to), { rot: 4 }), { d: D.fly, e: "fly", delay: delay + 120, fill: "forwards" })!;
        flights.push(
          a.finished.then(() => {
            fl.remove();
            bump(c, ss.length);
          }),
        );
      }
      await Promise.all(flights);
      await wait(120);
    }
    setSt((x) => ({ ...x, phase: "done", moved: go.map((s) => s.n), resultN: rm ? go.length : 0, live: `${go.length} files sorted.` }));
    if (!rm) {
      const t0 = performance.now();
      const tick = (t: number) => {
        const k = Math.min(1, (t - t0) / 600);
        const e = 1 - (1 - k) ** 3;
        setSt((x) => ({ ...x, resultN: Math.round(e * go.length) }));
        if (k < 1) requestAnimationFrame(tick);
      };
      requestAnimationFrame(tick);
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  // Cross-fade the result card in
  useEffect(() => {
    if (st.phase === "done" || st.phase === "folders") {
      const el = q(st.phase === "done" ? ".result" : ".finder");
      anim(el, { opacity: [0, 1], transform: ["scale(.985)", "none"] }, { d: reduced() ? D.reduced : D.glide, e: "glide", fill: "none" });
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [st.phase]);

  const undo = useCallback(async () => {
    const p = stRef.current;
    if (p.phase !== "done") return;
    const back = ordered.filter((s) => p.moved.includes(s.n));
    track("demo_interaction", { demo: "sort", action: "undo" });
    const rm = reduced();
    const card = q(".result");
    if (card) await anim(card, { opacity: [1, 0] }, { d: D.fade, e: "fade", fill: "forwards" })?.finished;
    setSt((x) => ({ ...x, phase: "undoing", moved: [], total: back.length, progress: 0 }));
    // let React render the rows back, then fly the files home
    await new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r)));
    const list = q(".list")!;
    list.scrollTop = 0;
    qa(".row").forEach((r) => {
      r.getAnimations().forEach((a) => a.cancel());
      const t = r.querySelector<SVGElement>("svg.thumb");
      if (t) t.style.opacity = "";
    });
    const lr = list.getBoundingClientRect();
    if (rm) {
      back.forEach((s) => anim(q(`.row[data-n="${s.n}"]`), { opacity: [0, 1] }, { d: D.reduced, e: "fade", fill: "none" }));
      setSt((x) => ({ ...x, counts: zero }));
      await wait(D.reduced);
    } else {
      const vis: Sample[] = [];
      const hidden: Sample[] = [];
      for (const s of back) {
        const r = q(`.row[data-n="${s.n}"]`)!.getBoundingClientRect();
        const cy = r.top + r.height / 2;
        if (cy > lr.top + 8 && cy < lr.bottom - 8) vis.push(s);
        else hidden.push(s);
      }
      const dur = D.fly * 0.8;
      const flights: Promise<unknown>[] = [];
      [...hidden, ...vis].forEach((s) => {
        const row = q(`.row[data-n="${s.n}"]`)!;
        const kids = Array.from(row.children) as HTMLElement[];
        kids.forEach((k) => (k.style.opacity = "0"));
      });
      vis.forEach((s, i) => {
        const row = q(`.row[data-n="${s.n}"]`)!;
        const th = row.querySelector<SVGElement>("svg.thumb")!;
        const to = th.getBoundingClientRect();
        const from = q(`.tile[data-c="${s.folder}"] .cat`)!.getBoundingClientRect();
        const fl = makeFlyer(th, from);
        const frames = curve(center(from), center(to), { rot: i % 2 ? -4 : 4, startScale: 0.3, endScale: 1 }).map((f, j, arr) => ({
          ...f,
          opacity: j === 0 ? 0 : Math.min(1, j / 2),
          offset: arr[j].offset,
        }));
        const delay = i * 40;
        setTimeout(() => bump(s.folder as Category, -1), delay);
        const a = anim(fl, frames, { d: dur, e: "fly", delay, fill: "forwards" })!;
        flights.push(
          a.finished.then(() => {
            fl.remove();
            (Array.from(row.children) as HTMLElement[]).forEach((k) => {
              k.style.opacity = "";
              anim(k, { opacity: [0, 1] }, { d: D.glide, e: "glide", fill: "none" });
            });
          }),
        );
      });
      const byCat = new Map<Category, Sample[]>();
      hidden.forEach((s) => byCat.set(s.folder as Category, [...(byCat.get(s.folder as Category) ?? []), s]));
      let k = vis.length;
      for (const [c, ss] of byCat) {
        const from = q(`.tile[data-c="${c}"] .cat`)!.getBoundingClientRect();
        const to = new DOMRect(lr.left + lr.width / 2 - 17, lr.bottom - 52, 34, 44);
        const src = q(`.row[data-n="${ss[0].n}"] svg.thumb`) as unknown as SVGElement;
        const fl = makeFlyer(src, from, 3);
        const delay = k++ * 40;
        setTimeout(() => bump(c, -ss.length), delay);
        const frames = curve(center(from), center(to), { rot: -4, startScale: 0.3, endScale: 1 });
        const a = anim(fl, frames, { d: dur, e: "fly", delay, fill: "forwards" })!;
        flights.push(
          a.finished.then(() => {
            fl.remove();
            ss.forEach((s) =>
              (Array.from(q(`.row[data-n="${s.n}"]`)!.children) as HTMLElement[]).forEach((x) => (x.style.opacity = "")),
            );
          }),
        );
      }
      await Promise.all(flights);
    }
    setSt((x) => ({ ...x, phase: "review", counts: zero, progress: 0, total: 0, caption: true, live: "Put back." }));
    clearTimeout(capTimer.current);
    capTimer.current = window.setTimeout(() => setSt((x) => ({ ...x, caption: false })), 4000);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const folders = useCallback(() => {
    track("demo_interaction", { demo: "sort", action: "show_folders" });
    setSt((x) => ({ ...x, phase: "folders", folder: CATEGORIES.find((c) => x.counts[c] > 0) ?? null }));
  }, []);
  const back = useCallback(() => setSt((x) => ({ ...x, phase: "done" })), []);
  const pick = useCallback((c: Category) => setSt((x) => ({ ...x, folder: c })), []);

  return (
    <div ref={root}>
      <SortView st={st} h={{ toggle, toggleBand, sort, undo, folders, back, pick }} />
      <p className="after-caption caption" style={{ opacity: st.caption ? 1 : 0 }} aria-hidden={!st.caption}>
        {copy.putBack}
      </p>
    </div>
  );
}
