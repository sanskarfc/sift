import { clean as copy } from "@/content/copy";
import { Head } from "./Head";
import { Icon } from "@/components/ui/Icon";

/** Cleanup and Tidy, drawn at rest (spec §5.5c). No script: both are review screens where nothing has moved yet. */
export function Clean() {
  const c = copy.cleanup;
  const t = copy.tidy;
  return (
    <section className="sec" id="cleanup" aria-labelledby="cleanup-h">
      <div className="wrap">
        <Head id="cleanup-h" eyebrow={copy.eyebrow} h2={copy.h2} lede={copy.lede} />
        <div className="clean">
          <div className="clean-card card" role="img" aria-label={`Cleanup, similar photos. ${c.set}: ${c.shots.map((s) => `${s.name}, ${s.keep ? c.best + ", " : ""}${s.reason}`).join("; ")}. ${c.foot}.`}>
            <p className="eyebrow">{c.label}</p>
            <div className="finders">
              {c.finders.map((f, i) => (
                <span key={f} className={i === c.finders.length - 1 ? "on" : undefined}>
                  {f}
                </span>
              ))}
            </div>
            <div className="shots">
              <p className="h3">{c.set}</p>
              {c.shots.map((s, i) => (
                <div key={s.name} className={"shot-row" + (s.keep ? " keep" : "")}>
                  <span className={"box" + (s.keep ? "" : " on")}>{!s.keep && <Icon name="check" />}</span>
                  <span className={"ph-img v" + i} />
                  <span className="meta">
                    <span className="mono">{s.name}</span>
                    <span className="caption">
                      {s.keep && <b>{c.best}</b>}
                      {s.reason}
                    </span>
                  </span>
                  <span className={s.keep ? "kept" : "caption tab"}>{s.keep ? c.keep : s.size}</span>
                </div>
              ))}
            </div>
            <p className="clean-foot caption">
              <span>{c.foot}</span>
              <span className="segd">
                {c.actions.map((a, i) => (
                  <span key={a} className={i === 1 ? "on" : undefined}>
                    {a}
                  </span>
                ))}
              </span>
            </p>
          </div>
          <div
            className="clean-card card"
            role="img"
            aria-label={`Tidy. ${t.count} into ${t.group}: ${t.members.map((m) => m.name + (m.repo ? " (git repository)" : "")).join(", ")}. ${t.reason} ${t.suggested.chip}, not selected: ${t.suggested.group} ${t.suggested.members.join(", ")}. ${t.suggested.reason} ${t.left}: ${t.others.join(", ")}. ${t.foot}.`}
          >
            <p className="eyebrow">{t.label}</p>
            <div className="shelf">
              <p className="shelf-h">
                <span className="box on">
                  <Icon name="check" />
                </span>
                <span className="mono">{t.group}</span>
                <span className="caption">{t.count}</span>
              </p>
              <div className="tiles">
                {t.members.map((m) => (
                  <span key={m.name} className="ftile">
                    <Icon name="folder" />
                    {m.name}
                    {m.repo && <Icon name="branch" className="icon repo" />}
                  </span>
                ))}
              </div>
              <p className="caption">{t.reason}</p>
            </div>
            <div className="shelf">
              <p className="shelf-h">
                <span className="box" />
                <span className="mono">{t.suggested.group}</span>
                <span className="sugg">{t.suggested.chip}</span>
                <span className="caption">{t.suggested.count}</span>
              </p>
              <div className="tiles">
                {t.suggested.members.map((m) => (
                  <span key={m} className="ftile">
                    <Icon name="folder" />
                    {m}
                  </span>
                ))}
              </div>
              <p className="caption">{t.suggested.reason}</p>
            </div>
            <p className="eyebrow left">{t.left}</p>
            <div className="tiles">
              {t.others.map((o) => (
                <span key={o} className="ftile dim">
                  <Icon name="folder" />
                  {o}
                </span>
              ))}
            </div>
            <p className="clean-foot caption">
              <span>{t.foot}</span>
              <span className="repo-key">
                <Icon name="branch" /> {t.repo}
              </span>
            </p>
          </div>
        </div>
        <ul className="more three">
          {copy.notes.map((n) => (
            <li key={n.title}>
              <h3 className="h3">{n.title}</h3>
              <p>{n.body}</p>
            </li>
          ))}
        </ul>
      </div>
    </section>
  );
}
