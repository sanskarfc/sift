import { REPO_URL } from "@/content/links";

const API = REPO_URL.replace("https://github.com/", "https://api.github.com/repos/");

/** Star count at build time. Under 50, or on failure, the button shows no number (spec §5.0). */
export async function getStars(): Promise<number | null> {
  try {
    const r = await fetch(API, { headers: { Accept: "application/vnd.github+json" }, next: { revalidate: 3600 } });
    if (!r.ok) return null;
    const j = (await r.json()) as { stargazers_count?: number };
    const n = j.stargazers_count ?? 0;
    return n >= 50 ? n : null;
  } catch {
    return null;
  }
}

/** Latest release tag at build time, without the leading v. */
export async function getVersion(): Promise<string | null> {
  try {
    const r = await fetch(API + "/releases/latest", { headers: { Accept: "application/vnd.github+json" }, next: { revalidate: 3600 } });
    if (!r.ok) return null;
    const j = (await r.json()) as { tag_name?: string };
    return j.tag_name ? j.tag_name.replace(/^v/, "") : null;
  } catch {
    return null;
  }
}
