/**
 * The Ask demo's three answers (spec §5.5b). The files are the fixed sample set of §4: the three Nimbus
 * invoices total $416.40, and the Brightwave bill's lines are the ones `sift samples` writes. The due-date and
 * not-found wording follow real `sift ask` output (0.2.0, SIFT_DATA_DIR sandboxed, 2026-11-30).
 */
export type AskSource = { name: string; page: string; quote: string; lines: string[]; cited: number };
export type AskRow = { date: string; who: string; what: string; amount: string };
export type AskAnswer = {
  q: string;
  route: "computed" | "found" | "none";
  big?: string;
  text?: string;
  rows?: AskRow[];
  total?: string;
  sources: AskSource[];
};

const nimbus = (date: string, line: string): AskSource => ({
  name: `Nimbus Cloud Services Invoice ${date} $138.80.pdf`,
  page: "Page 1",
  quote: "Total $138.80",
  lines: ["INVOICE", line, "Total $138.80", "Amount due $0.00"],
  cited: 2,
});

export const answers: AskAnswer[] = [
  {
    q: "How much did I pay Nimbus in October?",
    route: "computed",
    big: "$416.40",
    text: "Three files from Nimbus Cloud Services dated October 2026.",
    rows: ["2026-10-02", "2026-10-16", "2026-10-30"].map((date) => ({ date, who: "Nimbus Cloud Services", what: "Invoice", amount: "$138.80" })),
    total: "$416.40",
    sources: [
      nimbus("2026-10-02", "Managed PostgreSQL db.m3 · 744 hrs · $107.88"),
      nimbus("2026-10-16", "Support Developer plan · $29.00"),
      nimbus("2026-10-30", "Compute 4 vCPU · 744 hrs · $107.88"),
    ],
  },
  {
    q: "When is the electricity bill due?",
    route: "found",
    big: "18 Nov 2026",
    text: "Brightwave Energy bill, ₹2,304.",
    sources: [
      {
        name: "Brightwave Energy Bill 2026-11-04 ₹2,304.pdf",
        page: "Page 1",
        quote: "Pay before 18 Nov 2026 to avoid late fee.",
        lines: ["Billing period: 01 Oct 2026 – 31 Oct 2026", "Bill date: 04 Nov 2026", "Total amount payable ₹2,304.00", "Pay before 18 Nov 2026 to avoid late fee."],
        cited: 3,
      },
    ],
  },
  { q: "What is my passport number?", route: "none", sources: [] },
];
