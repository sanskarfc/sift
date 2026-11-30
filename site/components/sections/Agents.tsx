import { agents as copy } from "@/content/copy";
import { AGENT_GUIDE_URL, SKILL_URL } from "@/content/links";
import { Head } from "./Head";
import Lazy from "@/components/demos/Lazy";
import { TermView } from "@/components/demos/TermView";
import { script } from "@/content/terminal";

export function Agents() {
  return (
    <section className="sec late" id="agents" aria-labelledby="agents-h">
      <div className="wrap">
        <Head id="agents-h" eyebrow={copy.eyebrow} h2={copy.h2} lede={copy.lede} />
        <div className="agents">
          <Lazy name="term">
            <div>
              <TermView st={{ tab: 0, lines: script, shown: 0, typing: -1, clip: 100, spin: null, phase: "idle" }} />
            </div>
          </Lazy>
          <div>
            <div className="facts">
              {copy.facts.map((f) => (
                <div className="fact" key={f.title}>
                  <span className="n">{f.n}</span>
                  <h3 className="h3">{f.title}</h3>
                  <p>{f.body}</p>
                </div>
              ))}
            </div>
            <p className="alinks">
              <a href={AGENT_GUIDE_URL}>{copy.links.guide}</a>
              <a href="/llms.txt">{copy.links.llms}</a>
              <a href={SKILL_URL}>{copy.links.skill}</a>
            </p>
          </div>
        </div>
      </div>
    </section>
  );
}
