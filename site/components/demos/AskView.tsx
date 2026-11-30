import { ask as copy } from "@/content/copy";
import { answers } from "@/content/ask";
import { Icon } from "@/components/ui/Icon";

export type AskState = { i: number; src: number; q: string; busy: boolean };
export type AskHandlers = { pick?: (i: number) => void; src?: (n: number) => void };

export const initialAsk: AskState = { i: 0, src: 0, q: answers[0].q, busy: false };

export function AskView({ st, h = {}, live = "" }: { st: AskState; h?: AskHandlers; live?: string }) {
  const a = answers[st.i];
  const s = a.sources[st.src];
  const route = copy.routes[a.route];
  return (
    <>
      <div className="ask-panel card">
        <div className="ask-main">
          <p className="ask-field">
            <Icon name="ask" />
            <span className="sr-only">{copy.field}: </span>
            <span>{st.q}</span>
            {st.busy && <span className="cursor" aria-hidden="true" />}
          </p>
          <div key={st.i} className={"ask-ans fadein" + (st.busy ? " busy" : "")}>
            {a.route === "none" ? (
              <div className="ask-none">
                <span className="route">{route.chip}</span>
                <h3 className="h3">{copy.noneTitle}</h3>
                <p>{copy.noneBody}</p>
              </div>
            ) : (
              <>
                <div className="ask-top">
                  <p className="ask-big">{a.big}</p>
                  <span className="route">{route.chip}</span>
                </div>
                <p className="ask-text">{a.text}</p>
                <p className="caption">{route.caption}</p>
                {a.rows && (
                  <table className="ask-rows">
                    <caption className="eyebrow">{copy.rows}</caption>
                    <thead>
                      <tr>
                        {copy.cols.map((c) => (
                          <th key={c} scope="col">
                            {c}
                          </th>
                        ))}
                        <td />
                      </tr>
                    </thead>
                    <tbody>
                      {a.rows.map((r, n) => (
                        <tr key={r.date} className={n === st.src ? "on" : undefined}>
                          <td className="tab">{r.date}</td>
                          <td>{r.who}</td>
                          <td>{r.what}</td>
                          <td className="tab">{r.amount}</td>
                          <td>
                            <button type="button" className="cite" aria-pressed={n === st.src} aria-label={`Source ${n + 1}: ${a.sources[n].name}`} onClick={h.src ? () => h.src!(n) : undefined}>
                              {n + 1}
                            </button>
                          </td>
                        </tr>
                      ))}
                    </tbody>
                    <tfoot>
                      <tr>
                        <th scope="row" colSpan={3}>
                          {copy.total}
                        </th>
                        <td className="tab">{a.total}</td>
                        <td />
                      </tr>
                    </tfoot>
                  </table>
                )}
              </>
            )}
          </div>
        </div>
        <div className={"ask-src" + (st.busy ? " busy" : "")}>
          <p className="eyebrow">{copy.source}</p>
          {s ? (
            <div key={st.i + "-" + st.src} className="fadein">
              <div className="ask-page" aria-hidden="true">
                {s.lines.map((l, n) => (
                  <span key={l} className={n === s.cited ? "cited" : undefined} data-tag={n === s.cited ? copy.cited : undefined}>
                    {l}
                  </span>
                ))}
              </div>
              <p className="ask-quote">&ldquo;{s.quote}&rdquo;</p>
              <p className="caption">
                {s.page} · {s.name}
              </p>
            </div>
          ) : (
            <p className="caption ask-nosrc">{copy.noneSource}</p>
          )}
        </div>
      </div>
      <div className="presets">
        <span className="caption">{copy.try}</span>
        {answers.map((x, n) => (
          <button key={x.q} type="button" className="preset" aria-pressed={n === st.i} onClick={h.pick ? () => h.pick!(n) : undefined}>
            {x.q}
          </button>
        ))}
      </div>
      <p className="caption ask-foot">{copy.foot}</p>
      <p className="sr-only" aria-live="polite">
        {live}
      </p>
    </>
  );
}
