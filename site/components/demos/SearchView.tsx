import { search as copy } from "@/content/copy";
import { byN, type Sample } from "@/content/samples";
import type { Result } from "@/lib/search";
import { Thumb } from "@/components/ui/Thumb";
import { Name } from "@/components/ui/Name";
import { Icon } from "@/components/ui/Icon";
import { Digits } from "@/components/ui/Digits";

const RECENT = [1, 11, 15].map(byN);

export type SearchHandlers = {
  input?: (v: string) => void;
  clear?: () => void;
  removeChip?: (word: string) => void;
  preset?: (q: string) => void;
  keyDown?: (e: React.KeyboardEvent) => void;
};

function Row({ s, ex }: { s: Sample; ex: boolean }) {
  return (
    <li className="srow">
      <Thumb kind={s.kind} />
      <span style={{ minWidth: 0 }}>
        <Name s={s} label={false} />
        {ex && s.excerpt && <span className="ex" style={{ display: "block" }}>{s.excerpt}</span>}
      </span>
      <span className="loc">Downloads/{s.folder}</span>
    </li>
  );
}

export function Presets({ h, inner }: { h: SearchHandlers; inner?: boolean }) {
  return (
    <div className={"presets" + (inner ? " inner" : "")}>
      {!inner && <span className="caption">{copy.try}</span>}
      {copy.presets.map((p) => (
        <button key={p} type="button" className="preset" onClick={h.preset ? () => h.preset!(p) : undefined}>
          {p}
        </button>
      ))}
    </div>
  );
}

export function SearchView({
  q,
  res,
  sig,
  h = {},
  live = "",
}: {
  q: string;
  res: Result | null;
  sig: string;
  h?: SearchHandlers;
  live?: string;
}) {
  const empty = !q.trim();
  return (
    <>
      <div className="search-panel card" role="search">
        <div className="sfield">
          <Icon name="lens" className="lens" />
          <input
            type="search"
            value={q}
            onChange={h.input ? (e) => h.input!(e.target.value) : undefined}
            onKeyDown={h.keyDown}
            readOnly={!h.input}
            placeholder={copy.placeholder}
            aria-label={copy.placeholder}
            aria-controls="search-results"
            autoComplete="off"
            spellCheck={false}
          />
          {!empty && (
            <button type="button" className="icon-btn" aria-label="Clear search" onClick={h.clear}>
              <Icon name="x" width={14} height={14} />
            </button>
          )}
        </div>
        {!!res?.chips.length && (
          <div className="qchips" aria-label="Understood as">
            {res.chips.map((c) => (
              <button key={c.label} type="button" className="qchip" onClick={h.removeChip ? () => h.removeChip!(c.word) : undefined} aria-label={`Remove ${c.label}`}>
                {c.label}
                <Icon name="x" />
              </button>
            ))}
          </div>
        )}
        <div className="sresults" id="search-results" role="region" aria-label="Results" tabIndex={0}>
          {empty || !res ? (
            <div key="empty" className="fadein">
              <p className="eyebrow slabel">{copy.recent}</p>
              <ul>
                {RECENT.map((s) => (
                  <Row key={s.n} s={s} ex={false} />
                ))}
              </ul>
              <p className="eyebrow slabel">{copy.try}</p>
              <Presets h={h} inner />
            </div>
          ) : res.keyword.length + res.related.length === 0 ? (
            <p key={"none" + sig} className="ssum fadein" style={{ fontWeight: 400, color: "var(--text-2)" }}>
              Nothing matches &ldquo;{q.trim()}&rdquo;.
            </p>
          ) : (
            <>
              <p className="ssum" key="sum">
                {res.summary}
                {res.total && (
                  <span className="tot">
                    {" · "}
                    <Digits value={res.total} /> total
                  </span>
                )}
              </p>
              <div key={sig} className="fadein">
              <ul>
                {res.keyword.map((s) => (
                  <Row key={s.n} s={s} ex />
                ))}
              </ul>
              {res.related.length > 0 && (
                <>
                  <p className="eyebrow slabel" style={{ borderTop: res.keyword.length ? "1px solid var(--hairline)" : undefined, marginTop: res.keyword.length ? 8 : 0 }}>
                    {copy.related}
                  </p>
                  <ul>
                    {res.related.map((s) => (
                      <Row key={s.n} s={s} ex={!res.keyword.length} />
                    ))}
                  </ul>
                </>
              )}
              </div>
            </>
          )}
        </div>
      </div>
      <Presets h={h} />
      <p className="kbd-line caption">
        <span>{copy.captionPre}</span> <kbd>⌘</kbd>
        <kbd>K</kbd> <span>{copy.captionIn}</span> <kbd>⌃</kbd>
        <kbd>⌥</kbd>
        <kbd>S</kbd> <span>{copy.captionOut}</span>
      </p>
      <p className="sr-only" aria-live="polite">
        {live}
      </p>
    </>
  );
}
