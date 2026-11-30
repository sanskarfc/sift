/** The app's four springs as CSS linear() easings (spec §3.4). Mirrors the tokens in globals.css for WAAPI calls. */

export const E = {
  snap: "linear(0, .04, .134, .252, .377, .496, .603, .695, .771, .833, .882, .919, .947, .967, .981, .991, .998, 1.002, 1.004, 1.005, 1.005, 1.005, 1.004, 1.004, 1)",
  glide: "linear(0, .04, .134, .254, .381, .502, .61, .704, .781, .844, .892, .929, .956, .976, .989, .998, 1.003, 1.006, 1.007, 1.008, 1.007, 1.006, 1.006, 1.005, 1)",
  fly: "linear(0, .044, .148, .279, .415, .544, .657, .753, .83, .889, .934, .966, .988, 1.002, 1.01, 1.014, 1.015, 1.015, 1.013, 1.011, 1.009, 1.007, 1.005, 1.004, 1)",
  settle: "linear(0, .073, .242, .444, .64, .805, .929, 1.013, 1.061, 1.081, 1.082, 1.072, 1.056, 1.039, 1.024, 1.011, 1.002, .997, .994, .993, .993, .995, .996, .997, 1)",
  fade: "ease-out",
  out: "ease-out",
  linear: "linear",
} as const;

export const D = { snap: 330, glide: 530, fly: 680, settle: 800, fade: 180, reduced: 200 } as const;

export const reduced = () =>
  typeof matchMedia !== "undefined" && matchMedia("(prefers-reduced-motion: reduce)").matches;

/** Supports linear() easing? Older engines throw on it; fall back to a cubic that feels similar. */
let linearOK: boolean | null = null;
function ease(e: string) {
  if (!e.startsWith("linear(")) return e;
  if (linearOK === null) {
    try {
      document.createElement("div").animate([{ opacity: 1 }, { opacity: 1 }], { duration: 1, easing: E.snap }).cancel();
      linearOK = true;
    } catch {
      linearOK = false;
    }
  }
  return linearOK ? e : "cubic-bezier(.2,.9,.25,1.05)";
}

export type Anim = Animation;

/** el.animate with token easing, fill both, and safe no-op when the element is gone. */
export function anim(
  el: Element | null | undefined,
  frames: Keyframe[] | PropertyIndexedKeyframes,
  o: { d: number; e?: keyof typeof E; delay?: number; fill?: FillMode; pseudo?: string },
): Animation | null {
  if (!el || !(el as HTMLElement).animate) return null;
  return (el as HTMLElement).animate(frames, {
    duration: o.d,
    easing: ease(E[o.e ?? "glide"]),
    delay: o.delay ?? 0,
    fill: o.fill ?? "both",
    ...(o.pseudo ? { pseudoElement: o.pseudo } : {}),
  } as KeyframeAnimationOptions);
}

/** Twelve keyframes along a quadratic curve whose control point sits `lift` px above the midpoint (spec §5.2). */
export function curve(
  from: { x: number; y: number },
  to: { x: number; y: number },
  o: { lift?: number; rot?: number; endScale?: number; startScale?: number } = {},
): Keyframe[] {
  const lift = o.lift ?? 80;
  const c = { x: (from.x + to.x) / 2, y: Math.min(from.y, to.y) - lift };
  const frames: Keyframe[] = [];
  const N = 12;
  for (let i = 0; i < N; i++) {
    const t = i / (N - 1);
    const x = (1 - t) ** 2 * from.x + 2 * (1 - t) * t * c.x + t * t * to.x;
    const y = (1 - t) ** 2 * from.y + 2 * (1 - t) * t * c.y + t * t * to.y;
    const s = (o.startScale ?? 1.08) + ((o.endScale ?? 0.3) - (o.startScale ?? 1.08)) * t;
    const r = (o.rot ?? 0) * t;
    frames.push({
      offset: t,
      transform: `translate(${x - from.x}px, ${y - from.y}px) scale(${s}) rotate(${r}deg)`,
      opacity: t <= 0.85 ? 1 : 1 - (t - 0.85) / 0.15,
    });
  }
  return frames;
}

export const wait = (ms: number) => new Promise<void>((r) => setTimeout(r, ms));
