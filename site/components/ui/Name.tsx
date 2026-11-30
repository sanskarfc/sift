import { FIELD_LABEL, type Sample, spoken } from "@/content/samples";

/**
 * The one place names are rendered (spec §13). Tokens carry data-f so lists tint them and the hero links them.
 * `interactive` renders field tokens as buttons (the hero), otherwise spans. The accessible string is one label.
 */
export function Name({
  s,
  interactive = false,
  className = "name",
  bubbles,
  dest,
  label = true,
}: {
  s: Sample;
  interactive?: boolean;
  className?: string;
  bubbles?: Partial<Record<string, string>>;
  dest?: string;
  label?: boolean;
}) {
  if (!s.tokens.length) {
    return (
      <span className={className + " plain"} title={s.was}>
        {s.was}
      </span>
    );
  }
  const full = s.tokens.map((t) => t.t).join(" ") + s.ext;
  const parts = s.tokens.map((t, i) => {
    const sp = i < s.tokens.length - 1 ? " " : "";
    if (!t.f) return <span key={i} className="tok">{t.t + sp}</span>;
    if (interactive) {
      return (
        <span key={i}>
          <button type="button" className="tok" data-f={t.f} aria-label={`${FIELD_LABEL[t.f]}: ${t.t}`}>
            {t.t}
            {bubbles?.[t.f] && (
              <span className="bubble" aria-hidden="true">
                <span className="eyebrow">{FIELD_LABEL[t.f]}</span>
                {bubbles[t.f]}
              </span>
            )}
          </button>
          {sp}
        </span>
      );
    }
    return (
      <span key={i}>
        <span className="tok" data-f={t.f}>
          {t.t}
        </span>
        {sp}
      </span>
    );
  });
  if (interactive) {
    return (
      <span className={className} title={full}>
        <span className="sr-only">{spoken(s, dest)}</span>
        <span>
          {parts}
          <span className="ext">{s.ext}</span>
        </span>
      </span>
    );
  }
  return (
    <span className={className} title={full}>
      {label && <span className="sr-only">{spoken(s, dest)}</span>}
      <span aria-hidden={label ? "true" : undefined}>
        {parts}
        <span className="ext">{s.ext}</span>
      </span>
    </span>
  );
}
