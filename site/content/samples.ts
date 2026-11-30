/** The one fixed sample set (spec §4). Every demo reads from here. The three Nimbus invoices total $416.40. */

export type Field = "who" | "what" | "date" | "amount" | "place";
export type Kind =
  | "invoice"
  | "receipt"
  | "bill"
  | "form"
  | "photoReceipt"
  | "boarding"
  | "ticket"
  | "booking"
  | "screenshot"
  | "letter"
  | "photo"
  | "audio"
  | "zip"
  | "code"
  | "doc";
export type Category = "Finance" | "Travel" | "Screenshots" | "Personal" | "Photos" | "Audio";
export type Band = "sure" | "check" | "alone";
export type Token = { t: string; f?: Field };

export type Sample = {
  n: number;
  was: string;
  /** Tokens of the new name, without extension. Empty when left alone. */
  tokens: Token[];
  ext: string;
  folder: Category | null;
  band: Band;
  reason?: string;
  kind: Kind;
  /** Words Sift read that are not in the name: the two-line excerpt shown in search. */
  excerpt?: string;
  related?: string[];
  amount?: { value: number; cur: "$" | "₹" };
};

export const FIELD_LABEL: Record<Field, string> = {
  who: "From",
  what: "What",
  date: "When",
  amount: "How much",
  place: "Where",
};

export const CATEGORIES: Category[] = ["Finance", "Travel", "Screenshots", "Personal", "Photos", "Audio"];

const T = (t: string, f?: Field): Token => (f ? { t, f } : { t });

export const samples: Sample[] = [
  {
    n: 1,
    was: "invoice (3).pdf",
    tokens: [T("Nimbus Cloud Services", "who"), T("Invoice", "what"), T("2026-10-02", "date"), T("$138.80", "amount")],
    ext: ".pdf",
    folder: "Finance",
    band: "sure",
    kind: "invoice",
    excerpt: "…Managed PostgreSQL db.m3 · 744 hrs · $107.88…",
    related: ["cloud", "hosting", "server", "database", "bill", "subscription", "aws", "postgres"],
    amount: { value: 138.8, cur: "$" },
  },
  {
    n: 2,
    was: "download (12).pdf",
    tokens: [T("Nimbus Cloud Services", "who"), T("Invoice", "what"), T("2026-10-16", "date"), T("$138.80", "amount")],
    ext: ".pdf",
    folder: "Finance",
    band: "sure",
    kind: "invoice",
    excerpt: "…Support Developer plan · $29.00 · Compute 4 vCPU…",
    related: ["cloud", "hosting", "server", "database", "bill", "subscription", "postgres"],
    amount: { value: 138.8, cur: "$" },
  },
  {
    n: 3,
    was: "Nimbus_INV_8630.pdf",
    tokens: [T("Nimbus Cloud Services", "who"), T("Invoice", "what"), T("2026-10-30", "date"), T("$138.80", "amount")],
    ext: ".pdf",
    folder: "Finance",
    band: "sure",
    kind: "invoice",
    excerpt: "…Invoice no. NIM-2026-8630 · Paid in full…",
    related: ["cloud", "hosting", "server", "database", "bill", "subscription", "postgres"],
    amount: { value: 138.8, cur: "$" },
  },
  {
    n: 4,
    was: "Your ZipRide receipt (15).pdf",
    tokens: [T("ZipRide", "who"), T("Receipt", "what"), T("2026-11-03", "date"), T("$15.20", "amount")],
    ext: ".pdf",
    folder: "Finance",
    band: "sure",
    kind: "receipt",
    excerpt: "…Trip from Market St to SFO · 14.2 mi · 27 min…",
    related: ["taxi", "cab", "ride", "uber", "commute", "transport", "car"],
    amount: { value: 15.2, cur: "$" },
  },
  {
    n: 5,
    was: "document.pdf",
    tokens: [T("Brightwave Energy", "who"), T("Bill", "what"), T("2026-11-04", "date"), T("₹2,304", "amount")],
    ext: ".pdf",
    folder: "Finance",
    band: "sure",
    kind: "bill",
    excerpt: "…ELECTRICITY BILL · 412 units · Total amount payable ₹2,304.00…",
    related: ["electricity", "power", "utility", "utilities", "light", "meter", "home"],
    amount: { value: 2304, cur: "₹" },
  },
  {
    n: 6,
    was: "Scan 4.pdf",
    tokens: [T("Form 1040", "what"), T("2025", "date")],
    ext: ".pdf",
    folder: "Finance",
    band: "sure",
    kind: "form",
    excerpt: "…U.S. Individual Income Tax Return · Filing status…",
    related: ["tax", "taxes", "irs", "return", "income", "government"],
  },
  {
    n: 7,
    was: "IMG_4100.JPG",
    tokens: [T("Daily Basket", "who"), T("Receipt", "what"), T("2026-11-09", "date"), T("₹1,486", "amount")],
    ext: ".JPG",
    folder: "Finance",
    band: "check",
    reason: "Two totals",
    kind: "photoReceipt",
    excerpt: "…Items total ₹1,284.00 · Delivery ₹140.00 · GST ₹62.00…",
    related: ["groceries", "grocery", "supermarket", "food", "shopping", "vegetables", "store"],
    amount: { value: 1486, cur: "₹" },
  },
  {
    n: 8,
    was: "IMG_5019.PNG",
    tokens: [T("Indus Airways", "who"), T("Boarding Pass", "what"), T("BOM-DEL", "place"), T("2026-11-16", "date")],
    ext: ".PNG",
    folder: "Travel",
    band: "sure",
    kind: "boarding",
    excerpt: "…IA 204 · Gate 14 · Seat 12A · MEHTA/ROHAN…",
    related: ["flight", "plane", "airport", "airline", "trip", "travel", "mumbai", "delhi"],
  },
  {
    n: 9,
    was: "IMG_0412.png",
    tokens: [T("Indus Airways", "who"), T("Ticket", "what"), T("Delhi to Tokyo", "place"), T("2026-11-16", "date")],
    ext: ".png",
    folder: "Travel",
    band: "sure",
    kind: "ticket",
    excerpt: "…Flight IA 806 · Delhi DEL to Tokyo NRT · Departs 21:40…",
    related: ["plane", "airline", "japan", "trip", "travel", "airport"],
  },
  {
    n: 10,
    was: "booking-confirmation.pdf",
    tokens: [T("Hotel Kanra", "who"), T("Booking", "what"), T("Kyoto", "place"), T("2026-11-18", "date")],
    ext: ".pdf",
    folder: "Travel",
    band: "sure",
    kind: "booking",
    excerpt: "…Check-in 18 Nov · 3 nights · Superior King…",
    related: ["hotel", "japan", "tokyo", "stay", "trip", "travel", "room", "reservation"],
  },
  {
    n: 11,
    was: "Screenshot 2026-11-13 at 09.41.22.png",
    tokens: [T("Screenshot"), T("Flight Status", "what"), T("2026-11-13 09.41", "date")],
    ext: ".png",
    folder: "Screenshots",
    band: "sure",
    kind: "screenshot",
    excerpt: "…IA 204 · Mumbai to Delhi · On time…",
    related: ["flight", "airline", "delay", "travel", "phone", "trip"],
  },
  {
    n: 12,
    was: "Screenshot 2026-11-01 at 14.32.07.png",
    tokens: [T("Screenshot"), T("Figma Checkout Flow", "what"), T("2026-11-01 14.32", "date")],
    ext: ".png",
    folder: "Screenshots",
    band: "sure",
    kind: "screenshot",
    excerpt: "…Cart · Shipping · Payment · Place order…",
    related: ["design", "mockup", "ui", "app", "work", "prototype"],
  },
  {
    n: 13,
    was: "untitled.txt",
    tokens: [T("Lumen Studio", "who"), T("Offer Letter", "what"), T("2027-01-05", "date")],
    ext: ".txt",
    folder: "Personal",
    band: "sure",
    kind: "letter",
    excerpt: "…We are delighted to offer you the role of Product Designer…",
    related: ["job", "offer", "work", "career", "contract", "hiring", "salary"],
  },
  {
    n: 14,
    was: "IMG_4471.HEIC",
    tokens: [T("Beach Sunset", "what"), T("Goa", "place"), T("2026-01-04", "date")],
    ext: ".HEIC",
    folder: "Photos",
    band: "sure",
    kind: "photo",
    excerpt: "…beach · sunset · sea · sky · Goa, India…",
    related: ["holiday", "vacation", "sea", "ocean", "evening", "india", "trip"],
  },
  {
    n: 15,
    was: "New Recording 14.m4a",
    tokens: [T("Voice Memo"), T("Standup Notes", "what"), T("2026-11-05", "date")],
    ext: ".m4a",
    folder: "Audio",
    band: "sure",
    kind: "audio",
    excerpt: "…standup notes for Thursday. Search index is done…",
    related: ["standup", "meeting", "said", "say", "notes", "recording", "voice", "work"],
  },
  { n: 16, was: "brand-assets-v3.zip", tokens: [], ext: "", folder: null, band: "alone", reason: "Already named", kind: "zip" },
  { n: 17, was: "server.py", tokens: [], ext: "", folder: null, band: "alone", reason: "Inside a project", kind: "code" },
];

export const byN = (n: number) => samples.find((s) => s.n === n)!;
export const nameText = (s: Sample) => (s.tokens.length ? s.tokens.map((t) => t.t).join(" ") + s.ext : s.was);
export const baseName = (s: Sample) => s.tokens.map((t) => t.t).join(" ");

const MONTHS = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"];

export function spokenDate(iso: string) {
  const m = iso.match(/^(\d{4})-(\d{2})-(\d{2})/);
  if (!m) return iso;
  return `${Number(m[3])} ${MONTHS[Number(m[2]) - 1]} ${m[1]}`;
}

export function spokenAmount(a: string) {
  const cur = a[0];
  const [whole, cents] = a.slice(1).split(".");
  const unit = cur === "$" ? "dollars" : "rupees";
  return cents && cents !== "00" ? `${whole} ${unit} ${String(Number(cents))}` : `${whole} ${unit}`;
}

export function spokenWas(was: string) {
  return was.replace(/[()]/g, "").replace(/\.([A-Za-z0-9]+)$/, " dot $1").replace(/_/g, " ").toLowerCase();
}

/** One accessible string per name (spec §10). */
export function spoken(s: Sample, dest?: string) {
  if (!s.tokens.length) return `${s.was}. Left alone. ${s.reason ?? ""}`.trim();
  const parts: string[] = [];
  let head = "";
  for (const t of s.tokens) {
    if (t.f === "date") parts.push(spokenDate(t.t));
    else if (t.f === "amount") parts.push(spokenAmount(t.t));
    else head += (head ? " " : "") + t.t;
  }
  const name = [head, ...parts].join(", ");
  return `${name}. Was ${spokenWas(s.was)}. Going to ${dest ?? s.folder}.`;
}

export const monthOf = (s: Sample) => {
  const d = s.tokens.find((t) => t.f === "date")?.t ?? "";
  const m = d.match(/^(\d{4})-(\d{2})/);
  return m ? { month: MONTHS[Number(m[2]) - 1], year: m[1] } : null;
};

export function fmtAmount(value: number, cur: "$" | "₹") {
  if (cur === "$") return "$" + value.toLocaleString("en-US", { minimumFractionDigits: 2, maximumFractionDigits: 2 });
  return "₹" + Math.round(value).toLocaleString("en-IN");
}
