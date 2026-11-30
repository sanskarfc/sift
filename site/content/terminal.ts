/**
 * The agent transcript. Plan id, batch id and counts are real output from the bundled sift-cli
 * (sift_scan / sift_apply / sift_undo over MCP against `sift samples`, SIFT_DATA_DIR sandboxed, 2026-11-30).
 * Real result: 8 files, 7 sure, 1 check (untitled.txt, confidence 0.82, no doubt string), 0 left alone;
 * apply moved 7 (Finance 3 · Travel 2 · Screenshots 1 · Installers 1), skipped 0; undo problems [].
 */
export type TLine = { k: "user" | "tool" | "res" | "say" | "dbt" | "blank"; t: string };

export const PLAN_ID = "F4D16B59-1F22-432E-9D74-E4F57FD93AF3";
export const BATCH_ID = "E7415F2A-148B-421F-9513-8FC2F683B82D";

export const script: TLine[] = [
  { k: "user", t: "tidy up ~/Desktop/samples" },
  { k: "blank", t: "" },
  { k: "tool", t: 'sift_scan(paths: ["~/Desktop/samples"])' },
  { k: "res", t: "  ⎿ 8 files · 7 sure · 1 check · 0 left alone. Nothing has changed yet." },
  { k: "blank", t: "" },
  { k: "say", t: "Seven files are ready to file. One needs you:" },
  { k: "res", t: "    untitled.txt → Lumen Studio Offer Letter 2027-01-05.txt" },
  { k: "dbt", t: "    Doubt: Sift is only 82% sure of this one." },
  { k: "blank", t: "" },
  { k: "user", t: "leave that one" },
  { k: "blank", t: "" },
  { k: "tool", t: `sift_apply(plan_id: "${PLAN_ID}", changes: [{path: "untitled.txt", include: false}])` },
  { k: "res", t: `  ⎿ batch ${BATCH_ID.slice(0, 8)} · moved 7 · skipped 0` },
  { k: "blank", t: "" },
  { k: "say", t: 'Done. Seven files named and filed. Say "undo" and I will put them back.' },
];

/** Index of the line whose arrival fires the page's toast. */
export const TOAST_AT = 12;

export const undoLines: TLine[] = [
  { k: "blank", t: "" },
  { k: "tool", t: "sift_undo()" },
  { k: "res", t: "  ⎿ Put back 7 files." },
];

export const agentToast = {
  line1: "An agent sorted 7 files",
  line2: "Finance 3 · Travel 2 · Screenshots 1 · Installers 1",
};

export const commands: { cmd: string; note?: string; out?: boolean }[] = [
  { cmd: "sift scan ~/Downloads --json > plan.json", note: "# a plan to review. Nothing changes." },
  { cmd: "sift apply plan.json --yes --json", note: "# one batch" },
  { cmd: '{"batch": {"id": …}, "moved": 14, "skipped": []}', out: true },
  { cmd: "sift undo --json", note: "# puts the batch back" },
  { cmd: 'sift ask "when is the electricity bill due"', note: "# an answer, with the line it read" },
  { cmd: "sift cleanup ~/Downloads", note: "# clutter found. Nothing changes." },
  { cmd: 'sift search "electricity bill" --json' },
];

export const connect: { who: string; lines: string[] }[] = [
  { who: "Claude Code", lines: ["claude mcp add sift -- sift mcp"] },
  { who: "Codex", lines: ["[mcp_servers.sift]", 'command = "sift"', 'args = ["mcp"]'] },
  { who: "Cursor", lines: ['{"mcpServers": {"sift": {"command": "sift", "args": ["mcp"]}}}'] },
  { who: "Claude Desktop", lines: ['{"mcpServers": {"sift": {"command": "/usr/local/bin/sift", "args": ["mcp"]}}}'] },
];
