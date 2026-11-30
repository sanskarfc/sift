"use client";

import { useEffect, useRef, useState } from "react";
import { DOWNLOAD_URL } from "@/content/links";
import { hero, cta, send } from "@/content/copy";
import { arrivedVia } from "@/lib/platform";
import { Icon } from "./Icon";
import { track } from "@/lib/analytics";

const EVT = "sift:download";

/** The Mac call to action. Phones and tablets get SendToMac instead (spec §6.1); CSS picks one before paint. */
export function DownloadButton({ where, small = false, label }: { where: string; small?: boolean; label?: string }) {
  const [state, setState] = useState<"idle" | "busy" | "again">("idle");
  const t = useRef(0);
  useEffect(() => () => clearTimeout(t.current), []);
  return (
    <a
      className={"btn btn-primary" + (small ? " btn-sm" : "")}
      href={DOWNLOAD_URL}
      download
      onClick={() => {
        setState("busy");
        track("download_click", { location: where });
        window.dispatchEvent(new CustomEvent(EVT, { detail: { where } }));
        clearTimeout(t.current);
        t.current = window.setTimeout(() => setState("again"), 3000);
      }}
    >
      {!small && <Icon name="apple" width={17} height={17} style={{ marginTop: -2 }} />}
      <span aria-live="polite">{state === "busy" ? cta.downloading : state === "again" ? cta.again : (label ?? hero.primary)}</span>
    </a>
  );
}

export function CtaCaption({ where, text }: { where: string; text: string }) {
  const [shown, setShown] = useState(text);
  useEffect(() => {
    if (where === "hero" && arrivedVia()) setShown(send.arrived);
    else if (!/Mac/i.test(navigator.userAgent)) setShown(hero.captionOther);
    const on = (e: Event) => {
      if ((e as CustomEvent).detail.where === where) setShown(cta.after);
    };
    window.addEventListener(EVT, on);
    return () => window.removeEventListener(EVT, on);
  }, [where]);
  return (
    <p className="caption" aria-live="polite">
      {shown}
    </p>
  );
}
