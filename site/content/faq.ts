export const faqs: { q: string; a: string }[] = [
  { q: "Is it really free?", a: "Yes. Sift is open source under the MIT license. There is no paid tier, no trial and no account." },
  {
    q: "Do my files leave my Mac?",
    a: "No. Sift reads files with Apple's on-device frameworks, and the optional model runs on your Mac too. The only thing Sift ever fetches is that model, and only if you ask for it.",
  },
  {
    q: "What if it names something wrong?",
    a: "Click the word that is wrong and pick another value Sift read on the page, or type your own. Undo puts any file, or any whole batch, back where it was under its old name. Undo never expires.",
  },
  {
    q: "Will it rename files I already named?",
    a: "No. If a name looks like a person chose it, Sift keeps it. It also never touches code, app bundles, or anything inside a git repository.",
  },
  {
    q: "What can it read?",
    a: "PDFs, scans, photos of paper, screenshots, photos, text and office documents, ebooks, voice memos and recordings. Archives and installers are sorted but not renamed.",
  },
  {
    q: "Where do my files go?",
    a: "Into folders beside where they were, like Downloads/Finance. Sift has no library of its own and nothing is copied, so your files stay ordinary files in Finder.",
  },
  {
    q: "Can my agent use it?",
    a: "Yes. Run sift mcp for Claude Code, Codex, Cursor or Claude Desktop, or use the command line with --json. Agents get a plan to review before anything moves.",
  },
  {
    q: "Why does macOS warn me?",
    a: "Sift is open source and not yet notarized by Apple, so the first time you open it macOS asks if you are sure. If it does, open System Settings → Privacy & Security and click Open Anyway next to Sift. You only do this once. The source is on GitHub if you want to read or build it yourself.",
  },
  {
    q: "What does it need?",
    a: "A Mac with macOS 14 or later. Apple Intelligence is used when your Mac has it, and is not required.",
  },
];
