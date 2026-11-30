"use client";

import { useEffect, useState } from "react";
import { footer } from "@/content/copy";

/** Nav: hairline after 8 px of scroll; Download hidden while the hero CTA is on screen. Section heads fade up once. */
export function PageEffects() {
  useEffect(() => {
    const nav = document.querySelector<HTMLElement>(".nav");
    const cta = document.querySelector<HTMLElement>(".nav-cta");
    const onScroll = () => {
      if (!nav) return;
      if (window.scrollY > 8) nav.dataset.scrolled = "";
      else delete nav.dataset.scrolled;
    };
    onScroll();
    window.addEventListener("scroll", onScroll, { passive: true });
    const hero = document.getElementById("hero-cta");
    let io1: IntersectionObserver | undefined;
    if (hero && cta) {
      io1 = new IntersectionObserver(([e]) => {
        if (e.isIntersecting) cta.dataset.hide = "";
        else delete cta.dataset.hide;
      });
      io1.observe(hero);
    }
    const io2 = new IntersectionObserver(
      (es) =>
        es.forEach((e) => {
          if (e.isIntersecting) {
            e.target.classList.add("in");
            io2.unobserve(e.target);
          }
        }),
      { threshold: 0.2 },
    );
    document.querySelectorAll("[data-reveal]").forEach((el) => io2.observe(el));
    return () => {
      window.removeEventListener("scroll", onScroll);
      io1?.disconnect();
      io2.disconnect();
    };
  }, []);
  return null;
}

type Theme = "system" | "light" | "dark";

export function ThemeSwitch() {
  const [t, setT] = useState<Theme>("system");
  useEffect(() => {
    try {
      const v = localStorage.getItem("sift-theme");
      if (v === "light" || v === "dark") setT(v);
    } catch {}
  }, []);
  const pick = (v: Theme) => {
    setT(v);
    try {
      if (v === "system") localStorage.removeItem("sift-theme");
      else localStorage.setItem("sift-theme", v);
    } catch {}
    if (v === "system") document.documentElement.removeAttribute("data-theme");
    else document.documentElement.dataset.theme = v;
  };
  const opts: Theme[] = ["system", "light", "dark"];
  return (
    <div className="seg">
      <span id="theme-label">{footer.theme}</span>
      <div role="radiogroup" aria-labelledby="theme-label">
        {opts.map((o, i) => (
          <button
            key={o}
            type="button"
            role="radio"
            aria-checked={t === o}
            tabIndex={t === o ? 0 : -1}
            onClick={() => pick(o)}
            onKeyDown={(e) => {
              const d = e.key === "ArrowRight" || e.key === "ArrowDown" ? 1 : e.key === "ArrowLeft" || e.key === "ArrowUp" ? -1 : 0;
              if (!d) return;
              e.preventDefault();
              const n = opts[(i + d + 3) % 3];
              pick(n);
              (e.currentTarget.parentElement?.children[(i + d + 3) % 3] as HTMLElement)?.focus();
            }}
          >
            {footer.themes[i]}
          </button>
        ))}
      </div>
    </div>
  );
}
