/** Every sentence on the page, verbatim from site/DESIGN.md. Do not paraphrase in components. */

export const meta = {
  title: "Sift — Every file, named for what it is",
  pitch:
    "Sift reads your downloads, screenshots, scans and voice memos on your Mac, names each one by what's inside, and files it away. Free and open source.",
};

export const nav = {
  links: [
    { href: "#sort", label: "How it works" },
    { href: "#agents", label: "Agents" },
    { href: "#compare", label: "Compare" },
    { href: "#faq", label: "FAQ" },
  ],
  download: "Download",
  star: "Star",
};

export const hero = {
  eyebrow: "FREE AND OPEN SOURCE · MACOS 14 OR LATER",
  h1: "Every file, named for what it is.",
  lede: "Sift reads your downloads, screenshots, scans and voice memos, names each one by what's inside, and files it in a folder beside where it landed. All of it happens on your Mac.",
  primary: "Download for Mac",
  secondary: "Star on GitHub",
  caption: "Free. MIT license. No account.",
  captionTouch: "Sift is a Mac app. Free and open source.",
  captionOther: "Sift needs a Mac with macOS 14 or later.",
  share: "Send this to your Mac",
  pile: "DOWNLOADS",
  pick: "Pick a file.",
  hint: "Hover a word to see where it came from.",
  hintTouch: "Tap a word to see where it came from.",
  why: "WHY",
  alsoSeen: "also seen:",
};

export const cta = {
  downloading: "Downloading…",
  again: "Download again",
  after: "Open the disk image and drag Sift to Applications.",
  requirements: "macOS 14 or later · Apple silicon and Intel · Free and open source",
  otherWays: "Other ways to install",
  firstLaunch: "First launch: right-click Sift → Open (it isn't notarized by Apple yet).",
  copied: "Copied",
  linkCopied: "Link copied",
};

export const sort = {
  eyebrow: "SORT",
  h2: "A messy folder, filed in one press.",
  lede: "Sift shows every new name and where each file will go. Nothing moves until you press Sort. Undo puts every file back, under its old name.",
  folder: "Downloads",
  nothingMoved: "Nothing has moved yet.",
  resultLine: "files named and sorted",
  resultAside: "2 left alone · 1 waiting in your Inbox",
  undo: "Undo",
  showFolders: "Show the folders",
  back: "Back",
  putBack: "Put back. Every name, every folder.",
  leftAlone: "LEFT ALONE",
};

export const sure = {
  eyebrow: "SURE OR SILENT",
  h2: "When it is not sure, it says so.",
  lede: "A file Sift doubts waits in your Inbox with the reason. Files you named yourself, code, and anything inside a git repository are left alone.",
  inbox: "INBOX",
  leftAlone: "LEFT ALONE",
  typeElse: "Type something else…",
  remove: "Remove",
  leaveAlone: "Leave Alone",
  fileIt: "File It",
  emptyTitle: "Nothing needs you.",
  emptyBody: "Files Sift is unsure about will wait here.",
  startOver: "Start over",
  footer: "Sift acts only when it is confident. Below that, it does nothing.",
  alone: [
    { name: "server.py", reason: "Inside a project", kind: "code" },
    { name: "brand-assets-v3.zip", reason: "Already named", kind: "zip" },
    { name: "Q3 Roadmap Draft.docx", reason: "Already named", kind: "doc" },
    { name: "report.pdf.crdownload", reason: "Still downloading", kind: "invoice" },
    { name: "IMG_0098.JPG", reason: "Could not read", kind: "photo" },
  ] as const,
};

export const auto = {
  eyebrow: "AUTO-SORT",
  h2: "New files sort themselves. Quietly.",
  lede: "Turn on Auto-sort and each new file is read, named and filed a moment after it lands. A note at the top of your screen tells you, with Undo.",
  send: "Send a file to Downloads",
  sendAgain: "Send another",
  watch: "Watch the top of this page.",
  on: "Auto-sort on",
  downloading: "Downloading…",
  waiting: "Waiting for the download to finish",
  putBack: "Put back",
};

export const search = {
  eyebrow: "SEARCH",
  h2: "Find it by what it is.",
  lede: "Search by meaning or by words, across everything Sift has read. Amounts add themselves up.",
  placeholder: "Search by what it is",
  presets: ["nimbus invoices october", "flight to tokyo", "groceries", "what did I say at standup"],
  try: "Try",
  recent: "Recent",
  related: "Related",
  captionPre: "From any app, press",
};

export const appShots = {
  eyebrow: "THE APP",
  h2: "Part of your Mac, not another place to check.",
  lede: "Everything above is the real behaviour. These are the real windows.",
  also: "Also: your own naming template, ten categories, nested folders, full keyboard control, VoiceOver.",
  tiles: {
    S2: {
      title: "Right-click in Finder.",
      caption: "Rename with Sift and Sort with Sift act at once when Sift is sure. Otherwise a small panel asks first.",
    },
    S4: { title: "Rules read like sentences.", caption: "Correct the same thing three times and Sift offers to remember it." },
    S5: {
      title: "Copies, found by what's inside.",
      caption: "Identical files and re-exports. Extras go to the Trash as one batch you can undo.",
    },
    S7: {
      title: "Photos and voice memos too.",
      caption: "Photos are named by scene and place. Voice memos by what was said. Both on this Mac.",
    },
    S6: { title: "Undo, forever.", caption: "Per file or per batch, with Redo. Sift finds a file even if you moved it since." },
  },
};

export const agents = {
  eyebrow: "AGENTS",
  h2: "Your agent can use it too.",
  lede: "Everything Sift does is an MCP tool and a JSON command line. An agent gets a plan to review before anything moves, and whatever it does shows up in your History, where you can undo it.",
  tabs: ["Claude Code", "Command line", "Connect"],
  run: "Run",
  runAgain: "Run again",
  runLabel: "Play the terminal demo",
  facts: [
    {
      n: "14",
      title: "MCP tools.",
      body: "Scan, apply, sort, undo, redo, history, search, why, read, inbox, duplicates, trash, rules, status.",
    },
    {
      n: "0",
      title: "Files moved blindly.",
      body: "Scan returns a plan. Nothing moves until apply, and files that changed since the scan are skipped.",
    },
    { n: "1", title: "History.", body: "The app, the command line and your agent share it. Anything one does, another can undo." },
  ],
  links: { guide: "Agent guide", llms: "llms.txt", skill: "Sift skill" },
};

export const privacy = {
  eyebrow: "ON THIS MAC",
  h2: "Nothing leaves your Mac. Read the code.",
  lede: "No account, no cloud, no tracking. Sift is open source, so none of this has to be taken on trust.",
  claims: [
    {
      title: "Read with Apple's frameworks.",
      body: "Vision, PDFKit, NaturalLanguage and on-device speech. Nothing to install.",
      file: "Sources/SiftCore/Extraction.swift",
    },
    {
      title: "Models stay on this Mac.",
      body: "The optional Sift Model answers on 127.0.0.1, an address that only this Mac can reach.",
      file: "Sources/SiftCore/LocalEngine.swift",
    },
    {
      title: "Never deletes.",
      body: "Extra copies go to the macOS Trash, as one batch you can undo.",
      file: "Sources/SiftCore/Library.swift",
    },
    {
      title: "Online for one thing.",
      body: "Fetching the optional Sift Model (1.1 GB) and the runtime it needs, and only if you ask for it.",
      file: "Sources/SiftCore/LocalEngine.swift",
    },
  ],
  engines: [
    { name: "Built in", tag: "Always available", body: ["Reads text and layout with Apple Vision. Instant."], mark: "on" },
    { name: "Apple Intelligence", tag: "On macOS 26", body: ["Uses the model already on your Mac for harder documents."], mark: "off" },
    {
      name: "Sift Model",
      tag: "1.1 GB, once",
      body: ["Better names for messy scans, letters and long documents.", "Runs entirely on this Mac."],
      mark: "off",
    },
    {
      name: "Kev second opinion",
      tag: "Optional",
      body: ["Already run a Kev decision model on this Mac? Sift can ask it to double-check which folder a file belongs in."],
      mark: "plus",
    },
  ] as const,
  enginesFoot: "Whichever engine you choose, your files never leave this Mac.",
  site: "This website uses PostHog for anonymous usage analytics. No cookies.",
};

export const compare = {
  eyebrow: "COMPARE",
  h2: "The open alternative.",
  lede: "Sift beside the paid file organizers for the Mac.",
  paid: "Paid file organizers",
  paidShort: "Paid",
  sift: "Sift",
  captionPre: "Based on the paid Mac file organizers we tried in November 2026. If something has changed,",
  captionLink: "tell us",
};

export const free = {
  big: "$0",
  h2: "Free. Not a trial.",
  body: "No license key, no account, no limit on files. The source is on GitHub under the MIT license.",
  needs: "Needs macOS 14 or later.",
};

export const faq = { eyebrow: "QUESTIONS", h2: "Fair questions." };

export const footer = {
  links: ["GitHub", "Releases", "Agent guide", "llms.txt", "Design spec", "License"],
  credit: "Place names from GeoNames (CC BY 4.0).",
  theme: "Theme:",
  themes: ["System", "Light", "Dark"],
  noTracking: "This website uses PostHog for anonymous usage analytics. No cookies.",
};

export const skip = "Skip to content";
