import { faq as copy } from "@/content/copy";
import { faqs } from "@/content/faq";
import { Head } from "./Head";
import { Icon } from "@/components/ui/Icon";

export function Faq() {
  return (
    <section className="sec late" id="faq" aria-labelledby="faq-h">
      <div className="wrap">
        <Head id="faq-h" eyebrow={copy.eyebrow} h2={copy.h2} />
        <div className="faq">
          {faqs.map((f, i) => (
            <details key={f.q} open={i === 0}>
              <summary>
                <h3 className="h3">{f.q}</h3>
                <Icon name="chevron" />
              </summary>
              <p>{f.a}</p>
            </details>
          ))}
        </div>
      </div>
    </section>
  );
}
