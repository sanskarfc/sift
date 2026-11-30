import { sure as copy } from "@/content/copy";
import { byN, spokenWas } from "@/content/samples";
import { Thumb } from "@/components/ui/Thumb";
import { Dest } from "@/components/ui/Cat";
import { Icon } from "@/components/ui/Icon";
import { Digits } from "@/components/ui/Digits";
import { ReceiptStrip } from "@/components/pages/ReceiptPage";

export type InboxState = {
  amount: string | null;
  chosen: boolean;
  menu: boolean;
  editing: boolean;
  done: boolean;
  live: string;
};
export const initialInbox: InboxState = { amount: "₹1,486", chosen: false, menu: false, editing: false, done: false, live: "" };

export const CANDIDATES = [
  { v: "₹1,486", q: "Total" },
  { v: "₹1,284", q: "Items total" },
];

export type InboxHandlers = {
  toggleMenu?: () => void;
  choose?: (v: string) => void;
  edit?: () => void;
  commitEdit?: (v: string) => void;
  remove?: () => void;
  file?: () => void;
  leave?: () => void;
  reset?: () => void;
  menuKey?: (e: React.KeyboardEvent) => void;
};

const s = byN(7);

export function InboxView({ st, h = {} }: { st: InboxState; h?: InboxHandlers }) {
  const head = s.tokens.filter((t) => t.f !== "amount");
  const spoken = `${head.map((t) => t.t).join(" ")}${st.amount ? ", " + st.amount : ""}. Was ${spokenWas(s.was)}.`;
  return (
    <div className="sure-card card inbox-card">
      <p className="eyebrow">{copy.inbox}</p>
      {st.done ? (
        <div className="empty">
          <Icon name="tray" />
          <b>{copy.emptyTitle}</b>
          <p className="caption">{copy.emptyBody}</p>
          <button type="button" className="btn btn-secondary btn-sm" style={{ marginTop: 14 }} onClick={h.reset}>
            {copy.startOver}
          </button>
        </div>
      ) : (
        <>
          <div className="inbox-row">
            <Thumb kind="photoReceipt" />
            <div style={{ minWidth: 0 }}>
              <p className="name">
                <span className="sr-only">{spoken}</span>
                <span aria-hidden="true">
                  {head.map((t, i) => (
                    <span key={i}>
                      <span className="tok" data-f={t.f}>
                        {t.t}
                      </span>{" "}
                    </span>
                  ))}
                </span>
                {st.amount !== null &&
                  (st.editing ? (
                    <input
                      className="edit-field"
                      aria-label="Amount"
                      defaultValue={st.amount}
                      autoFocus
                      onKeyDown={(e) => {
                        if (e.key === "Enter") h.commitEdit?.((e.target as HTMLInputElement).value);
                        if (e.key === "Escape") h.commitEdit?.(st.amount!);
                      }}
                      onBlur={h.commitEdit ? (e) => h.commitEdit!(e.target.value) : undefined}
                    />
                  ) : (
                    <button
                      type="button"
                      className="amt-btn"
                      aria-haspopup="menu"
                      aria-expanded={st.menu}
                      aria-controls="amount-menu"
                      aria-label={`Amount ${st.amount}. Change`}
                      onClick={h.toggleMenu}
                      onKeyDown={h.menuKey}
                    >
                      <Digits value={st.amount} />
                      <Icon name="chevdown" className="chev" />
                      <span className="ring" />
                    </button>
                  ))}
                <span className="ext" aria-hidden="true">
                  {s.ext}
                </span>
              </p>
              {st.menu && (
                <div className="menu" role="menu" id="amount-menu" aria-label="Other values Sift read" onKeyDown={h.menuKey}>
                  {CANDIDATES.map((c) => (
                    <button key={c.v} type="button" role="menuitemradio" aria-checked={st.amount === c.v} onClick={() => h.choose?.(c.v)} tabIndex={-1}>
                      <span>
                        {c.v} <span className="q">· &ldquo;{c.q}&rdquo;</span>
                      </span>
                      {st.amount === c.v && <Icon name="check" width={14} height={14} style={{ color: "var(--accent)" }} />}
                    </button>
                  ))}
                  <hr />
                  <button type="button" role="menuitem" onClick={h.edit} tabIndex={-1}>
                    {copy.typeElse}
                  </button>
                  <button type="button" role="menuitem" onClick={h.remove} tabIndex={-1}>
                    {copy.remove}
                  </button>
                </div>
              )}
              <div className="meta">
                <span className="was">was {s.was}</span>
                {!st.chosen && <span className="doubt">{s.reason}</span>}
                <Dest c="Finance" />
              </div>
            </div>
            <div className="receipt-mini" aria-hidden="true">
              <ReceiptStrip swap={st.amount === "₹1,284"} />
            </div>
          </div>
          <div className="sure-actions">
            <button type="button" className="btn btn-secondary" onClick={h.leave}>
              {copy.leaveAlone}
            </button>
            <button type="button" className={"btn " + (st.chosen ? "btn-primary" : "btn-secondary")} onClick={h.file}>
              {copy.fileIt}
            </button>
          </div>
        </>
      )}
      <p className="sr-only" aria-live="polite">
        {st.live}
      </p>
    </div>
  );
}
