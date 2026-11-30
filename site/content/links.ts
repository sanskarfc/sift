export const REPO_URL = "https://github.com/sanskarfc/sift";
export const DOWNLOAD_URL = "https://github.com/sanskarfc/sift/releases/latest/download/Sift.dmg";
export const BREW_CMD = "brew install --cask sift";
/** Hidden until the Homebrew cask exists (spec §6). */
export const SHOW_BREW = false;
/** Set NEXT_PUBLIC_SITE_URL in Vercel once the domain is chosen. */
export const SITE_URL = (process.env.NEXT_PUBLIC_SITE_URL ?? "https://siftfiles.vercel.app").replace(/\/$/, "");
export const BLOB = `${REPO_URL}/blob/main/`;
export const ISSUES_NEW = `${REPO_URL}/issues/new`;
export const RELEASES_URL = `${REPO_URL}/releases`;
export const AGENT_GUIDE_URL = `${BLOB}docs/agents.md`;
export const SKILL_URL = `${BLOB}skills/sift/SKILL.md`;
export const DESIGN_URL = `${BLOB}DESIGN.md`;
export const LICENSE_URL = `${BLOB}LICENSE`;
export const BUILD_URL = `${REPO_URL}#build`;
