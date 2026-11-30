import type { Kind } from "@/content/samples";

/** 34 × 44 page miniatures, drawn per kind (spec §4). Paper stays white in both themes. Drawn once in a sprite. */
export function Thumb({ kind, className = "thumb" }: { kind: Kind; className?: string }) {
  return (
    <svg className={className} viewBox="0 0 34 44" aria-hidden="true" focusable="false">
      <use href={`#t-${kind}`} />
    </svg>
  );
}

const KINDS: Kind[] = ["invoice", "receipt", "bill", "form", "photoReceipt", "boarding", "ticket", "booking", "screenshot", "letter", "photo", "audio", "zip", "code", "doc"];

export function ThumbSprite() {
  return (
    <svg width="0" height="0" style={{ position: "absolute" }} aria-hidden="true" focusable="false">
      {KINDS.map((k) => (
        <symbol key={k} id={`t-${k}`} viewBox="0 0 34 44">
          {body(k)}
        </symbol>
      ))}
    </svg>
  );
}

const line = (x: number, y: number, w: number, o = 0.22, h = 1.4) => (
  <rect key={`${x}-${y}-${w}`} x={x} y={y} width={w} height={h} rx={h / 2} fill="#16191a" opacity={o} />
);

const page = <rect x=".5" y=".5" width="33" height="43" rx="2.5" fill="#fff" stroke="rgba(0,0,0,.12)" />;

function body(kind: Kind) {
  switch (kind) {
    case "invoice":
    case "bill":
    case "receipt":
    case "booking":
    case "form":
      return (
        <>
          {page}
          {line(4, 5, 12, 0.7, 2)}
          {kind === "invoice" ? <rect x="21" y="4.5" width="9" height="3" rx=".6" fill="#16191a" opacity=".75" /> : line(22, 5, 8, 0.4)}
          {kind === "bill" && <rect x="4" y="9.5" width="26" height="3" fill="#ffcc00" opacity=".55" />}
          {kind === "booking" && <rect x="4" y="9.5" width="26" height="5" rx="1" fill="#007aff" opacity=".35" />}
          {kind === "form" && (
            <>
              <rect x="4" y="10" width="26" height="9" fill="none" stroke="#16191a" strokeOpacity=".3" strokeWidth=".6" />
              {line(6, 12, 12)}
              {line(6, 15.5, 18)}
            </>
          )}
          {line(4, 22, 26, 0.14)}
          {line(4, 25.5, 20)}
          {line(4, 28.5, 22)}
          {line(4, 31.5, 18)}
          {line(18, 36, 12, 0.6, 1.8)}
        </>
      );
    case "letter":
    case "doc":
      return (
        <>
          {page}
          {line(4, 5, 10, 0.6, 1.8)}
          {[10, 13, 16, 19, 22, 25, 28, 31].map((y, i) => line(4, y, i % 3 === 2 ? 18 : 26))}
          {line(4, 36, 10, 0.4)}
        </>
      );
    case "photoReceipt":
      return (
        <>
          <rect x=".5" y=".5" width="33" height="43" rx="2.5" fill="#d9d6d0" stroke="rgba(0,0,0,.1)" />
          <g transform="rotate(4 17 22)">
            <rect x="9" y="3" width="16" height="38" fill="#fbfaf7" />
            {line(12, 6, 10, 0.7, 1.6)}
            {[11, 14, 17, 20, 23].map((y) => line(11.5, y, 11, 0.25, 1))}
            {line(11.5, 28, 11, 0.6, 1.4)}
            {line(11.5, 32, 7, 0.25, 1)}
          </g>
        </>
      );
    case "boarding":
    case "ticket":
      return (
        <>
          <rect x=".5" y=".5" width="33" height="43" rx="2.5" fill="#eceeef" stroke="rgba(0,0,0,.1)" />
          <rect x="3" y="12" width="28" height="20" rx="2" fill="#fff" />
          <rect x="3" y="12" width="28" height="4.5" rx="1" fill="#123c69" />
          {line(6, 20, 14, 0.75, 2.6)}
          {line(6, 25, 20, 0.25, 1)}
          {kind === "boarding" && <rect x="6" y="28" width="22" height="2" fill="#16191a" opacity=".55" />}
          {kind === "ticket" && line(6, 28, 12, 0.25, 1)}
        </>
      );
    case "screenshot":
      return (
        <>
          <rect x=".5" y=".5" width="33" height="43" rx="2.5" fill="#eceeef" stroke="rgba(0,0,0,.1)" />
          <rect x="9" y="3" width="16" height="38" rx="3" fill="#f2f2f7" stroke="#1b1d1e" strokeWidth="1" />
          {line(11, 8, 9, 0.75, 2)}
          <rect x="11" y="12" width="12" height="7" rx="1.2" fill="#fff" />
          <rect x="11" y="21" width="12" height="5" rx="1.2" fill="#fff" />
          <rect x="11" y="28" width="12" height="5" rx="1.2" fill="#fff" />
        </>
      );
    case "photo":
      return (
        <>
          <defs>
            <linearGradient id="sky" x1="0" y1="0" x2="0" y2="1">
              <stop offset="0" stopColor="#f6a66b" />
              <stop offset=".55" stopColor="#f7c98b" />
              <stop offset=".56" stopColor="#3d7ea6" />
              <stop offset="1" stopColor="#2b5d7d" />
            </linearGradient>
          </defs>
          <rect x=".5" y=".5" width="33" height="43" rx="2.5" fill="url(#sky)" />
          <circle cx="17" cy="23" r="5" fill="#fff4d6" opacity=".9" />
          <rect x=".5" y="24.5" width="33" height="19" rx="0" fill="#2b5d7d" opacity=".85" />
          <path d="M.5 36c6-2 12-2 18 0s10 1.5 15 0v7.5H.5Z" fill="#e7cf9f" />
        </>
      );
    case "audio":
      return (
        <>
          <rect x=".5" y=".5" width="33" height="43" rx="2.5" fill="#fff" stroke="rgba(0,0,0,.12)" />
          {[4, 7, 10, 13, 16, 19, 22, 25, 28].map((x, i) => {
            const h = [6, 12, 18, 9, 22, 14, 8, 16, 5][i];
            return <rect key={x} x={x} y={22 - h / 2} width="1.8" height={h} rx=".9" fill="#ff3b30" />;
          })}
        </>
      );
    case "zip":
      return (
        <>
          {page}
          <rect x="15" y="2" width="4" height="22" fill="#8e8e93" opacity=".25" />
          {[3, 7, 11, 15, 19].map((y) => (
            <rect key={y} x={y % 8 === 3 ? 15 : 17} y={y} width="2" height="2" fill="#8e8e93" />
          ))}
          <rect x="13.5" y="24" width="7" height="8" rx="1.2" fill="none" stroke="#8e8e93" strokeWidth="1.2" />
          <text x="17" y="40" fontSize="5.5" fontFamily="ui-monospace,Menlo,monospace" textAnchor="middle" fill="#8e8e93">
            ZIP
          </text>
        </>
      );
    case "code":
      return (
        <>
          <rect x=".5" y=".5" width="33" height="43" rx="2.5" fill="#1d2224" />
          {line(4, 6, 10, 0.9, 1.6)}
          <rect x="4" y="10" width="14" height="1.6" rx=".8" fill="#4cd6d0" opacity=".8" />
          <rect x="8" y="14" width="18" height="1.6" rx=".8" fill="#bf5af2" opacity=".8" />
          <rect x="8" y="18" width="12" height="1.6" rx=".8" fill="#fff" opacity=".4" />
          <rect x="8" y="22" width="16" height="1.6" rx=".8" fill="#ff9f0a" opacity=".8" />
          <rect x="4" y="26" width="9" height="1.6" rx=".8" fill="#fff" opacity=".4" />
          <text x="17" y="39" fontSize="5.5" fontFamily="ui-monospace,Menlo,monospace" textAnchor="middle" fill="#fff" opacity=".55">
            .py
          </text>
        </>
      );
    default:
      return page;
  }
}
