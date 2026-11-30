"use client";

import { useRef, useState } from "react";
import { cta } from "@/content/copy";
import { Icon } from "./Icon";
import { track } from "@/lib/analytics";
import { copyText } from "@/lib/clipboard";

export function CopyButton({ text, label, id }: { text: string; label: string; id?: string }) {
  const [done, setDone] = useState(false);
  const t = useRef(0);
  return (
    <>
      <button
        type="button"
        className="icon-btn"
        aria-label={label}
        onClick={async () => {
          track("copy_command", { snippet: id ?? text.slice(0, 60) });
          await copyText(text);
          setDone(true);
          clearTimeout(t.current);
          t.current = window.setTimeout(() => setDone(false), 1600);
        }}
      >
        <Icon name={done ? "check" : "copy"} width={15} height={15} />
      </button>
      <span className="sr-only" aria-live="polite">
        {done ? cta.copied : ""}
      </span>
    </>
  );
}
