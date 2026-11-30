import { appShots as copy } from "@/content/copy";
import { Head } from "./Head";
import { Shot } from "@/components/ui/Shot";
import { VoiceMemoPage } from "@/components/pages/VoiceMemoPage";

/** Drawn stand-in for S2 until the Finder capture exists (spec §11). */
function FinderMenu() {
  return (
    <div className="draw-finder" aria-hidden="true">
      <div className="df-win">
        {["IMG_5019.PNG", "invoice (3).pdf", "Scan 4.pdf", "document.pdf", "untitled.txt", "IMG_4100.JPG"].map((n, i) => (
          <div key={n} className={"df-row" + (i > 0 && i < 5 ? " sel" : "")}>
            <span className="df-ic" />
            {n}
          </div>
        ))}
      </div>
      <div className="df-menu">
        <div>Open</div>
        <div>Quick Look</div>
        <hr />
        <div>Copy</div>
        <div>Share…</div>
        <hr />
        <div className="hl">Services ›</div>
      </div>
      <div className="df-menu df-sub">
        <div className="hl">Rename with Sift</div>
        <div>Sort with Sift</div>
      </div>
    </div>
  );
}

function PhotoCard() {
  return (
    <div className="draw-photo" aria-hidden="true">
      <div className="ph-img" />
      <div className="ph-name">
        <span style={{ textDecoration: "underline 2px var(--what)", textUnderlineOffset: 4 }}>Beach Sunset</span>{" "}
        <span style={{ textDecoration: "underline 2px var(--place)", textUnderlineOffset: 4 }}>Goa</span>{" "}
        <span style={{ textDecoration: "underline 2px var(--date)", textUnderlineOffset: 4 }}>2026-01-04</span>
        <span className="ext">.HEIC</span>
      </div>
      <div className="ph-chips">
        <span>beach</span>
        <span>sunset</span>
        <span>sea</span>
        <span>Goa, India</span>
      </div>
    </div>
  );
}

export function AppShots() {
  const t = copy.tiles;
  return (
    <section className="sec late" id="app" aria-labelledby="app-h">
      <div className="wrap">
        <Head id="app-h" eyebrow={copy.eyebrow} h2={copy.h2} lede={copy.lede} />
        <div className="shot-lead card">
          <Shot
            id="s1"
            mobile="s1m"
            sizes="(max-width: 1168px) 100vw, 1120px"
            alt="Sift's review window. A list of files with their new names, and a panel showing an invoice with the sender, date and total highlighted."
          />
        </div>
        <div className="bento">
          <div className="btile card">
            <div className="txt">
              <h3 className="h3">{t.S2.title}</h3>
              <p>{t.S2.caption}</p>
            </div>
            <div className="tile-shot drawn">
              <FinderMenu />
            </div>
          </div>
          <div className="btile card">
            <div className="txt">
              <h3 className="h3">{t.S4.title}</h3>
              <p>{t.S4.caption}</p>
            </div>
            <div className="tile-shot">
              <Shot id="s4" sizes="(max-width: 767px) 100vw, 400px" alt="Sift's Rules screen. Rules written as sentences: names, routes to folders, and folders to ignore." />
            </div>
          </div>
          <div className="btile card">
            <div className="txt">
              <h3 className="h3">{t.S5.title}</h3>
              <p>{t.S5.caption}</p>
            </div>
            <div className="tile-shot">
              <Shot id="s5" sizes="(max-width: 767px) 100vw, 400px" alt="Sift's Duplicates screen. Sets of identical files, with the copy to keep marked." />
            </div>
          </div>
          <div className="btile card pair">
            <div className="txt">
              <h3 className="h3">{t.S7.title}</h3>
              <p>{t.S7.caption}</p>
            </div>
            <div className="tile-shot">
              <div className="mini-memo">
                <VoiceMemoPage />
              </div>
              <PhotoCard />
            </div>
          </div>
          <div className="btile card wide">
            <div className="txt">
              <h3 className="h3">{t.S6.title}</h3>
              <p>{t.S6.caption}</p>
            </div>
            <div className="tile-shot">
              <Shot id="s6" sizes="(max-width: 767px) 100vw, 760px" alt="Sift's History. A sort of seven files expanded, each with Put Back, above an older batch that was undone." />
            </div>
          </div>
        </div>
        <ul className="more">
          {copy.more.map((m) => (
            <li key={m.title}>
              <h3 className="h3">{m.title}</h3>
              <p>{m.body}</p>
            </li>
          ))}
        </ul>
        <p className="caption also">{copy.also}</p>
      </div>
    </section>
  );
}
