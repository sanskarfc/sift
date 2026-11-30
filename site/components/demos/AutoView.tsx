import { auto as copy } from "@/content/copy";
import { type Category, type Kind, type Sample } from "@/content/samples";
import { Thumb } from "@/components/ui/Thumb";
import { Name } from "@/components/ui/Name";
import { Cat } from "@/components/ui/Cat";
import { Icon } from "@/components/ui/Icon";

export type TrayItem = {
  key: string;
  kind: Kind;
  was: string;
  s?: Sample;
  state: "downloading" | "waiting" | "named" | "arrived" | "unsure";
  folder?: Category;
};
export type AutoState = {
  press: number;
  running: boolean;
  items: TrayItem[];
  action: "Undo" | "Review" | null;
  undone: boolean;
  live: string;
};
export const initialAuto: AutoState = { press: 0, running: false, items: [], action: null, undone: false, live: "" };

export function AutoView({
  st,
  onSend,
  onAction,
}: {
  st: AutoState;
  onSend?: () => void;
  onAction?: () => void;
}) {
  const loose = st.items.filter((i) => !i.folder);
  const folders = [...new Set(st.items.filter((i) => i.folder).map((i) => i.folder!))];
  return (
    <div className="auto-wrap">
      <button type="button" className="btn btn-primary" onClick={onSend} disabled={st.running || !onSend}>
        {st.press ? copy.sendAgain : copy.send}
      </button>
      <p className="caption">{copy.watch}</p>
      <div className="tray card">
        <div className="tray-head">
          <b>Downloads</b>
          <span className="on">
            <Icon name="bolt" width={13} height={13} />
            {copy.on}
          </span>
        </div>
        <ul className="tray-body" aria-label="Downloads">
          {loose.map((i) => (
            <li key={i.key} className="tray-row fadein">
              <Thumb kind={i.kind} />
              <span style={{ minWidth: 0 }}>
                <span className="old">{i.was}</span>
                {i.state === "unsure" && (
                  <span className="doubt" style={{ marginLeft: 10 }}>
                    Two totals
                  </span>
                )}
              </span>
              {i.state === "downloading" && (
                <span style={{ display: "flex", alignItems: "center", gap: 10 }}>
                  <span className="pbar" aria-hidden="true">
                    <i />
                  </span>
                  <span className="caption">{copy.downloading}</span>
                </span>
              )}
              {i.state === "waiting" && <span className="caption">{copy.waiting}</span>}
            </li>
          ))}
          {folders.map((f) => {
            const kids = st.items.filter((i) => i.folder === f);
            return (
              <li key={f} className="fadein">
                <div className="tray-row folder-row">
                  <Cat c={f} />
                  <span className="name" style={{ fontWeight: 600 }}>
                    {f}
                  </span>
                  <span className="caption tab">{kids.length}</span>
                </div>
                <ul>
                  {kids.map((i) => (
                    <li key={i.key} className="tray-row indent">
                      <Thumb kind={i.kind} />
                      <span style={{ minWidth: 0, display: "grid", gap: 2 }}>
                        {i.s && <Name s={i.s} className="name morph" />}
                        <span className="was">was {i.was}</span>
                      </span>
                      <span />
                    </li>
                  ))}
                </ul>
              </li>
            );
          })}
        </ul>
        {st.action && !st.running && (
          <div style={{ padding: "0 20px 16px" }}>
            <button type="button" className="btn btn-secondary btn-sm tray-undo" onClick={onAction} disabled={st.undone}>
              {st.undone ? "Put back" : st.action}
            </button>
          </div>
        )}
      </div>
      <p className="sr-only" aria-live="polite">
        {st.live}
      </p>
    </div>
  );
}
