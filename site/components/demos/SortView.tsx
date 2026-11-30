import { samples, CATEGORIES, type Category, type Sample } from "@/content/samples";
import { sort as copy } from "@/content/copy";
import { Thumb } from "@/components/ui/Thumb";
import { Name } from "@/components/ui/Name";
import { Cat, Dest } from "@/components/ui/Cat";
import { Digits } from "@/components/ui/Digits";

/** Pure view of the Sort demo. The server renders its resting state; SortDemo drives it on the client. */

export type Phase = "review" | "sorting" | "done" | "folders" | "undoing";
export type SortState = {
  checked: number[];
  phase: Phase;
  counts: Record<Category, number>;
  progress: number;
  total: number;
  moved: number[];
  folder: Category | null;
  resultN: number;
  caption: boolean;
  live: string;
};

export const actionable = samples.filter((s) => s.band !== "alone");
export const alone = samples.filter((s) => s.band === "alone");
export const zero = Object.fromEntries(CATEGORIES.map((c) => [c, 0])) as Record<Category, number>;

export const initialSort: SortState = {
  checked: actionable.filter((s) => s.band === "sure").map((s) => s.n),
  phase: "review",
  counts: zero,
  progress: 0,
  total: 0,
  moved: [],
  folder: null,
  resultN: 0,
  caption: false,
  live: "",
};

export type SortHandlers = {
  toggle?: (n: number) => void;
  toggleBand?: (c: Category) => void;
  sort?: () => void;
  undo?: () => void;
  folders?: () => void;
  back?: () => void;
  pick?: (c: Category) => void;
};

function Row({ s, on, h, moved }: { s: Sample; on: boolean; h: SortHandlers; moved: boolean }) {
  return (
    <li className="row" data-n={s.n} hidden={moved || undefined}>
      <input
        type="checkbox"
        className="cb"
        checked={on}
        onChange={h.toggle ? () => h.toggle!(s.n) : undefined}
        readOnly={!h.toggle}
        aria-label={`Include ${s.tokens.map((t) => t.t).join(" ")}`}
      />
      <Thumb kind={s.kind} />
      <span className="nm">
        <Name s={s} />
        <span className="was">was {s.was}</span>
      </span>
      <span className="right">
        {s.reason && <span className="doubt">{s.reason}</span>}
        <Dest c={s.folder!} />
      </span>
    </li>
  );
}

export function SortView({ st, h = {} }: { st: SortState; h?: SortHandlers }) {
  const sel = st.checked.length;
  const busy = st.phase === "sorting" || st.phase === "undoing";
  const movedCats = CATEGORIES.filter((c) => st.counts[c] > 0);
  const inbox = actionable.filter((s) => s.band === "check" && !st.moved.includes(s.n)).length;
  const others = actionable.filter((s) => s.band === "sure" && !st.moved.includes(s.n)).length;
  return (
    <div className="sort-stage card" data-phase={st.phase}>
      <div className="st-head">
        <b>{copy.folder}</b>
        <span className="caption">17 files · 1 to check</span>
      </div>
      <div className="shelf" role="group" aria-label="Folders" tabIndex={0}>
        {CATEGORIES.map((c) => (
          <span className="tile" data-c={c} key={c}>
            <Cat c={c} />
            {c}
            <span className="num">
              <Digits value={String(st.counts[c])} />
            </span>
          </span>
        ))}
      </div>
      <div className="list" tabIndex={0} role="region" aria-label="Files in Downloads, with their new names">
        {CATEGORIES.map((c) => {
          const rows = actionable.filter((s) => s.folder === c);
          const on = rows.filter((s) => st.checked.includes(s.n)).length;
          const left = rows.filter((s) => !st.moved.includes(s.n));
          if (!left.length) return null;
          return (
            <section key={c} aria-label={c}>
              <div className="band">
                <span className="eyebrow">{c.toUpperCase()}</span>
                <span className="n">
                  {rows.length}
                  <input
                    type="checkbox"
                    className="cb"
                    checked={on === rows.length}
                    ref={
                      h.toggleBand
                        ? (el) => {
                            if (el) el.indeterminate = on > 0 && on < rows.length;
                          }
                        : undefined
                    }
                    onChange={h.toggleBand ? () => h.toggleBand!(c) : undefined}
                    readOnly={!h.toggleBand}
                    aria-label={`Include all in ${c}`}
                  />
                </span>
              </div>
              <ul className="tints">
                {rows.map((s) => (
                  <Row key={s.n} s={s} on={st.checked.includes(s.n)} h={h} moved={st.moved.includes(s.n) && st.phase !== "sorting"} />
                ))}
              </ul>
            </section>
          );
        })}
        <section aria-label="Left alone">
          <div className="band">
            <span className="eyebrow">{copy.leftAlone}</span>
            <span className="n">{alone.length}</span>
          </div>
          <ul>
            {alone.map((s) => (
              <li className="row alone" key={s.n}>
                <span />
                <Thumb kind={s.kind} />
                <span className="nm">
                  <span className="name">{s.was}</span>
                  <span className="caption">{s.reason}</span>
                </span>
                <span />
              </li>
            ))}
          </ul>
        </section>
      </div>
      <div className="actionbar">
        <div className="sel">
          <b>{sel} selected</b>
          <span className="caption">{copy.nothingMoved}</span>
        </div>
        <button type="button" className="btn btn-primary sort-btn" onClick={h.sort} disabled={sel === 0 || busy || !h.sort}>
          <span className="prog" style={{ transform: `scaleX(${st.total ? st.progress / st.total : 0})` }} />
          <span className="lbl">
            {st.phase === "sorting"
              ? `Sorting ${st.progress} of ${st.total}`
              : st.phase === "undoing"
                ? "Putting back"
                : `Sort ${sel} ${sel === 1 ? "file" : "files"}`}
          </span>
        </button>
      </div>

      {st.phase === "done" && (
        <div className="result" role="group" aria-label="Sorted">
          <div className="big">{st.resultN}</div>
          <p className="line">{copy.resultLine}</p>
          <p className="split">{movedCats.map((c) => `${c} ${st.counts[c]}`).join(" · ")}</p>
          <p className="caption">
            {[`${alone.length} left alone`, inbox ? `${inbox} waiting in your Inbox` : "", others ? `${others} left as they were` : ""]
              .filter(Boolean)
              .join(" · ")}
          </p>
          <div className="row-btns">
            <button type="button" className="btn btn-secondary" onClick={h.undo}>
              {copy.undo}
            </button>
            <button type="button" className="btn btn-secondary" onClick={h.folders}>
              {copy.showFolders}
            </button>
          </div>
        </div>
      )}

      {st.phase === "folders" && (
        <div className="finder" role="group" aria-label="Downloads folders">
          <div className="bar">
            <button type="button" className="btn btn-secondary btn-sm" onClick={h.back}>
              ‹ {copy.back}
            </button>
            <span className="caption">Downloads ▸ {st.folder ?? ""}</span>
          </div>
          <div className="col">
            {movedCats.map((c) => (
              <button key={c} type="button" aria-pressed={st.folder === c} onClick={h.pick ? () => h.pick!(c) : undefined}>
                <Cat c={c} />
                {c}
                <span className="c">{st.counts[c]}</span>
              </button>
            ))}
          </div>
          <ul className="files">
            {actionable
              .filter((s) => s.folder === st.folder && st.moved.includes(s.n))
              .map((s) => (
                <li key={s.n}>
                  <Thumb kind={s.kind} />
                  <Name s={s} />
                </li>
              ))}
          </ul>
        </div>
      )}
      <p className="sr-only" aria-live="polite">
        {st.live}
      </p>
    </div>
  );
}
