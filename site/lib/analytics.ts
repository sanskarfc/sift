/**
 * Website analytics (owner decision, overrides spec §9 "no analytics"). PostHog loads only when
 * NEXT_PUBLIC_POSTHOG_KEY is set and the visitor has not turned on Do Not Track, after first paint and idle.
 * Events fired before it loads are queued; with no key they are dropped.
 */
type Props = Record<string, string | number | boolean>;
type PH = { capture: (e: string, p?: Props) => void };

const KEY = process.env.NEXT_PUBLIC_POSTHOG_KEY;
// Events go through this site's own /ingest path (vercel.json rewrites to PostHog), so ad blockers don't drop them.
const HOST = process.env.NEXT_PUBLIC_POSTHOG_HOST || "/ingest";

let ph: PH | null = null;
let queue: [string, Props | undefined][] = [];
let started = false;

export const analyticsEnabled = () => {
  if (!KEY || typeof window === "undefined") return false;
  const n = navigator as Navigator & { msDoNotTrack?: string };
  const w = window as Window & { doNotTrack?: string };
  const dnt = n.doNotTrack ?? w.doNotTrack ?? n.msDoNotTrack;
  return !(dnt === "1" || dnt === "yes");
};

export function track(event: string, props?: Props) {
  if (ph) ph.capture(event, props);
  else if (analyticsEnabled() && queue.length < 50) queue.push([event, props]);
}

export function startAnalytics() {
  if (started || !analyticsEnabled()) return;
  started = true;
  const load = () =>
    import("posthog-js").then(({ default: posthog }) => {
      posthog.init(KEY!, {
        api_host: HOST,
        ui_host: "https://us.posthog.com",
        person_profiles: "identified_only",
        autocapture: true,
        capture_pageview: true,
        respect_dnt: true,
        persistence: "memory",
        disable_session_recording: true,
        disable_surveys: true,
      });
      ph = posthog;
      queue.forEach(([e, p]) => posthog.capture(e, p));
      queue = [];
    });
  const idle = (cb: () => void) =>
    "requestIdleCallback" in window ? (window as Window & { requestIdleCallback: (f: () => void, o?: object) => void }).requestIdleCallback(cb, { timeout: 4000 }) : setTimeout(cb, 2000);
  if (document.readyState === "complete") idle(load);
  else window.addEventListener("load", () => idle(load), { once: true });
}
