import { agents as copy } from "@/content/copy";
import { commands, connect, type TLine } from "@/content/terminal";
import { CopyButton } from "@/components/ui/CopyButton";

export type TermState = {
  tab: number;
  lines: TLine[];
  shown: number;
  typing: number;
  clip: number;
  spin: string | null;
  phase: "idle" | "running" | "ended";
};

export type TermHandlers = {
  tab?: (i: number) => void;
  tabKey?: (e: React.KeyboardEvent) => void;
  run?: () => void;
};

function Line({ l, i, st }: { l: TLine; i: number; st: TermState }) {
  const pending = i >= st.shown;
  const cls = "tl " + l.k + (pending ? " pending" : "");
  if (l.k === "blank") return <span className={cls}>{"\n"}</span>;
  if (l.k === "user") {
    const typing = i === st.typing;
    return (
      <span className={cls}>
        <span className="p">{"> "}</span>
        <span className="typed" style={typing ? ({ "--clip": `${st.clip}%` } as React.CSSProperties) : undefined}>
          {l.t}
        </span>
        {"\n"}
      </span>
    );
  }
  if (l.k === "tool") {
    const m = l.t.match(/^(\w+)(\(.*)$/);
    return (
      <span className={cls}>
        <span className="bullet">● </span>
        <span className="tool">{m?.[1]}</span>
        {m?.[2]}
        {"\n"}
      </span>
    );
  }
  if (l.k === "say") {
    return (
      <span className={cls}>
        <span className="bullet">● </span>
        {l.t}
        {"\n"}
      </span>
    );
  }
  return (
    <span className={cls}>
      {l.t}
      {"\n"}
    </span>
  );
}

export function TermView({ st, h = {} }: { st: TermState; h?: TermHandlers }) {
  const tabs = copy.tabs;
  return (
    <div className="term" data-armed={st.phase !== "ended" && st.shown < st.lines.length ? "" : undefined}>
      <div className="term-bar">
        <span className="dots" aria-hidden="true">
          <i />
          <i />
          <i />
        </span>
        <div className="ttabs" role="tablist" aria-label="Terminal" onKeyDown={h.tabKey}>
          {tabs.map((t, i) => (
            <button
              key={t}
              type="button"
              role="tab"
              id={`ttab-${i}`}
              aria-selected={st.tab === i}
              aria-controls={`tpanel-${i}`}
              tabIndex={st.tab === i ? 0 : -1}
              className="ttab"
              onClick={h.tab ? () => h.tab!(i) : undefined}
            >
              {t}
            </button>
          ))}
        </div>
      </div>
      <div className="term-body" id="tpanel-0" role="tabpanel" aria-labelledby="ttab-0" hidden={st.tab !== 0} tabIndex={0}>
        <pre aria-label="An agent sorting a folder with Sift">
          {st.lines.map((l, i) => (
            <Line key={i} l={l} i={i} st={st} />
          ))}
          {st.spin && (
            <span className="tl" aria-hidden="true">
              <span className="spinner">{st.spin}</span>
            </span>
          )}
          {st.phase === "idle" && st.shown === 0 && (
            <span className="tl user idle-prompt" aria-hidden="true">
              <span className="p">{"> "}</span>
              <span className="cursor" />
            </span>
          )}
        </pre>
        {st.phase !== "running" && (
          <button type="button" className="btn btn-primary btn-sm run" onClick={h.run} aria-label={`${st.phase === "ended" ? copy.runAgain : copy.run}. ${copy.runLabel}`}>
            {st.phase === "ended" ? copy.runAgain : copy.run}
          </button>
        )}
      </div>
      <div className="term-body" id="tpanel-1" role="tabpanel" aria-labelledby="ttab-1" hidden={st.tab !== 1} tabIndex={0}>
        {commands.map((c) => (
          <div key={c.cmd} className={"cmd" + (c.out ? " out" : "")}>
            <code>
              {!c.out && <span style={{ color: "#4cd6d0" }}>$ </span>}
              {c.cmd}
              {c.note && <span className="cm">{"  " + c.note}</span>}
            </code>
            {!c.out && <CopyButton text={c.cmd} label={`Copy: ${c.cmd}`} id={"cli:" + c.cmd.split(" ").slice(0, 2).join(" ")} />}
          </div>
        ))}
      </div>
      <div className="term-body" id="tpanel-2" role="tabpanel" aria-labelledby="ttab-2" hidden={st.tab !== 2} tabIndex={0}>
        {connect.map((c) => (
          <div key={c.who} className="connect-row">
            <span className="who">{c.who}</span>
            <div className="cmd" style={{ padding: 0 }}>
              <code>{c.lines.join("\n")}</code>
              <CopyButton text={c.lines.join("\n")} label={`Copy the ${c.who} setup`} id={"mcp:" + c.who} />
            </div>
          </div>
        ))}
      </div>
    </div>
  );
}
