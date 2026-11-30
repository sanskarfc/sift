import { samples, monthOf, fmtAmount, type Sample } from "@/content/samples";

/** The search demo's engine (spec §5.5): keyword hits first, then files related by meaning. */

const STOP = new Set(["to", "the", "my", "a", "did", "i", "what", "in", "at", "from", "over"]);
const KINDS: Record<string, string> = {
  invoice: "Invoice",
  receipt: "Receipt",
  bill: "Bill",
  ticket: "Ticket",
  booking: "Booking",
  letter: "Offer Letter",
  screenshot: "Screenshot",
};
const MONTHS = ["january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december"];
const CATS = ["finance", "travel", "screenshots", "personal", "photos", "audio"];

export const named = samples.filter((s) => s.tokens.length);

const words = (s: string) => s.toLowerCase().split(/[^a-z0-9₹$.,-]+/).filter(Boolean);
const searchWords = new Map<number, string[]>(
  named.map((s) => {
    const m = monthOf(s);
    const text = [s.tokens.map((t) => t.t).join(" "), s.excerpt, s.kind, s.folder, m ? `${m.month} ${m.year}` : ""].join(" ");
    return [s.n, words(text)];
  }),
);
const relatedWords = new Map<number, string[]>(named.map((s) => [s.n, s.related ?? []]));

const stem = (t: string) => (t.length > 3 && t.endsWith("s") ? t.slice(0, -1) : t);
const hit = (t: string, list: string[]) => list.some((w) => w.startsWith(t) || w.startsWith(stem(t)));

export type Chip = { label: string; word: string };
export type Result = {
  tokens: string[];
  chips: Chip[];
  keyword: Sample[];
  related: Sample[];
  summary: string;
  count: number;
  total: string | null;
};

export function tokenize(q: string) {
  return q
    .toLowerCase()
    .split(/\s+/)
    .map((w) => w.replace(/[^a-z0-9-]/g, ""))
    .filter((w) => w && !STOP.has(w));
}

function chipFor(word: string): string | null {
  const st = stem(word);
  for (const s of named) {
    const who = s.tokens.find((t) => t.f === "who")?.t;
    if (who && who.toLowerCase().split(" ").some((w) => w === word)) return `From: ${who}`;
  }
  if (KINDS[st]) return KINDS[st];
  const mi = MONTHS.indexOf(word);
  if (mi >= 0) return `${MONTHS[mi][0].toUpperCase()}${MONTHS[mi].slice(1, 3)} 2026`;
  const ci = CATS.indexOf(word);
  if (ci >= 0) return word[0].toUpperCase() + word.slice(1);
  return null;
}

export function run(q: string): Result {
  const tokens = tokenize(q);
  const chips: Chip[] = [];
  for (const w of q.toLowerCase().split(/\s+/)) {
    const clean = w.replace(/[^a-z0-9-]/g, "");
    if (!clean || STOP.has(clean)) continue;
    const label = chipFor(clean);
    if (label) chips.push({ label, word: w });
  }
  const keyword: Sample[] = [];
  const related: Sample[] = [];
  if (tokens.length) {
    for (const s of named) {
      const sw = searchWords.get(s.n)!;
      const rw = relatedWords.get(s.n)!;
      const inText = tokens.map((t) => hit(t, sw));
      const inRel = tokens.map((t) => hit(t, rw));
      if (inText.some(Boolean) && tokens.every((_, i) => inText[i] || inRel[i])) keyword.push(s);
      else if (inRel.some(Boolean)) related.push(s);
    }
  }
  const primary = keyword.length ? keyword : related;
  const count = primary.length;
  let total: string | null = null;
  if (count && primary.every((s) => s.amount) && new Set(primary.map((s) => s.amount!.cur)).size === 1) {
    const sum = primary.reduce((a, s) => a + s.amount!.value, 0);
    total = fmtAmount(Math.round(sum * 100) / 100, primary[0].amount!.cur);
  }
  const summary = `${count} ${count === 1 ? "file" : "files"}`;
  return { tokens, chips, keyword, related, summary, count, total };
}

/** Removes one word from the query (used when a chip is removed). */
export function without(q: string, word: string) {
  const parts = q.split(/\s+/);
  const i = parts.findIndex((p) => p.toLowerCase() === word);
  if (i >= 0) parts.splice(i, 1);
  return parts.join(" ").replace(/\s+/g, " ").trim();
}

/** "416 dollars 40" for the live region. */
export function spokenTotal(total: string) {
  const cur = total[0] === "$" ? "dollars" : "rupees";
  const [w, c] = total.slice(1).split(".");
  return c && c !== "00" ? `${w} ${cur} ${Number(c)}` : `${w} ${cur}`;
}
