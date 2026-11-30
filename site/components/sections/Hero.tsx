import { hero } from "@/content/copy";
import { heroSamples, type HeroSample } from "@/content/hero";
import { byN, FIELD_LABEL } from "@/content/samples";
import { Thumb } from "@/components/ui/Thumb";
import { Name } from "@/components/ui/Name";
import { Dest } from "@/components/ui/Cat";
import Reader from "@/components/demos/Reader";
import { InvoicePage } from "@/components/pages/InvoicePage";
import { BoardingPassPage } from "@/components/pages/BoardingPassPage";
import { ReceiptPage } from "@/components/pages/ReceiptPage";
import { ScreenshotPage } from "@/components/pages/ScreenshotPage";
import { VoiceMemoPage, LeftAlonePage } from "@/components/pages/VoiceMemoPage";
import { Ctas } from "@/components/ui/Ctas";

const ROT = [-2, 1.5, -1, 2, -1.5, 1];
const OFF = [0, 10, 4, 14, 2, 8];

function Page({ p }: { p: HeroSample["page"] }) {
  switch (p) {
    case "invoice":
      return <InvoicePage />;
    case "boarding":
      return <BoardingPassPage />;
    case "receipt":
      return <ReceiptPage />;
    case "screenshot":
      return <ScreenshotPage />;
    case "memo":
      return <VoiceMemoPage />;
    default:
      return <LeftAlonePage />;
  }
}

function Bars({ bars }: { bars: (1 | 0 | "w")[] }) {
  const n = bars.filter((b) => b !== 0).length;
  return (
    <span className="bars" role="img" aria-label={`Confidence ${n} of 3`}>
      {bars.map((b, i) => (
        <i key={i} className={b === 0 ? "off" : b === "w" ? "warn" : undefined} />
      ))}
    </span>
  );
}

export function Hero({ stars }: { stars: number | null }) {
  return (
    <section className="hero" aria-labelledby="hero-h">
      <div className="wrap">
        <div className="hero-head">
          <p className="eyebrow on-mac">{hero.eyebrow}</p>
          <p className="eyebrow on-touch">{hero.eyebrowTouch}</p>
          <h1 className="h1" id="hero-h">
            {hero.h1}
          </h1>
          <p className="lede on-mac">{hero.lede}</p>
          <p className="lede on-touch">{hero.ledeTouch}</p>
          <Ctas stars={stars} where="hero" />
        </div>

        <Reader
          ids={heroSamples.map((h) => h.id)}
          reads={heroSamples.map((h) => h.read)}
          chips={
            <>
              {heroSamples.map((h, i) => {
                const s = byN(h.n);
                return (
                  <div
                    key={h.id}
                    id={`chip-${h.id}`}
                    role="option"
                    aria-selected={i === 0}
                    tabIndex={i === 0 ? 0 : -1}
                    className="chip"
                    data-id={h.id}
                    style={{ "--r": `${ROT[i]}deg`, "--x": `${OFF[i]}px` } as React.CSSProperties}
                  >
                    <Thumb kind={s.kind} />
                    <span>{s.was}</span>
                  </div>
                );
              })}
            </>
          }
          panes={
            <>
              {heroSamples.map((h, i) => (
                <div key={h.id} className="pane" data-id={h.id} hidden={i !== 0}>
                  <Page p={h.page} />
                </div>
              ))}
            </>
          }
          fields={
            <>
              {heroSamples.map((h, i) => (
                <div key={h.id} className="fgroup" data-id={h.id} hidden={i !== 0}>
                  {h.fields.map((f) => (
                    <div key={f.f} className="fblock" data-f={f.f} data-nobox={f.nobox ? "" : undefined} tabIndex={0}>
                      <div className="lab">
                        <span className="eyebrow">{FIELD_LABEL[f.f]}</span>
                        <Bars bars={f.bars} />
                      </div>
                      <div className="fval">{f.value}</div>
                      {(f.src || f.note) && (
                        <div className="fsrc">
                          {f.src && <q>{f.src}</q>}
                          {f.src && f.note && " · "}
                          {f.note}
                        </div>
                      )}
                      {f.also && (
                        <div className="fsrc">
                          {hero.alsoSeen} {f.also}
                        </div>
                      )}
                    </div>
                  ))}
                  <div className="why">
                    <p className="eyebrow">{hero.why}</p>
                    <ul>
                      {h.why.map((w) => (
                        <li key={w}>{w}</li>
                      ))}
                    </ul>
                  </div>
                </div>
              ))}
            </>
          }
          names={
            <>
              {heroSamples.map((h, i) => {
                const s = byN(h.n);
                const bubbles = Object.fromEntries(h.fields.map((f) => [f.f, f.value]));
                return (
                  <div key={h.id} className="nb" data-id={h.id} hidden={i !== 0}>
                    <div className={"name-xl" + (s.tokens.length ? "" : " plain")}>
                      <Name s={s} interactive className="name" bubbles={bubbles} dest={h.dest} />
                      {h.doubt && <span className="doubt">{h.doubt}</span>}
                    </div>
                    {s.tokens.length > 0 && (
                      <p className="was" aria-hidden="true">
                        <span className="wp">was </span>
                        <span className="wn">{s.was}</span>
                      </p>
                    )}
                    {s.tokens.length > 0 && <Dest c={h.dest ?? s.folder!} />}
                  </div>
                );
              })}
            </>
          }
          hintRow={
            <p className="hint-row caption" aria-hidden="true">
              <span className="hint-mouse">{hero.hint}</span>
              <span className="hint-touch">{hero.hintTouch}</span>
            </p>
          }
        />
      </div>
    </section>
  );
}
