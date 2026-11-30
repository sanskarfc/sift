export const faqs: { q: string; a: string }[] = [
  { q: "Is it really free?", a: "Yes. Sift is open source under the MIT license. There is no paid tier, no trial and no account." },
  {
    q: "Do my files leave my Mac?",
    a: "No. Sift reads files with Apple's on-device frameworks, and the optional model runs on your Mac too. Search, Ask and summaries work from an index kept on your Mac. The only thing Sift ever fetches is that model, and only if you ask for it.",
  },
  {
    q: "Can I ask it questions?",
    a: "Yes. Ask how much you spent somewhere, when a bill is due, or what a document says. Totals are added up from rows you can see, quotes are word for word, and every answer points to the file, page and line it came from. If your files do not say, Sift tells you it could not find it.",
  },
  {
    q: "What does Sift remember about my files?",
    a: "The text of files it has read, in one search index on your Mac. In Settings → Privacy you can see what is in it, forget a folder, exclude a folder for good, or erase everything. Your files are never touched by any of that.",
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
    a: "PDFs, scans, photos of paper, screenshots, photos, text files, Word, Excel and PowerPoint, Pages, Numbers and Keynote, ebooks, voice memos and recordings. Documents in English, Spanish, German, French and Japanese, and digital documents in Hindi and Marathi. Archives and installers are sorted but not renamed.",
  },
  {
    q: "Where do my files go?",
    a: "Into folders beside where they were, like Downloads/Finance. Sift has no library of its own and nothing is copied, so your files stay ordinary files in Finder.",
  },
  {
    q: "Can my agent use it?",
    a: "Yes. Run sift mcp for Claude Code, Codex, Cursor or Claude Desktop, or use the command line with --json. Agents get a plan to review before anything moves, and one switch in Settings keeps them out of what Sift has read.",
  },
  {
    q: "Does it sort when the app is closed?",
    a: "If you turn on background sorting. New files in the folders you chose are then read, named and filed even after you quit Sift, and each sort is in History with Undo.",
  },
  {
    q: "Does Cleanup delete anything?",
    a: "No. Cleanup only lists what it found. What you choose goes to the macOS Trash, or into a Cleanup folder beside the files, as one batch you can undo.",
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
