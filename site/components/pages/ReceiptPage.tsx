import { Ev } from "@/components/ui/Ev";

/** The photographed till receipt. Also used, smaller, in the Inbox card. */
export function ReceiptStrip({ swap = false }: { swap?: boolean }) {
  return (
    <div className="strip">
      <div className="shop">
        <Ev f="who">DAILY BASKET</Ev>
      </div>
      <div className="c">Indiranagar · Bengaluru</div>
      <div className="c">
        <Ev f="date" below>
          09/11/2026
        </Ev>{" "}
        18:42
      </div>
      <hr />
      <div className="ln">
        <span>Toor dal 1kg</span>
        <span>182.00</span>
      </div>
      <div className="ln">
        <span>Basmati rice 5kg</span>
        <span>645.00</span>
      </div>
      <div className="ln">
        <span>Amul butter 500g</span>
        <span>285.00</span>
      </div>
      <div className="ln">
        <span>Tomatoes 2kg</span>
        <span>172.00</span>
      </div>
      <hr />
      <Ev f="amount" dashed={!swap} tag={false}>
        <span className="ln" data-alt="items">
          <span>Items total</span>
          <span>₹1,284.00</span>
        </span>
      </Ev>
      <div className="ln">
        <span>Delivery</span>
        <span>₹140.00</span>
      </div>
      <div className="ln">
        <span>GST</span>
        <span>₹62.00</span>
      </div>
      <hr />
      <Ev f="amount" dashed={swap} below>
        <span className="ln tot">
          <span>TOTAL</span>
          <span>₹1,486.00</span>
        </span>
      </Ev>
      <div className="c" style={{ marginTop: "calc(10 * var(--u))" }}>
        Thank you. Visit again.
      </div>
    </div>
  );
}

export function ReceiptPage() {
  return (
    <div className="paper p-desk" aria-label="Sample page: a photo of a Daily Basket till receipt">
      <ReceiptStrip />
    </div>
  );
}
