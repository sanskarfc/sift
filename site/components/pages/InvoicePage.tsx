import { Ev } from "@/components/ui/Ev";

export function InvoicePage() {
  return (
    <div className="paper p-inv" aria-label="Sample page: an invoice from Nimbus Cloud Services">
      <div className="top">
        <div>
          <div className="co">
            <Ev f="who">Nimbus Cloud Services, Inc.</Ev>
          </div>
          <div className="addr">410 Townsend St, Suite 300, San Francisco, CA 94107</div>
        </div>
        <div className="meta">
          <div className="title">
            <Ev f="what">INVOICE</Ev>
          </div>
          <div>Invoice no. NIM-2026-8602</div>
          <div>
            <Ev f="date" below>
              Issued 02 Oct 2026
            </Ev>
          </div>
          <div style={{ marginTop: "calc(16 * var(--u))" }}>Due 16 Oct 2026</div>
        </div>
      </div>
      <div className="billto">
        <div className="p-label">BILL TO</div>
        <div style={{ fontWeight: 600, marginTop: "calc(3 * var(--u))" }}>Lumen Studio LLP</div>
      </div>
      <table>
        <thead>
          <tr>
            <th>DESCRIPTION</th>
            <th>AMOUNT</th>
          </tr>
        </thead>
        <tbody>
          <tr>
            <td>Support — Developer plan</td>
            <td>$29.00</td>
          </tr>
          <tr>
            <td>Compute — 4 vCPU general instances</td>
            <td>$1.92</td>
          </tr>
          <tr>
            <td>Managed PostgreSQL — db.m3</td>
            <td>$107.88</td>
          </tr>
        </tbody>
      </table>
      <div className="sums">
        <div>
          <span>Subtotal</span>
          <span>$138.80</span>
        </div>
        <div>
          <span>Sales tax</span>
          <span>$0.00</span>
        </div>
        <Ev f="amount" below>
          <span className="total" style={{ display: "flex", justifyContent: "space-between", width: "100%" }}>
            <span>Total</span>
            <span>$138.80</span>
          </span>
        </Ev>
      </div>
      <div className="paid">Amount due $0.00 · Paid in full</div>
      <div className="ifoot">Questions about this invoice? billing@nimbus.example</div>
    </div>
  );
}
