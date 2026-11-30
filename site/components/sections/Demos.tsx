import { sort, sure, auto, search, ask } from "@/content/copy";
import { Head } from "./Head";
import Lazy from "@/components/demos/Lazy";
import { SortView, initialSort } from "@/components/demos/SortView";
import { InboxView, initialInbox } from "@/components/demos/InboxView";
import { AutoView, initialAuto } from "@/components/demos/AutoView";
import { SearchView } from "@/components/demos/SearchView";
import { AskView, initialAsk } from "@/components/demos/AskView";
import { Thumb } from "@/components/ui/Thumb";

export function Sort() {
  return (
    <section className="sec" id="sort" aria-labelledby="sort-h">
      <div className="wrap">
        <Head id="sort-h" eyebrow={sort.eyebrow} h2={sort.h2} lede={sort.lede} />
        <Lazy name="sort">
          <div>
            <SortView st={initialSort} />
            <p className="after-caption caption" style={{ opacity: 0 }} aria-hidden="true">
              {sort.putBack}
            </p>
          </div>
        </Lazy>
      </div>
    </section>
  );
}

export function Sure() {
  return (
    <section className="sec" id="sure" aria-labelledby="sure-h">
      <div className="wrap">
        <Head id="sure-h" eyebrow={sure.eyebrow} h2={sure.h2} lede={sure.lede} />
        <div className="two">
          <Lazy name="inbox">
            <div style={{ display: "contents" }}>
              <InboxView st={initialInbox} />
            </div>
          </Lazy>
          <div className="sure-card card">
            <p className="eyebrow">{sure.leftAlone}</p>
            <ul className="alone-list">
              {sure.alone.map((a) => (
                <li key={a.name}>
                  <Thumb kind={a.kind} />
                  <span>
                    <span className="mono" style={{ display: "block" }}>
                      {a.name}
                    </span>
                    <span className="caption">{a.reason}</span>
                  </span>
                </li>
              ))}
            </ul>
            <p className="caption foot">{sure.footer}</p>
          </div>
        </div>
      </div>
    </section>
  );
}

export function Auto() {
  return (
    <section className="sec" id="auto" aria-labelledby="auto-h">
      <div className="wrap">
        <Head id="auto-h" eyebrow={auto.eyebrow} h2={auto.h2} lede={auto.lede} />
        <Lazy name="auto">
          <div>
            <AutoView st={initialAuto} />
          </div>
        </Lazy>
      </div>
    </section>
  );
}

export function Search() {
  return (
    <section className="sec" id="search" aria-labelledby="search-h">
      <div className="wrap">
        <Head id="search-h" eyebrow={search.eyebrow} h2={search.h2} lede={search.lede} />
        <Lazy name="search">
          <div>
            <SearchView q="" res={null} sig="" />
          </div>
        </Lazy>
      </div>
    </section>
  );
}

export function Ask() {
  return (
    <section className="sec" id="ask" aria-labelledby="ask-h">
      <div className="wrap">
        <Head id="ask-h" eyebrow={ask.eyebrow} h2={ask.h2} lede={ask.lede} />
        <Lazy name="ask">
          <div>
            <AskView st={initialAsk} />
          </div>
        </Lazy>
      </div>
    </section>
  );
}
