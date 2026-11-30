import { nav, footer } from "@/content/copy";
import { REPO_URL, RELEASES_URL, AGENT_GUIDE_URL, DESIGN_URL, LICENSE_URL } from "@/content/links";
import { Glyph, Icon } from "@/components/ui/Icon";
import { DownloadButton } from "@/components/ui/Download";
import { SendNavButton } from "@/components/ui/SendToMac";
import { ThemeSwitch } from "@/components/ui/Client";

export function Nav({ stars }: { stars: number | null }) {
  return (
    <header className="nav">
      <div className="wrap">
        <a className="brand" href="#top" aria-label="Sift, back to top">
          <Glyph />
          Sift
        </a>
        <nav className="nav-links" aria-label="Sections">
          {nav.links.map((l) => (
            <a key={l.href} href={l.href}>
              {l.label}
            </a>
          ))}
        </nav>
        <div className="nav-right">
          <a className="star-pill" href={REPO_URL} aria-label={stars !== null ? `Star on GitHub, ${stars} stars` : "Star on GitHub"}>
            <Icon name="github" width={15} height={15} />
            {stars !== null ? stars.toLocaleString("en-US") : nav.star}
          </a>
          <span className="nav-cta" data-hide="">
            <span className="on-mac">
              <DownloadButton where="nav" small label={nav.download} />
            </span>
            <span className="on-touch">
              <SendNavButton />
            </span>
          </span>
        </div>
      </div>
    </header>
  );
}

export function Footer() {
  const links = [REPO_URL, RELEASES_URL, AGENT_GUIDE_URL, "/llms.txt", DESIGN_URL, LICENSE_URL];
  return (
    <footer className="site-foot">
      <div className="wrap">
        <div className="r1">
          <a className="brand" href="#top" style={{ fontSize: 15 }}>
            <Glyph />
            Sift
          </a>
          <nav aria-label="Footer">
            {footer.links.map((l, i) => (
              <a key={l} href={links[i]}>
                {l}
              </a>
            ))}
          </nav>
        </div>
        <div className="r2">
          <div style={{ display: "grid", gap: 4 }}>
            <p>{footer.credit}</p>
            <p>{footer.noTracking}</p>
          </div>
          <ThemeSwitch />
        </div>
      </div>
    </footer>
  );
}
