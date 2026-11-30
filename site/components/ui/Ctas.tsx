import { hero, cta } from "@/content/copy";
import { BREW_CMD, BUILD_URL, REPO_URL, SHOW_BREW } from "@/content/links";
import { DownloadButton, CtaCaption } from "./Download";
import { SendToMac } from "./SendToMac";
import { CopyButton } from "./CopyButton";
import { Icon } from "./Icon";

export function StarButton({ stars }: { stars: number | null }) {
  return (
    <a className="btn btn-secondary" href={REPO_URL}>
      <Icon name="github" width={17} height={17} />
      {hero.secondary}
      {stars !== null && <span className="count">{stars.toLocaleString("en-US")}</span>}
    </a>
  );
}

export function Ctas({ stars, where, caption = hero.caption }: { stars: number | null; where: string; caption?: string }) {
  return (
    <>
      <div className="cta-block" id={where === "hero" ? "hero-cta" : undefined}>
        <div className="ctas on-mac">
          <DownloadButton where={where} />
          <StarButton stars={stars} />
        </div>
        <SendToMac where={where}>{where !== "hero" && <StarButton stars={stars} />}</SendToMac>
      </div>
      <div className="cta-meta">
        {SHOW_BREW && (
          <div className="copy-pill card">
            <span>
              <span className="dollar">$ </span>
              {BREW_CMD}
            </span>
            <CopyButton text={BREW_CMD} label="Copy the Homebrew command" />
          </div>
        )}
        <div className="on-mac">
          <CtaCaption where={where} text={caption} />
        </div>
        <p className="caption">
          {cta.requirements} · <a href={BUILD_URL}>{cta.otherWays}</a>
        </p>
      </div>
    </>
  );
}
