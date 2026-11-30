"use client";

import { useCallback, useEffect, useRef, useState } from "react";
import { anim, D, reduced } from "@/lib/motion";
import { track } from "@/lib/analytics";
import { InboxView, initialInbox, type InboxState } from "./InboxView";

import { REVIEW_EVT } from "@/lib/toast";

export default function InboxDemo() {
  const [st, setSt] = useState<InboxState>(initialInbox);
  const root = useRef<HTMLDivElement>(null);

  const items = () => Array.from(root.current?.querySelectorAll<HTMLElement>('.menu [role^="menuitem"]') ?? []);
  const focusItem = (i: number) => {
    const it = items();
    if (it.length) it[(i + it.length) % it.length].focus();
  };
  const trigger = () => root.current?.querySelector<HTMLElement>(".amt-btn");

  const openMenu = useCallback(() => {
    setSt((p) => ({ ...p, menu: true }));
    requestAnimationFrame(() => {
      const m = root.current?.querySelector(".menu");
      anim(m, { opacity: [0, 1], transform: ["scale(.96) translateY(-4px)", "none"] }, { d: reduced() ? D.reduced : D.snap, e: "snap", fill: "none" });
      focusItem(0);
    });
  }, []);
  const closeMenu = useCallback((refocus = true) => {
    setSt((p) => ({ ...p, menu: false }));
    if (refocus) requestAnimationFrame(() => trigger()?.focus());
  }, []);

  // Review from the toast opens the amount menu
  useEffect(() => {
    const go = () => {
      setSt(initialInbox);
      setTimeout(openMenu, 450);
    };
    const w = window as Window & { __siftReview?: boolean };
    if (w.__siftReview) {
      w.__siftReview = false;
      go();
    }
    window.addEventListener(REVIEW_EVT, go);
    return () => window.removeEventListener(REVIEW_EVT, go);
  }, [openMenu]);

  // The pulse ring plays once when the card enters view
  useEffect(() => {
    const el = root.current;
    if (!el || reduced()) return;
    const io = new IntersectionObserver(
      ([e]) => {
        if (!e.isIntersecting) return;
        io.disconnect();
        const ring = el.querySelector(".ring");
        anim(ring, { opacity: [0, 0.9, 0], transform: ["scale(.9)", "scale(1.25)"] }, { d: 1100, e: "out", delay: 500, fill: "none" });
      },
      { threshold: 0.6 },
    );
    io.observe(el.querySelector(".sure-card") ?? el);
    return () => io.disconnect();
  }, []);

  // Click outside closes the menu
  useEffect(() => {
    if (!st.menu) return;
    const down = (e: PointerEvent) => {
      const t = e.target as HTMLElement;
      if (!t.closest(".menu") && !t.closest(".amt-btn")) closeMenu(false);
    };
    document.addEventListener("pointerdown", down);
    return () => document.removeEventListener("pointerdown", down);
  }, [st.menu, closeMenu]);

  const menuKey = (e: React.KeyboardEvent) => {
    const inMenu = (e.target as HTMLElement).closest(".menu");
    if (!inMenu) {
      if (e.key === "ArrowDown" || e.key === "ArrowUp") {
        e.preventDefault();
        openMenu();
      }
      return;
    }
    const it = items();
    const i = it.indexOf(document.activeElement as HTMLElement);
    if (e.key === "ArrowDown") {
      e.preventDefault();
      focusItem(i + 1);
    } else if (e.key === "ArrowUp") {
      e.preventDefault();
      focusItem(i - 1);
    } else if (e.key === "Home") {
      e.preventDefault();
      focusItem(0);
    } else if (e.key === "End") {
      e.preventDefault();
      focusItem(-1);
    } else if (e.key === "Escape") {
      e.preventDefault();
      closeMenu();
    } else if (e.key === "Tab") {
      closeMenu(false);
    }
  };

  const fadeDoubt = () => {
    const d = root.current?.querySelector(".inbox-row .doubt");
    anim(d, { opacity: [1, 0] }, { d: D.fade, e: "fade", fill: "forwards" });
  };

  const h = {
    toggleMenu: () => (st.menu ? closeMenu() : openMenu()),
    menuKey,
    choose: (v: string) => {
      track("demo_interaction", { demo: "inbox", action: "choose_amount", value: v });
      fadeDoubt();
      setSt((p) => ({ ...p, amount: v, chosen: true, menu: false, live: `Amount set to ${v}.` }));
      requestAnimationFrame(() => trigger()?.focus());
    },
    edit: () => {
      track("demo_interaction", { demo: "inbox", action: "type_amount" });
      setSt((p) => ({ ...p, menu: false, editing: true }));
    },
    commitEdit: (v: string) => {
      const val = v.trim() || "₹1,486";
      fadeDoubt();
      setSt((p) => (p.editing ? { ...p, amount: val, editing: false, chosen: true, live: `Amount set to ${val}.` } : p));
      requestAnimationFrame(() => trigger()?.focus());
    },
    remove: () => {
      track("demo_interaction", { demo: "inbox", action: "remove_amount" });
      fadeDoubt();
      const name = root.current?.querySelector(".inbox-row .name");
      setSt((p) => ({ ...p, amount: null, menu: false, chosen: true, live: "Amount removed from the name." }));
      requestAnimationFrame(() => {
        anim(name, { transform: ["translateX(12px)", "none"] }, { d: reduced() ? D.reduced : D.glide, e: "glide", fill: "none" });
        root.current?.querySelector<HTMLElement>(".sure-actions .btn-primary, .sure-actions .btn:last-child")?.focus();
      });
    },
    file: () => finish("Filed in Finance."),
    leave: () => finish("Left alone."),
    reset: () => {
      track("demo_interaction", { demo: "inbox", action: "start_over" });
      setSt(initialInbox);
    },
  };

  function finish(msg: string) {
    track("demo_interaction", { demo: "inbox", action: msg.startsWith("Filed") ? "file_it" : "leave_alone" });
    const row = root.current?.querySelector<HTMLElement>(".inbox-row");
    const acts = root.current?.querySelector<HTMLElement>(".sure-actions");
    const rm = reduced();
    const a = anim(row, rm ? { opacity: [1, 0] } : { opacity: [1, 0], transform: ["none", "translateY(-8px) scale(.98)"] }, {
      d: rm ? D.reduced : D.glide,
      e: "glide",
      fill: "forwards",
    });
    anim(acts, { opacity: [1, 0] }, { d: D.fade, e: "fade", fill: "forwards" });
    const end = () => {
      setSt((p) => ({ ...p, done: true, menu: false, live: msg + " Nothing needs you." }));
      requestAnimationFrame(() => {
        const e = root.current?.querySelector(".empty");
        anim(e, { opacity: [0, 1], transform: ["translateY(6px)", "none"] }, { d: rm ? D.reduced : D.glide, e: "glide", fill: "none" });
        root.current?.querySelector<HTMLElement>(".empty button")?.focus({ preventScroll: true });
      });
    };
    if (a) a.onfinish = end;
    else end();
  }

  return (
    <div ref={root} style={{ display: "contents" }}>
      <InboxView st={st} h={h} />
    </div>
  );
}
