import { Ev } from "@/components/ui/Ev";

export function ScreenshotPage() {
  return (
    <div className="paper p-shot" aria-label="Sample page: a phone screenshot of a flight status screen">
      <div className="phone">
        <div className="sb">
          <span>09:41</span>
          <span>●●● ▮</span>
        </div>
        <div className="ttl">
          <Ev f="what" below>
            Flight Status
          </Ev>
        </div>
        <div className="fc">
          <b>IA 204</b>
          <span>Mumbai to Delhi</span>
          <span className="ok">On time</span>
          <span style={{ color: "#6b7071" }}>Departs 07:05 · Gate 14</span>
        </div>
        <div className="gl" />
        <div className="gl s" />
        <div className="gl s" />
      </div>
    </div>
  );
}
