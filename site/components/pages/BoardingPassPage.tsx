import { Ev } from "@/components/ui/Ev";

export function BoardingPassPage() {
  return (
    <div className="paper p-bp" aria-label="Sample page: a boarding pass from Indus Airways">
      <div className="bp">
        <div className="bar">
          <Ev f="who">INDUS AIRWAYS</Ev>
          <Ev f="what">BOARDING PASS</Ev>
        </div>
        <div className="body">
          <div className="route" style={{ marginTop: "calc(10 * var(--u))" }}>
            <Ev f="place">BOM → DEL</Ev>
          </div>
          <div className="row">
            <Ev f="date" below>
              16 NOV 2026
            </Ev>
            <span>Boarding 06:10</span>
          </div>
          <div className="row" style={{ marginTop: "calc(22 * var(--u))" }}>
            <span>IA 204 · Gate 14 · Seat 12A</span>
          </div>
          <div className="pax">MEHTA/ROHAN</div>
        </div>
        <div className="code" />
      </div>
    </div>
  );
}
