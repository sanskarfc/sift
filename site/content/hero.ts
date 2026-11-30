import type { Field } from "./samples";

export type FieldRow = {
  f: Field;
  value: string;
  src?: string;
  /** "Inc." dropped, Casing fixed */
  note?: string;
  bars: (1 | 0 | "w")[];
  also?: string;
  /** No box on the page (file date). Revealed after the boxes. */
  nobox?: boolean;
};

export type HeroSample = {
  id: string;
  n: number;
  page: "invoice" | "boarding" | "receipt" | "screenshot" | "memo" | "alone";
  fields: FieldRow[];
  why: string[];
  dest?: string;
  doubt?: string;
  read: string;
};

export const heroSamples: HeroSample[] = [
  {
    id: "invoice",
    n: 1,
    page: "invoice",
    fields: [
      { f: "who", value: "Nimbus Cloud Services", note: "“Inc.” dropped", bars: [1, 1, 1] },
      { f: "what", value: "Invoice", src: "INVOICE", bars: [1, 1, 1] },
      { f: "date", value: "2 Oct 2026", src: "Issued", bars: [1, 1, 1] },
      { f: "amount", value: "$138.80", src: "Total", bars: [1, 1, 0], also: "$0.00 “Amount due”" },
    ],
    why: [
      "The word INVOICE is at the top of the page.",
      "The total is next to “Total”.",
      "“Amount due” is $0.00 because it was paid, so Sift used the total.",
    ],
    read: "Read. Nimbus Cloud Services Invoice, going to Finance.",
  },
  {
    id: "boarding",
    n: 8,
    page: "boarding",
    fields: [
      { f: "who", value: "Indus Airways", note: "Casing fixed", bars: [1, 1, 1] },
      { f: "what", value: "Boarding Pass", src: "BOARDING PASS", bars: [1, 1, 1] },
      { f: "place", value: "BOM-DEL", src: "BOM → DEL", bars: [1, 1, 1] },
      { f: "date", value: "16 Nov 2026", src: "16 NOV 2026", bars: [1, 1, 1] },
    ],
    why: ["The words BOARDING PASS are on the page.", "Two airport codes sit either side of an arrow."],
    read: "Read. Indus Airways Boarding Pass, going to Travel.",
  },
  {
    id: "receipt",
    n: 7,
    page: "receipt",
    fields: [
      { f: "who", value: "Daily Basket", src: "DAILY BASKET", bars: [1, 1, 1] },
      { f: "what", value: "Receipt", note: "inferred", bars: [1, 1, 0], nobox: true },
      { f: "date", value: "9 Nov 2026", src: "09/11/2026", bars: [1, 1, 1] },
      { f: "amount", value: "₹1,486", src: "TOTAL", bars: [1, "w", 0], also: "₹1,284 “Items total”" },
    ],
    why: ["Two lines look like a total.", "Sift picked the larger one, and is waiting for you to confirm."],
    dest: "Inbox",
    doubt: "Two totals",
    read: "Read. Daily Basket Receipt, waiting in your Inbox. Two totals.",
  },
  {
    id: "screenshot",
    n: 11,
    page: "screenshot",
    fields: [
      { f: "what", value: "Flight Status", src: "Flight Status", bars: [1, 1, 1] },
      { f: "date", value: "13 Nov 2026, 09:41", note: "file date", bars: [1, 1, 1], nobox: true },
    ],
    why: ["macOS marked this as a screenshot.", "The largest text on screen is “Flight Status”."],
    read: "Read. Screenshot Flight Status, going to Screenshots.",
  },
  {
    id: "memo",
    n: 15,
    page: "memo",
    fields: [
      { f: "what", value: "Standup Notes", src: "standup notes", bars: [1, 1, 1] },
      { f: "date", value: "5 Nov 2026", note: "file date", bars: [1, 1, 1], nobox: true },
    ],
    why: ["Sift listened on this Mac and used the first thing said."],
    read: "Read. Voice Memo Standup Notes, going to Audio.",
  },
  {
    id: "server",
    n: 17,
    page: "alone",
    fields: [],
    why: ["It sits inside a project, next to other code."],
    read: "server.py. Left alone. Sift never renames or moves code.",
  },
];
