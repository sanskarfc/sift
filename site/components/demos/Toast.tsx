"use client";

import { useEffect, useRef, useState } from "react";
import { toast, type ToastMsg } from "@/lib/toast";
import { anim, D, reduced } from "@/lib/motion";
import { Thumb } from "@/components/ui/Thumb";
import { Icon } from "@/components/ui/Icon";

/** The notch toast. Drops from the top of the visitor's own viewport (spec §5.4). Mounted once in layout. */
export default function Toast() {
  const [msg, setMsg] = useState<ToastMsg | null>(null);
  const [after, setAfter] = useState<{ line1: string; line2: string } | null>(null);
  const [say, setSay] = useState("");
  const root = useRef<HTMLDivElement>(null);
  const open = useRef(false);
  const timer = useRef(0);
  const paused = useRef(false);
  const remaining = useRef(5000);
  const started = useRef(0);
  const current = useRef<ToastMsg | null>(null);

  const narrow = () => window.innerWidth < 520;
  const shapeFrom = () => (narrow() ? "inset(0 30% 100% 30% round 22px)" : "inset(0 120px 100% 120px round 0 0 22px 22px)");
  const shapeTo = () => (narrow() ? "inset(0 0 0 0 round 22px)" : "inset(0 0 0 0 round 0 0 22px 22px)");

  const arm = (ms: number) => {
    clearTimeout(timer.current);
    remaining.current = ms;
    started.current = Date.now();
    if (!paused.current) timer.current = window.setTimeout(close, ms);
  };

  function contentEls() {
    const r = root.current!;
    return Array.from(r.querySelectorAll<HTMLElement>(".content > *"));
  }

  function enter() {
    const r = root.current!;
    const shape = r.querySelector<HTMLElement>(".shape")!;
    const els = contentEls();
    r.style.visibility = "visible";
    r.dataset.open = "";
    if (reduced()) {
      shape.style.clipPath = shapeTo();
      anim(shape, { opacity: [0, 1] }, { d: D.reduced, e: "fade" });
      els.forEach((e) => anim(e, { opacity: [0, 1] }, { d: D.reduced, e: "fade" }));
      return;
    }
    shape.style.clipPath = shapeTo();
    anim(shape, { clipPath: [shapeFrom(), shapeTo()], transform: ["translateY(-2px)", "none"] }, { d: D.settle, e: "settle" });
    els.forEach((e, i) =>
      anim(
        e,
        i === 0 ? { opacity: [0, 1], transform: ["scale(.6)", "none"] } : { opacity: [0, 1], transform: ["translateY(3px)", "none"] },
        { d: i === 0 ? D.snap : D.glide, e: i === 0 ? "snap" : "glide", delay: 120 + i * 60 },
      ),
    );
  }

  function close() {
    clearTimeout(timer.current);
    if (!open.current) return;
    open.current = false;
    const r = root.current;
    if (!r) return;
    const shape = r.querySelector<HTMLElement>(".shape")!;
    const els = contentEls();
    const rm = reduced();
    els.forEach((e) => anim(e, { opacity: [1, 0] }, { d: 100, e: "fade" }));
    const a = rm
      ? anim(shape, { opacity: [1, 0] }, { d: D.reduced, e: "fade" })
      : anim(shape, { clipPath: [shapeTo(), shapeFrom()] }, { d: D.glide, e: "glide", delay: 100 });
    delete r.dataset.open;
    const end = () => {
      if (open.current) return;
      r.style.visibility = "hidden";
      shape.style.clipPath = "";
      shape.getAnimations().forEach((x) => x.cancel());
      els.forEach((e) => e.getAnimations().forEach((x) => x.cancel()));
      current.current?.onClose?.();
      current.current = null;
      setMsg(null);
      setAfter(null);
    };
    if (a) a.onfinish = end;
    else end();
    if (r.contains(document.activeElement)) (document.activeElement as HTMLElement).blur();
  }

  useEffect(() => {
    const off = toast.on((m) => {
      if (!m) return close();
      const wasOpen = open.current;
      current.current?.onClose?.();
      current.current = m;
      setAfter(null);
      setMsg(m);
      setSay(m.announce);
      open.current = true;
      requestAnimationFrame(() => {
        if (wasOpen) contentEls().forEach((e) => anim(e, { opacity: [0, 1] }, { d: D.glide, e: "fade" }));
        else enter();
      });
      arm(5000);
    });
    const key = (e: KeyboardEvent) => {
      if (e.key === "Escape" && open.current) close();
    };
    document.addEventListener("keydown", key);
    return () => {
      off();
      document.removeEventListener("keydown", key);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const pause = () => {
    if (!open.current || paused.current) return;
    paused.current = true;
    clearTimeout(timer.current);
    remaining.current = Math.max(800, remaining.current - (Date.now() - started.current));
  };
  const resume = () => {
    if (!paused.current) return;
    paused.current = false;
    if (open.current) arm(remaining.current);
  };

  const act = () => {
    const m = current.current;
    if (!m) return;
    const res = m.onAction?.();
    if (res) {
      const els = contentEls().slice(1, 2);
      els.forEach((e) => anim(e, { opacity: [0, 1] }, { d: D.glide, e: "fade" }));
      setAfter({ line1: res.line1, line2: res.line2 });
      setSay(res.announce);
      arm(2000);
    } else close();
  };

  return (
    <div
      className="toast"
      ref={root}
      style={{ visibility: "hidden" }}
      onPointerEnter={pause}
      onPointerLeave={resume}
      onFocus={pause}
      onBlur={resume}
    >
      <div className="shape" />
      <div className="ears" aria-hidden="true" />
      <div className="content">
        <Thumb kind={msg?.thumb ?? "invoice"} />
        <div style={{ minWidth: 0 }}>
          <div className="t1">{after?.line1 ?? msg?.line1}</div>
          <div className="t2">{after?.line2 ?? msg?.line2}</div>
        </div>
        <button type="button" className="tb" onClick={act} disabled={!msg || !!after} aria-label={after ? "Done" : undefined}>
          {after ? <Icon name="check" width={14} height={14} /> : (msg?.button ?? "Undo")}
        </button>
      </div>
      <p className="sr-only" role="status">
        {say}
      </p>
    </div>
  );
}
