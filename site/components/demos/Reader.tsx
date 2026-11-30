"use client";

import { useEffect, useRef, type ReactNode } from "react";
import { anim, D, reduced } from "@/lib/motion";
import { hero } from "@/content/copy";
import { track as report } from "@/lib/analytics";

/**
 * The hero stage. All content is server-rendered (pages, fields, names); this island only chooses which
 * sample is showing, runs the reveal (spec §5.1) and links words, fields and boxes.
 */
export default function Reader({
  ids,
  reads,
  chips,
  panes,
  fields,
  names,
  hintRow,
}: {
  ids: string[];
  reads: string[];
  chips: ReactNode;
  panes: ReactNode;
  fields: ReactNode;
  names: ReactNode;
  hintRow: ReactNode;
}) {
  const stageRef = useRef<HTMLDivElement>(null);
  const liveRef = useRef<HTMLParagraphElement>(null);

  useEffect(() => {
    const stage = stageRef.current!;
    const live = liveRef.current!;
    const list = stage.querySelector<HTMLElement>('[role="listbox"]')!;
    const paper = stage.querySelector<HTMLElement>(".paperwrap")!;
    const sweep = stage.querySelector<HTMLElement>(".sweep")!;
    const hint = stage.querySelector<HTMLElement>(".hint-row");
    const opts = () => Array.from(list.querySelectorAll<HTMLElement>('[role="option"]'));
    const q = <T extends Element = HTMLElement>(sel: string, id: string) =>
      stage.querySelector<T & HTMLElement>(`${sel}[data-id="${id}"]`)!;

    let current = ids[0];
    let running: Animation[] = [];
    let touched = false;
    let sticky = false;
    let nudgeTimer = 0;
    let firstDone = false;
    const timers: number[] = [];

    const track = (a: Animation | null) => {
      if (a) running.push(a);
      return a;
    };
    const finishAll = () => {
      running.forEach((a) => {
        try {
          a.finish();
        } catch {}
      });
      running.forEach((a) => a.cancel());
      running = [];
      timers.splice(0).forEach(clearTimeout);
      stage.querySelectorAll(".fly-clone").forEach((n) => n.remove());
    };
    const later = (fn: () => void, ms: number) => timers.push(window.setTimeout(fn, ms));

    function show(id: string) {
      for (const sel of [".pane", ".fgroup", ".nb"]) {
        stage.querySelectorAll<HTMLElement>(sel).forEach((el) => (el.hidden = el.dataset.id !== id));
      }
    }

    function select(id: string) {
      opts().forEach((o) => {
        const on = o.dataset.id === id;
        o.setAttribute("aria-selected", String(on));
      });
    }

    function reveal(id: string, from?: HTMLElement) {
      finishAll();
      const prev = current;
      current = id;
      select(id);
      stage.dataset.phase = "run";
      if (!sticky) delete stage.dataset.active;
      const rm = reduced();
      const pane = q(".pane", id);
      const group = q(".fgroup", id);
      const nb = q(".nb", id);
      const prevPane = prev !== id ? q(".pane", prev) : null;

      const start = () => {
        show(id);
        const boxes = Array.from(pane.querySelectorAll<HTMLElement>("mark.ev"));
        const blocks = Array.from(group.querySelectorAll<HTMLElement>(".fblock"));
        const why = group.querySelector<HTMLElement>(".why");
        const nameEl = nb.querySelector<HTMLElement>(".name-xl");
        const toks = nameEl ? Array.from(nameEl.querySelectorAll<HTMLElement>(".name > span:not(.sr-only) > span")) : [];
        const underlines = nameEl ? Array.from(nameEl.querySelectorAll<HTMLElement>(".tok[data-f]")) : [];
        const was = nb.querySelector<HTMLElement>(".was");
        const dest = nb.querySelector<HTMLElement>(".dest");
        const doubt = nb.querySelector<HTMLElement>(".doubt");

        if (rm) {
          const all = [pane, ...blocks, why, nameEl, was, dest].filter(Boolean) as HTMLElement[];
          all.forEach((el) => track(anim(el, { opacity: [0, 1] }, { d: D.reduced, e: "fade" })));
          later(done, D.reduced);
          return;
        }

        // Page arrives
        track(anim(pane, { opacity: [0, 1], transform: ["scale(.97)", "scale(1)"] }, { d: D.glide, e: "glide", delay: from ? 200 : 0 }));
        const base = from ? 350 : 150;
        // Sweep
        track(
          anim(
            sweep,
            [
              { transform: "translateY(-100%)", opacity: 1 },
              { transform: `translateY(${100 / 0.22}%)`, opacity: 1 },
            ],
            { d: 900, e: "linear", delay: base, fill: "none" },
          ),
        );
        // Boxes in page order, as the band passes
        const H = pane.getBoundingClientRect().height || 466;
        const top = pane.getBoundingClientRect().top;
        const order = boxes
          .map((b) => ({ b, y: (b.getBoundingClientRect().top - top) / H }))
          .sort((a, c) => a.y - c.y);
        let last = base;
        const seen = new Set<string>();
        for (const { b, y } of order) {
          const t = base + Math.max(0, Math.min(1, y + 0.11)) * 900;
          const rect = b.querySelector("rect");
          const tag = b.querySelector<HTMLElement>(".tag");
          const dashed = b.classList.contains("dashed");
          if (rect && !dashed) track(anim(rect, { strokeDashoffset: [1, 0] }, { d: 250, e: "out", delay: t }));
          if (rect) track(anim(rect, { fillOpacity: [0, 1] }, { d: 150, e: "out", delay: t }));
          if (dashed) track(anim(b.querySelector("svg"), { opacity: [0, 1] }, { d: 250, e: "out", delay: t }));
          if (tag) track(anim(tag, { opacity: [0, 1], transform: ["scale(.6)", "scale(1)"] }, { d: D.snap, e: "snap", delay: t + 60 }));
          const f = b.dataset.f!;
          const block = blocks.find((k) => k.dataset.f === f && !k.dataset.nobox);
          if (block && !seen.has(f)) {
            seen.add(f);
            track(anim(block, { opacity: [0, 1], transform: ["translateY(6px)", "none"] }, { d: D.glide, e: "glide", delay: t + 80 }));
          }
          last = Math.max(last, t + 80);
        }
        // Fields with no box (file date, inferred), then WHY
        let extra = last;
        for (const k of blocks) {
          if (seen.has(k.dataset.f!) && !k.dataset.nobox) continue;
          extra += 90;
          track(anim(k, { opacity: [0, 1], transform: ["translateY(6px)", "none"] }, { d: D.glide, e: "glide", delay: extra }));
        }
        if (why) track(anim(why, { opacity: [0, 1], transform: ["translateY(6px)", "none"] }, { d: D.glide, e: "glide", delay: extra + 60 }));

        // Name morph
        const m = extra + 120;
        if (was) {
          const wp = was.querySelector<HTMLElement>(".wp")!;
          const wn = was.querySelector<HTMLElement>(".wn")!;
          const dx = wp.offsetWidth;
          const big = window.innerWidth < 768 ? 18 / 12 : 26 / 12;
          track(
            anim(
              wn,
              [
                { transform: `translate(${-dx}px, -30px) scale(${big})`, opacity: 1 },
                { transform: `translate(${-dx}px, -30px) scale(${big})`, opacity: 1, offset: 0.001 },
                { transform: "none", opacity: 1 },
              ],
              { d: D.glide, e: "glide", delay: m },
            ),
          );
          // the old name holds the name's place while the page is read
          track(anim(wn, { opacity: [0, 1] }, { d: 120, e: "fade", fill: "backwards" }));
          track(anim(wp, { opacity: [0, 1] }, { d: D.glide, e: "fade", delay: m + 200 }));
        }
        toks.forEach((tk, i) =>
          track(
            anim(
              tk,
              { opacity: [0, 1], transform: ["translateY(8px)", "none"], filter: ["blur(4px)", "blur(0)"] },
              { d: D.glide, e: "glide", delay: m + 140 + i * 45 },
            ),
          ),
        );
        underlines.forEach((u, i) =>
          track(
            anim(u, { transform: ["scaleX(0)", "scaleX(1)"] }, {
              d: 200,
              e: "out",
              delay: m + 140 + toks.length * 45 + 160 + i * 120,
              pseudo: "::after",
            }),
          ),
        );
        const endT = m + 140 + toks.length * 45 + 160 + underlines.length * 120 + 80;
        if (!toks.length && nameEl) track(anim(nameEl, { opacity: [0, 1] }, { d: D.glide, e: "glide", delay: m }));
        if (doubt) track(anim(doubt, { opacity: [0, 1], transform: ["scale(.6)", "none"] }, { d: D.snap, e: "snap", delay: endT - 100 }));
        if (dest) track(anim(dest, { opacity: [0, 1], transform: ["scale(.6)", "none"] }, { d: D.settle, e: "settle", delay: endT }));
        later(done, endT + 200);
      };

      if (prevPane && !rm) {
        track(anim(prevPane, { opacity: [1, 0] }, { d: D.fade, e: "fade" }));
        // the chip lifts and its thumbnail crosses to the page
        if (from) {
          track(anim(from, { scale: ["1", "1.04", "1"], filter: ["none", "drop-shadow(0 12px 12px rgba(0,0,0,.18))", "none"] }, { d: 420, e: "glide", fill: "none" }));
          const th = from.querySelector("svg.thumb");
          if (th) {
            const a = th.getBoundingClientRect();
            const b = paper.getBoundingClientRect();
            const clone = th.cloneNode(true) as SVGElement;
            clone.classList.add("fly-clone");
            Object.assign(clone.style, {
              position: "fixed",
              left: a.left + "px",
              top: a.top + "px",
              width: a.width + "px",
              height: a.height + "px",
              zIndex: "70",
              pointerEvents: "none",
              transformOrigin: "0 0",
            });
            stage.appendChild(clone);
            const sx = b.width / a.width;
            const fly = anim(
              clone,
              [
                { transform: "none", opacity: 1 },
                { transform: `translate(${b.left - a.left}px, ${b.top - a.top}px) scale(${sx})`, opacity: 0.0 },
              ],
              { d: D.fly, e: "fly", fill: "none" },
            );
            if (fly) {
              track(fly);
              fly.onfinish = () => clone.remove();
              fly.oncancel = () => clone.remove();
            }
          }
        }
        later(start, D.fade);
      } else start();

      function done() {
        live.textContent = reads[ids.indexOf(id)];
        if (!firstDone) {
          firstDone = true;
          nudgeTimer = window.setTimeout(nudge, 3000);
        }
      }
    }

    function nudge() {
      if (touched || reduced() || current !== ids[0]) return;
      const nb = q(".nb", current);
      const tok = nb.querySelector<HTMLElement>('.tok[data-f="amount"]');
      const box = q(".pane", current).querySelector<HTMLElement>('mark.ev[data-f="amount"]');
      if (tok)
        anim(tok, { opacity: [1, 0.3, 1] }, {
          d: 600,
          e: "linear",
          fill: "none",
          pseudo: "::after",
        });
      if (box) {
        box.classList.add("glow");
        window.setTimeout(() => box.classList.remove("glow"), 900);
      }
    }

    // ── Linking ──
    const fieldOf = (t: EventTarget | null) => {
      const el = (t as HTMLElement | null)?.closest?.<HTMLElement>(".tok[data-f], .fblock[data-f], mark.ev[data-f]");
      return el && stage.contains(el) ? el : null;
    };
    const setActive = (f: string | null, fromTok = false) => {
      if (f) {
        stage.dataset.active = f;
        if (fromTok && hint) hint.dataset.gone = "";
      } else delete stage.dataset.active;
    };
    const onOver = (e: PointerEvent) => {
      if (e.pointerType === "touch" || sticky) return;
      const el = fieldOf(e.target);
      setActive(el?.dataset.f ?? null, !!el?.classList.contains("tok"));
      if (el) markTouched();
    };
    const onLeave = () => {
      if (!sticky) setActive(null);
    };
    const onFocusIn = (e: FocusEvent) => {
      const el = fieldOf(e.target);
      if (el) {
        setActive(el.dataset.f!, el.classList.contains("tok"));
        markTouched();
      }
    };
    const onFocusOut = (e: FocusEvent) => {
      if (!fieldOf(e.relatedTarget) && !sticky) setActive(null);
    };
    let lastPointer = "mouse";
    let pinned = "";
    const onDown = (e: PointerEvent) => {
      lastPointer = e.pointerType;
    };
    const onClick = (e: MouseEvent) => {
      const el = fieldOf(e.target);
      if (!el) return;
      if (lastPointer === "touch" || e.detail === 0) {
        markTouched();
        // Focus lands before the click and has already lit this field, so compare with the one pinned by the last tap.
        if (sticky && pinned === el.dataset.f) {
          sticky = false;
          setActive(null);
        } else {
          sticky = lastPointer === "touch";
          pinned = el.dataset.f!;
          setActive(el.dataset.f!, el.classList.contains("tok"));
        }
      }
    };
    const onDocDown = (e: PointerEvent) => {
      if (sticky && !fieldOf(e.target)) {
        sticky = false;
        setActive(null);
      }
    };
    const markTouched = () => {
      if (!touched) report("demo_interaction", { demo: "hero", action: "first_touch" });
      touched = true;
      clearTimeout(nudgeTimer);
    };

    // ── Choosing a file ──
    const choose = (opt: HTMLElement) => {
      markTouched();
      sticky = false;
      opts().forEach((o) => (o.tabIndex = o === opt ? 0 : -1));
      reveal(opt.dataset.id!, opt);
      report("demo_interaction", { demo: "hero", action: "read", file: opt.dataset.id! });
    };
    const onKey = (e: KeyboardEvent) => {
      const o = opts();
      const i = o.indexOf(document.activeElement as HTMLElement);
      if (i < 0) return;
      const horiz = getComputedStyle(list).flexDirection === "row";
      const next = e.key === "ArrowDown" || (horiz && e.key === "ArrowRight");
      const prevK = e.key === "ArrowUp" || (horiz && e.key === "ArrowLeft");
      if (next || prevK) {
        e.preventDefault();
        const j = (i + (next ? 1 : -1) + o.length) % o.length;
        o.forEach((x, k) => (x.tabIndex = k === j ? 0 : -1));
        o[j].focus();
        o[j].scrollIntoView({ block: "nearest", inline: "nearest" });
      } else if (e.key === "Home" || e.key === "End") {
        e.preventDefault();
        const j = e.key === "Home" ? 0 : o.length - 1;
        o.forEach((x, k) => (x.tabIndex = k === j ? 0 : -1));
        o[j].focus();
      } else if (e.key === "Enter" || e.key === " ") {
        e.preventDefault();
        choose(o[i]);
      }
    };

    // Drag a chip onto the page (pointer events)
    let drag: { opt: HTMLElement; x: number; y: number; ghost?: HTMLElement; id: number } | null = null;
    const onChipDown = (e: PointerEvent) => {
      const opt = (e.target as HTMLElement).closest<HTMLElement>('[role="option"]');
      if (!opt || e.button !== 0) return;
      drag = { opt, x: e.clientX, y: e.clientY, id: e.pointerId };
    };
    const overPaper = (x: number, y: number) => {
      const r = paper.getBoundingClientRect();
      return x >= r.left && x <= r.right && y >= r.top && y <= r.bottom;
    };
    const onMove = (e: PointerEvent) => {
      if (!drag || e.pointerId !== drag.id) return;
      if (e.pointerType === "touch") return;
      const dx = e.clientX - drag.x;
      const dy = e.clientY - drag.y;
      if (!drag.ghost && Math.hypot(dx, dy) > 6) {
        const r = drag.opt.getBoundingClientRect();
        const g = drag.opt.cloneNode(true) as HTMLElement;
        g.removeAttribute("id");
        g.setAttribute("aria-hidden", "true");
        g.classList.add("drag-ghost");
        Object.assign(g.style, { left: r.left + "px", top: r.top + "px", width: r.width + "px", margin: "0" });
        g.dataset.ox = String(r.left);
        g.dataset.oy = String(r.top);
        document.body.appendChild(g);
        drag.opt.classList.add("dragging");
        drag.ghost = g;
      }
      if (drag.ghost) {
        e.preventDefault();
        drag.ghost.style.translate = `${dx}px ${dy}px`;
        paper.classList.toggle("over", overPaper(e.clientX, e.clientY));
      }
    };
    const onUp = (e: PointerEvent) => {
      if (!drag || e.pointerId !== drag.id) return;
      const d = drag;
      drag = null;
      paper.classList.remove("over");
      if (d.ghost) {
        d.ghost.remove();
        d.opt.classList.remove("dragging");
        if (overPaper(e.clientX, e.clientY)) choose(d.opt);
        suppressClick = true;
        setTimeout(() => (suppressClick = false), 0);
      }
    };
    let suppressClick = false;
    const onChipClick = (e: MouseEvent) => {
      const opt = (e.target as HTMLElement).closest<HTMLElement>('[role="option"]');
      if (!opt || suppressClick) return;
      opt.focus({ preventScroll: true });
      choose(opt);
    };

    stage.addEventListener("pointerover", onOver);
    stage.addEventListener("pointerleave", onLeave);
    stage.addEventListener("focusin", onFocusIn);
    stage.addEventListener("focusout", onFocusOut);
    stage.addEventListener("pointerdown", onDown);
    stage.addEventListener("click", onClick);
    document.addEventListener("pointerdown", onDocDown);
    list.addEventListener("keydown", onKey);
    list.addEventListener("pointerdown", onChipDown);
    list.addEventListener("click", onChipClick);
    window.addEventListener("pointermove", onMove, { passive: false });
    window.addEventListener("pointerup", onUp);
    window.addEventListener("pointercancel", onUp);

    // First reveal: when fonts are ready, or after 400 ms, whichever is first
    let started = false;
    const go = () => {
      if (started) return;
      started = true;
      reveal(ids[0]);
    };
    const t = window.setTimeout(go, 400);
    document.fonts?.ready.then(go);

    return () => {
      clearTimeout(t);
      clearTimeout(nudgeTimer);
      finishAll();
      stage.removeEventListener("pointerover", onOver);
      stage.removeEventListener("pointerleave", onLeave);
      stage.removeEventListener("focusin", onFocusIn);
      stage.removeEventListener("focusout", onFocusOut);
      stage.removeEventListener("pointerdown", onDown);
      stage.removeEventListener("click", onClick);
      document.removeEventListener("pointerdown", onDocDown);
      list.removeEventListener("keydown", onKey);
      list.removeEventListener("pointerdown", onChipDown);
      list.removeEventListener("click", onChipClick);
      window.removeEventListener("pointermove", onMove);
      window.removeEventListener("pointerup", onUp);
      window.removeEventListener("pointercancel", onUp);
    };
  }, [ids, reads]);

  return (
    <div className="stage card linkable" data-phase="pre" ref={stageRef}>
      <div className="pile">
        <p className="eyebrow" id="pile-label">
          {hero.pile}
        </p>
        <div className="chips" role="listbox" aria-labelledby="pile-label">
          {chips}
        </div>
        <p className="hint caption">{hero.pick}</p>
      </div>
      <div className="desk">
        <div className="paperwrap">
          {panes}
          <div className="sweep" aria-hidden="true" />
        </div>
      </div>
      <div className="fields">{fields}</div>
      <div className="namebar">
        {names}
        {hintRow}
      </div>
      <p className="sr-only" aria-live="polite" ref={liveRef} />
    </div>
  );
}
