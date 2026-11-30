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
  { label: "Duplicates", paid: "Set aside for you", sift: "Compared side by side, extras to the Trash, undoable" },
  { label: "Rules and templates", paid: "None", sift: "Rules written as sentences, a naming template, learned suggestions" },
  { label: "Search", paid: "By meaning", sift: "By meaning and by words, with filters and running totals" },
  { label: "Agents and scripts", paid: "None", sift: "MCP server and a JSON command line" },
  { label: "Online for", paid: "License checks and updates", sift: "Only the optional model, if you ask for it" },
];
