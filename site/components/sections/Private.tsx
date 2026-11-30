import { privacy as copy } from "@/content/copy";
import { BLOB } from "@/content/links";
import { Head } from "./Head";
import { Icon } from "@/components/ui/Icon";

export function Private() {
  return (
    <section className="sec late" id="private" aria-labelledby="private-h">
      <div className="wrap">
        <Head id="private-h" eyebrow={copy.eyebrow} h2={copy.h2} lede={copy.lede} />
        <div className="private">
          <div className="claims">
            {copy.claims.map((c) => (
              <div className="claim" key={c.title}>
                <h3 className="h3">{c.title}</h3>
                <p>{c.body}</p>
                <a className="evlink" href={BLOB + c.file}>
                  {c.file} ↗
                </a>
              </div>
            ))}
          </div>
          <div>
            <div className="engines">
              {copy.engines.map((e) => (
                <div key={e.name} className={"engine card" + (e.mark === "on" ? " sel" : "")}>
                  {e.mark === "plus" ? <Icon name="plus" className="plus" /> : <span className="radio" aria-hidden="true" />}
                  <h3 className="h3">{e.name}</h3>
                  <span className="tag">{e.tag}</span>
                  {e.body.map((b) => (
                    <p key={b}>{b}</p>
                  ))}
                </div>
              ))}
            </div>
            <p className="caption" style={{ marginTop: 16 }}>
              {copy.enginesFoot}
            </p>
          </div>
        </div>
        <p className="caption site-promise">{copy.site}</p>
      </div>
    </section>
  );
}
