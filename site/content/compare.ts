/**
 * Middle column: claims about the leading paid Mac file organizer, as written by the designer.
 * NONE of these have been verified by the build. The owner signs off every cell before launch
 * (spec §5.9); delete any row that cannot be defended. Never name the product.
 */
export const rows: { label: string; paid: string; sift: string }[] = [
  { label: "Price", paid: "A paid license", sift: "Free. No trial, no tiers" },
  { label: "Source", paid: "Closed", sift: "Open, MIT. Read it, build it, change it" },
  {
    label: "Names",
    paid: "Who, what and how much. Dates can be missing. Inc. and ALL CAPS are kept",
    sift: "Who, what, when and how much, in one order you can change. Suffixes dropped, casing fixed",
  },
  { label: "Evidence", paid: "A summary of what was seen", sift: "Every word in the name linked to its box on the page" },
  { label: "Fixing a name", paid: "Retype it", sift: "Click a word and pick another value Sift read, or type" },
  { label: "Unsure files", paid: "A general “not sure”", sift: "Held in your Inbox with the specific doubt: “Two totals”" },
  { label: "Undo", paid: "The whole batch", sift: "One file or the whole batch, forever, with Redo" },
  { label: "Folders", paid: "A fixed handful", sift: "Ten categories, your own rules, nested folders" },
  { label: "Duplicates", paid: "Set aside for you", sift: "Compared side by side. Extras to a Duplicates folder or the Trash, undoable" },
  {
    label: "Rules and templates",
    paid: "Rules in plain English, naming preferences",
    sift: "Rules in plain English with “and” conditions, shown back before saving. A naming template, learned suggestions",
  },
  { label: "Search", paid: "By meaning and by what a photo shows", sift: "By meaning, by words and by what a photo shows, with filters and running totals" },
  { label: "Questions", paid: "Answers checked against your documents", sift: "Every answer cited to the exact line, with the rows behind each total" },
  {
    label: "Cleanup",
    paid: "Installers, old screenshots, unused and large files, similar photos",
    sift: "The same five, plus Tidy for project folders. Hold or Trash, one Undo",
  },
  { label: "Agents and scripts", paid: "None", sift: "MCP server with 34 tools, a JSON command line, Shortcuts" },
  { label: "Online for", paid: "License checks and updates", sift: "Only the optional model, if you ask for it" },
];
