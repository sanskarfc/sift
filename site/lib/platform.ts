"use client";
import { useEffect, useState } from "react";

export type Platform = "mac" | "touch" | "other";

/** Detected after hydration; the server default is the Mac layout (spec §5.1). */
export function usePlatform(): Platform {
  const [p, setP] = useState<Platform>("mac");
  useEffect(() => {
    const ua = navigator.userAgent;
    const touch = matchMedia("(pointer: coarse)").matches && (navigator.maxTouchPoints ?? 0) > 0;
    if (touch) setP("touch");
    else if (!/Mac/i.test(ua)) setP("other");
  }, []);
  return p;
}
