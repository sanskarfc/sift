import { Ev } from "@/components/ui/Ev";

const H = Array.from({ length: 48 }, (_, i) => {
  const v = Math.abs(Math.sin(i * 1.7) * 0.6 + Math.sin(i * 0.43) * 0.4);
  return Math.round(8 + v * 64);
});

export function VoiceMemoPage() {
  return (
    <div className="paper p-memo" aria-label="Sample: a voice memo with its transcript">
      <svg className="wave" viewBox="0 0 288 80" preserveAspectRatio="none" aria-hidden="true">
        {H.map((h, i) => (
          <rect key={i} x={i * 6} y={40 - h / 2} width="3.4" height={h} rx="1.7" fill="currentColor" opacity={i < 30 ? 1 : 0.35} />
        ))}
      </svg>
      <div className="memo-meta">
        <span>New Recording 14</span>
        <span>0:48</span>
      </div>
      <div className="transcript">
        <div className="p-label">TRANSCRIPT</div>
        …okay, <Ev f="what" below>standup notes</Ev> for Thursday. Search index is done, the Finder service goes out tomorrow…
      </div>
    </div>
  );
}

export function LeftAlonePage() {
  return (
    <div className="paper p-alone" aria-label="server.py, left alone">
      <svg viewBox="0 0 24 24" aria-hidden="true">
        <use href="#i-minus" />
      </svg>
      <b>Left alone.</b>
      <span>Sift never renames or moves code.</span>
      <code>
        {"from http.server import serve\n"}
        <br />
        {"serve(port=8000)"}
      </code>
    </div>
  );
}
