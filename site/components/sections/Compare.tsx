import { compare as copy } from "@/content/copy";
import { rows } from "@/content/compare";
import { ISSUES_NEW } from "@/content/links";
import { Head } from "./Head";
import { Icon, Glyph } from "@/components/ui/Icon";

export function Compare() {
  return (
    <section className="sec late" id="compare" aria-labelledby="compare-h">
      <div className="wrap">
        <Head id="compare-h" eyebrow={copy.eyebrow} h2={copy.h2} lede={copy.lede} />
        <table className="cmp">
          <colgroup>
            <col className="c1" />
            <col className="c2" />
            <col className="c3" />
          </colgroup>
          <thead>
            <tr>
              <td />
              <th scope="col">{copy.paid}</th>
              <th scope="col" className="s h3">
                <span className="glyph">
                  <Glyph />
                  {copy.sift}
                </span>
              </th>
            </tr>
          </thead>
          <tbody>
            {rows.map((r) => (
              <tr key={r.label}>
                <th scope="row" className="h3">
                  {r.label}
                </th>
                <td className="p" data-l={copy.paidShort}>
                  {r.paid}
                </td>
                <td className="s" data-l={copy.sift}>
                  <Icon name="check" className="ok" />
                  {r.sift}
                </td>
              </tr>
            ))}
          </tbody>
        </table>
        <p className="caption cmp-cap">
          {copy.captionPre} <a href={ISSUES_NEW}>{copy.captionLink}</a>.
        </p>
      </div>
    </section>
  );
}
