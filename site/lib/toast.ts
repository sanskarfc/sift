import type { Kind } from "@/content/samples";

/** A tiny event bus so the Auto-sort demo and the terminal can fire the one global toast (spec §13). */
export type ToastMsg = {
  line1: string;
  line2: string;
  button: string;
  thumb: Kind;
  /** Read by the live region. */
  announce: string;
  /** Return lines to show after the action (Undo), or nothing to close at once. */
  onAction?: () => { line1: string; line2: string; announce: string } | void | null;
  onClose?: () => void;
};

type L = (m: ToastMsg | null) => void;
const ls = new Set<L>();

export const toast = {
  show(m: ToastMsg) {
    ls.forEach((l) => l(m));
  },
  hide() {
    ls.forEach((l) => l(null));
  },
  on(l: L) {
    ls.add(l);
    return () => {
      ls.delete(l);
    };
  },
};
export const REVIEW_EVT = "sift:review";
