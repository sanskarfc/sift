"use client";

import { useEffect, useRef, useState, type ReactNode } from "react";
import { SITE_URL } from "@/content/links";
import { send } from "@/content/copy";
import { track } from "@/lib/analytics";
import { copyText } from "@/lib/clipboard";
import type { SendMethod } from "@/lib/platform";
import { Icon } from "./Icon";

/** The link carries how it was sent, so the visit on the Mac can be counted (`send_to_mac_arrived`). */
const link = (via: SendMethod, origin = location.origin) => `${origin}/?via=${via}`;
const mailto = (origin?: string) =>
  `mailto:?subject=${encodeURIComponent(send.subject)}&body=${encodeURIComponent(`${send.body}\n${link("email", origin)}\n\n${send.bodyAfter}`)}`;

/** Opens the share sheet (AirDrop, Notes, Reminders, Messages, Mail). Where there is none, copies the link. */
async function shareOrCopy(where: string): Promise<SendMethod | null> {
  if (!navigator.share) {
    await copyText(link("copy"));
    track("send_to_mac", { method: "copy", location: where, outcome: "sent", fallback: true });
    return "copy";
  }
  let outcome = "sent";
  try {
    // The address alone: with a text beside it, AirDrop delivers a note instead of opening the page.
    await navigator.share({ title: "Sift", url: link("share") });
  } catch {
    outcome = "cancelled";
  }
  track("send_to_mac", { method: "share", location: where, outcome });
  return outcome === "sent" ? "share" : null;
}

export function SendNavButton() {
  const [copied, setCopied] = useState(false);
  const t = useRef(0);
  useEffect(() => () => clearTimeout(t.current), []);
  return (
    <button
      type="button"
      className="btn btn-primary btn-sm"
      onClick={async () => {
        if ((await shareOrCopy("nav")) !== "copy") return;
        setCopied(true);
        clearTimeout(t.current);
        t.current = window.setTimeout(() => setCopied(false), 1600);
      }}
    >
      <span aria-live="polite">{copied ? send.navCopied : send.nav}</span>
    </button>
  );
}

export function SendToMac({ where, children }: { where: string; children?: ReactNode }) {
  const [done, setDone] = useState<SendMethod | null>(null);
  const [android, setAndroid] = useState(false);
  useEffect(() => setAndroid(/Android/.test(navigator.userAgent)), []);
  return (
    <div className="send on-touch">
      <button type="button" className="btn btn-primary" onClick={async () => setDone((await shareOrCopy(where)) ?? done)}>
        <Icon name="share" width={17} height={17} style={{ marginTop: -2 }} />
        {send.primary}
      </button>
      <div className="send-alt">
        <button
          type="button"
          className="btn btn-secondary"
          onClick={async () => {
            await copyText(link("copy"));
            track("send_to_mac", { method: "copy", location: where, outcome: "sent" });
            setDone("copy");
          }}
        >
          {send.copy}
        </button>
        <a
          className="btn btn-secondary"
          href={mailto(SITE_URL)}
          onClick={(e) => {
            e.currentTarget.href = mailto();
            track("send_to_mac", { method: "email", location: where, outcome: "opened" });
            setDone("email");
          }}
        >
          {send.email}
        </a>
      </div>
      {children}
      <p className="caption" aria-live="polite">
        {done ? send.done[done] : android ? send.captionAndroid : send.caption}
      </p>
    </div>
  );
}
