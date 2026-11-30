/** Every sentence on the page, verbatim from site/DESIGN.md. Do not paraphrase in components. */

export const meta = {
  title: "Sift — Every file, named for what it is",
  pitch:
    "Sift reads your downloads, screenshots, scans and voice memos on your Mac, names each one by what's inside, files it away, and answers questions about them. Free and open source.",
};

export const nav = {
  links: [
    { href: "#sort", label: "How it works" },
    { href: "#ask", label: "Ask" },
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
  captionOther: "Sift needs a Mac with macOS 14 or later.",
  eyebrowTouch: "FREE AND OPEN SOURCE · FOR MAC",
  ledeTouch: "Sift is a Mac app. It reads your downloads, screenshots and scans, names each one by what's inside, and files it away. Try it here, then send it to your Mac.",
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
  copied: "Copied",
};

/** Phones and tablets (spec §6.1): the primary action is getting this page onto the visitor's Mac. */
export const send = {
  primary: "Send to my Mac",
  nav: "Send to Mac",
  copy: "Copy link",
  email: "Email myself",
  caption: "AirDrop this page to your Mac, or save it to Notes or Reminders.",
  captionAndroid: "Send yourself this page, then open it on your Mac.",
  done: {
    share: "Sent. Open it on your Mac and Sift is one click away.",
    copy: "Link copied. Paste it somewhere your Mac will see it.",
    email: "Address it to yourself and press send.",
  },
  navCopied: "Link copied",
  arrived: "Here from your phone. Sift is one click away.",
  subject: "Sift, to open on my Mac",
  body: "Open this on your Mac:",
  bodyAfter: "Sift names each file by what's inside and files it away. Free and open source.",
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
  lede: "Search by words, by meaning, or by what a photo shows, across every file Sift has read, sorted or not. Amounts add themselves up.",
  placeholder: "Search by what it is",
  presets: ["nimbus invoices october", "flight to tokyo", "groceries", "what did I say at standup"],
  try: "Try",
  recent: "Recent",
  related: "Related",
  captionPre: "One bar for files, commands and questions.",
  captionIn: "in Sift,",
  captionOut: "from any app.",
};

export const ask = {
  eyebrow: "ASK",
  h2: "Ask your files. Check the answer.",
  lede: "Ask in plain words. Sift adds up the amounts or quotes the line, and every answer points to the exact line it came from. When your files do not say, Sift tells you so.",
  field: "Ask about your files",
  try: "Try",
  source: "WHERE THIS CAME FROM",
  cited: "CITED",
  rows: "ROWS",
  cols: ["Date", "From", "What", "Amount"],
  total: "Total",
  routes: {
    computed: { chip: "Computed", caption: "Added up by Sift from the rows below." },
    found: { chip: "Computed", caption: "Read from the line on the right." },
    none: { chip: "Not found", caption: "" },
  },
  noneTitle: "Sift could not find that in your files.",
  noneBody: "Sift only answers from files it has read. Try other words, or read more folders.",
  noneSource: "No sources, no guess.",
  foot: "Longer answers can be written by Apple Intelligence or the Sift Model, on this Mac, and are checked against the passages they came from. If a number, date or name is not in your files, you get the passages instead.",
};

export const clean = {
  eyebrow: "CLEAN UP",
  h2: "Clutter found. Nothing thrown away.",
  lede: "Cleanup finds installers you have already installed, old screenshots, files not opened in months, the largest files, and near-identical photos. You choose what goes, to the Trash or into a Cleanup folder to hold. One Undo brings it all back.",
  cleanup: {
    label: "CLEANUP",
    finders: ["Installers", "Screenshots", "Not opened", "Largest", "Similar photos"],
    set: "3 shots",
    best: "Best shot",
    keep: "Keep",
    shots: [
      { name: "IMG_4471.jpg", reason: "Sharpest, highest resolution", size: "", keep: true },
      { name: "IMG_4472.jpg", reason: "Slightly blurred", size: "196 KB", keep: false },
      { name: "IMG_4473.jpg", reason: "Smaller copy", size: "88 KB", keep: false },
    ],
    foot: "2 selected · 284 KB · nothing has moved yet",
    actions: ["Trash", "Hold"],
  },
  tidy: {
    label: "TIDY",
    group: "paper-era/",
    count: "3 folders",
    members: [
      { name: "paper-era-api", repo: true },
      { name: "paper-era-docs", repo: false },
      { name: "paper-era-web", repo: true },
    ],
    reason: "They all start with “paper-era”.",
    suggested: {
      group: "Lumen/",
      chip: "Suggested",
      count: "2 folders",
      members: ["brand refresh lumen", "invoices-lumen"],
      reason: "These look related, but their names do not match.",
    },
    left: "LEFT AS THEY ARE",
    others: ["Archive", "Finance", "notes"],
    foot: "3 folders into 1 group · nothing has moved yet",
    repo: "Git repository. It moves as one.",
  },
  notes: [
    {
      title: "Tidy a Desktop of project folders.",
      body: "Folders that start the same way are gathered into one. They move whole. A git repository moves as one, and nothing inside it is opened or changed.",
    },
    {
      title: "The best shot is kept.",
      body: "From a burst of near-identical photos Sift keeps the sharpest, and says why it chose it.",
    },
    {
      title: "Duplicates get a folder.",
      body: "Extra copies move to a Duplicates folder beside them, or to the Trash if you prefer. Sift never deletes.",
    },
  ],
};

export const appShots = {
  eyebrow: "THE APP",
  h2: "Part of your Mac, not another place to check.",
  lede: "Everything above is the real behaviour. These are the real windows.",
  also: "Also: your own naming template, ten categories, nested folders, adjustable text size, full keyboard control, VoiceOver.",
  more: [
    {
      title: "Folders by financial year.",
      body: "Tax documents file under Finance/FY 2025‑26. The year starts in April for India, January for the US, or any month you set.",
    },
    {
      title: "Trips and photo days.",
      body: "Tickets and bookings for one trip share a folder, like Travel/Tokyo 2026‑11. A busy day of photos gets one too.",
    },
    {
      title: "A month of receipts, zipped.",
      body: "One ZIP with a summary.csv inside: date, sender, amount, file. Your originals stay where they are.",
    },
    {
      title: "Office and iWork.",
      body: "Word, Excel, PowerPoint, Pages, Numbers and Keynote are read like any PDF.",
    },
    {
      title: "Seven languages.",
      body: "English, Spanish, German, French and Japanese. Hindi and Marathi for digital documents.",
    },
    {
      title: "Sorts while Sift is closed.",
      body: "Turn on background sorting and new files are filed even after you quit the app.",
    },
    {
      title: "Shortcuts.",
      body: "Seven actions for the Shortcuts app, from Sort Downloads to Ask Sift.",
    },
    {
      title: "Quiet when you are.",
      body: "With a Focus on, Sift skips the toast and the sound and leaves one notification for later.",
    },
  ],
  tiles: {
    S2: {
      title: "Right-click in Finder.",
      caption: "Rename with Sift and Sort with Sift act at once when Sift is sure. Otherwise a small panel asks first.",
    },
    S4: {
      title: "Rules in plain English.",
      caption: "Type “anything from Lumen over $500 goes in Work/Big invoices”. Sift shows what it understood before it saves.",
    },
    S5: {
      title: "Copies, found by what's inside.",
      caption: "Identical files and re-exports. Extras move to a Duplicates folder, or the Trash, as one batch you can undo.",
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
      n: "34",
      title: "MCP tools.",
      body: "Scan, apply, sort and undo, and now ask, summarize, search, cleanup, tidy, receipts and rules in plain English. Each one is a command too.",
    },
    {
      n: "0",
      title: "Files moved blindly.",
      body: "Scan returns a plan. Nothing moves until apply, and files that changed since the scan are skipped.",
    },
    {
      n: "1",
      title: "History, and one switch.",
      body: "The app, the command line and your agent share one History, so anything one does another can undo. One switch in Settings keeps agents out of what Sift has read.",
    },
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
      body: "Cleanup and extra copies go to a folder you can open or to the macOS Trash, as one batch you can undo.",
      file: "Sources/SiftCore/Library.swift",
    },
    {
      title: "What Sift has read is yours to erase.",
      body: "The search index is one file on this Mac. Forget a folder, exclude one, or erase it all in Settings → Privacy.",
      file: "Sources/SiftCore/SearchIndex.swift",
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
