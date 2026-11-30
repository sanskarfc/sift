"use client";

import { useEffect, useRef, useState } from "react";
import { DOWNLOAD_URL, SITE_URL } from "@/content/links";
import { hero, cta } from "@/content/copy";
import { usePlatform } from "@/lib/platform";
import { Icon } from "./Icon";
import { track } from "@/lib/analytics";

const EVT = "sift:download";

export function DownloadButton({ where, small = false, label }: { where: string; small?: boolean; label?: string }) {
  const p = usePlatform();
  const [state, setState] = useState<"idle" | "busy" | "again">("idle");
  const t = useRef(0);
  useEffect(() => () => clearTimeout(t.current), []);

  if (p === "touch" && !small) {
    return (
      <button
        type="button"
        className="btn btn-primary"
        onClick={async () => {
          const url = SITE_URL + "/";
          track("download_click", { location: where, action: "share" });
          try {
            if (navigator.share) await navigator.share({ url, title: "Sift" });
            else {
              await navigator.clipboard.writeText(url);
              window.dispatchEvent(new CustomEvent(EVT, { detail: { where, copied: true } }));
            }
          } catch {}
        }}
      >
        <Icon name="share" width={17} height={17} />
        {hero.share}
      </button>
    );
  }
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
  const p = usePlatform();
  const [after, setAfter] = useState<string | null>(null);
  useEffect(() => {
    const on = (e: Event) => {
      const d = (e as CustomEvent).detail;
      if (d.where !== where) return;
      setAfter(d.copied ? cta.linkCopied : cta.after);
    };
    window.addEventListener(EVT, on);
    return () => window.removeEventListener(EVT, on);
  }, [where]);
  const shown = after ?? (p === "touch" ? hero.captionTouch : p === "other" ? hero.captionOther : text);
  return (
    <p className="caption" aria-live="polite">
      {shown}
    </p>
  );
}
