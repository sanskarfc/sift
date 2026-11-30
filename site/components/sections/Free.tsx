import { free as copy } from "@/content/copy";
import { Ctas } from "@/components/ui/Ctas";

export function Free({ stars, version }: { stars: number | null; version: string | null }) {
  return (
    <section className="sec free late" id="download" aria-labelledby="free-h">
      <div className="wrap inner">
        <p className="big" aria-hidden="true">
          {copy.big}
        </p>
        <h2 className="h2" id="free-h" data-reveal>
          {copy.h2}
        </h2>
        <p className="lede">{copy.body}</p>
        <div>
          <Ctas stars={stars} where="free" caption={version ? `${copy.needs} Version ${version}.` : copy.needs} />
        </div>
      </div>
    </section>
  );
}
