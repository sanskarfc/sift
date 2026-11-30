import shots from "@/content/shots.json";

type Entry = { w: number; h: number; avif: [string, number][]; webp: [string, number][]; ph: string };
const M = shots as unknown as Record<string, Partial<Record<"light" | "dark", Entry>>>;

/** A real app capture: AVIF with WebP fallback, lazy, blurred placeholder, swapped with the theme (spec §5.6). */
export function Shot({ id, alt, sizes, mobile }: { id: string; alt: string; sizes: string; mobile?: string }) {
  const set = M[id];
  if (!set) return null;
  return (
    <>
      {(["light", "dark"] as const).map((t) => {
        const e = set[t] ?? set.light!;
        const m = mobile ? (M[mobile]?.[t] ?? M[mobile]?.light) : undefined;
        const src = (l: [string, number][]) => l.map(([u, w]) => `${u} ${w}w`).join(", ");
        return (
          <picture key={t} className={`shot shot-${t}`} style={{ backgroundImage: `url(${e.ph})` }}>
            {m && <source media="(max-width: 767px)" type="image/avif" srcSet={src(m.avif)} sizes="100vw" />}
            {m && <source media="(max-width: 767px)" type="image/webp" srcSet={src(m.webp)} sizes="100vw" />}
            <source type="image/avif" srcSet={src(e.avif)} sizes={sizes} />
            <img
              src={e.webp[Math.min(1, e.webp.length - 1)][0]}
              srcSet={src(e.webp)}
              sizes={sizes}
              width={e.w}
              height={e.h}
              alt={alt}
              loading="lazy"
              decoding="async"
            />
          </picture>
        );
      })}
    </>
  );
}
