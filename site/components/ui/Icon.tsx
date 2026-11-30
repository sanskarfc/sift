import type { SVGProps } from "react";

/** One inline sprite of glyphs drawn to match the SF Symbols the app uses (not Apple's files). */

const S = { fill: "none", stroke: "currentColor", strokeWidth: 1.7, strokeLinecap: "round", strokeLinejoin: "round" } as const;

const glyphs: Record<string, React.ReactNode> = {
  apple: (
    <path
      fill="currentColor"
      d="M16.4 12.6c0-2.3 1.9-3.4 2-3.5-1.1-1.6-2.8-1.8-3.4-1.8-1.4-.1-2.8.9-3.5.9-.7 0-1.8-.9-3-.8-1.5 0-3 .9-3.8 2.3-1.6 2.8-.4 7 1.2 9.3.8 1.1 1.7 2.4 2.9 2.3 1.2 0 1.6-.7 3-.7s1.8.7 3 .7c1.3 0 2.1-1.1 2.8-2.3.9-1.3 1.3-2.6 1.3-2.6s-2.5-1-2.5-3.8ZM14.1 5.8c.6-.8 1.1-1.8 1-2.9-.9 0-2.1.6-2.7 1.4-.6.7-1.1 1.8-1 2.8 1 .1 2.1-.5 2.7-1.3Z"
    />
  ),
  github: (
    <path
      fill="currentColor"
      d="M12 2.5a9.5 9.5 0 0 0-3 18.5c.5.1.7-.2.7-.5v-1.7c-2.6.6-3.2-1.2-3.2-1.2-.4-1.1-1-1.4-1-1.4-.9-.6 0-.6 0-.6 1 .1 1.5 1 1.5 1 .9 1.5 2.3 1 2.8.8.1-.6.4-1 .6-1.3-2.1-.2-4.3-1-4.3-4.7 0-1 .4-1.9 1-2.6-.1-.2-.4-1.2.1-2.5 0 0 .8-.3 2.6 1a9 9 0 0 1 4.8 0c1.8-1.3 2.6-1 2.6-1 .5 1.3.2 2.3.1 2.5.6.7 1 1.5 1 2.6 0 3.7-2.2 4.5-4.3 4.7.3.3.6.9.6 1.8v2.7c0 .3.2.6.7.5A9.5 9.5 0 0 0 12 2.5Z"
    />
  ),
  star: <path {...S} d="m12 3.6 2.6 5.3 5.8.8-4.2 4.1 1 5.8-5.2-2.7-5.2 2.7 1-5.8-4.2-4.1 5.8-.8L12 3.6Z" />,
  copy: (
    <g {...S}>
      <rect x="8.5" y="8.5" width="11" height="11" rx="2.2" />
      <path d="M15.5 8.5V6.7a2.2 2.2 0 0 0-2.2-2.2H6.7a2.2 2.2 0 0 0-2.2 2.2v6.6a2.2 2.2 0 0 0 2.2 2.2h1.8" />
    </g>
  ),
  check: <path {...S} strokeWidth={2} d="m5 12.5 4.5 4.5L19 7.5" />,
  chevron: <path {...S} strokeWidth={2} d="m9 5.5 6.5 6.5L9 18.5" />,
  chevdown: <path {...S} strokeWidth={2} d="m5.5 9 6.5 6.5L18.5 9" />,
  x: <path {...S} strokeWidth={2} d="M6.5 6.5l11 11M17.5 6.5l-11 11" />,
  lens: (
    <g {...S}>
      <circle cx="10.5" cy="10.5" r="6" />
      <path d="m15 15 5 5" />
    </g>
  ),
  tray: (
    <g {...S}>
      <path d="M3.5 13.5 6 5.8A1.8 1.8 0 0 1 7.7 4.5h8.6A1.8 1.8 0 0 1 18 5.8l2.5 7.7v4.3a1.8 1.8 0 0 1-1.8 1.8H5.3a1.8 1.8 0 0 1-1.8-1.8v-4.3Z" />
      <path d="M3.5 13.5h4.6a3.9 3.9 0 0 0 7.8 0h4.6" />
    </g>
  ),
  minus: (
    <g {...S}>
      <circle cx="12" cy="12" r="8.5" />
      <path d="M8 12h8" />
    </g>
  ),
  bolt: <path fill="currentColor" d="M13.2 2.8 5.6 13.2h5.2l-1.3 8 7.9-10.6h-5.3l1.1-7.8Z" />,
  folder: <path {...S} d="M3.5 7.2c0-1 .8-1.7 1.7-1.7h4l2 2.2h7.6c1 0 1.7.8 1.7 1.7v7.9c0 1-.8 1.7-1.7 1.7H5.2c-1 0-1.7-.8-1.7-1.7V7.2Z" />,
  Finance: (
    <g {...S}>
      <rect x="3" y="6.5" width="18" height="11" rx="1.8" />
      <circle cx="12" cy="12" r="2.4" />
      <path d="M6.2 9.5v5M17.8 9.5v5" />
    </g>
  ),
  Travel: (
    <path
      fill="currentColor"
      d="M21 13.2v-1.6l-7.4-4.4V3.4c0-.9-.7-1.6-1.6-1.6s-1.6.7-1.6 1.6v3.8L3 11.6v1.6l7.4-2.2v4.6l-2 1.4v1.4l3.6-1 3.6 1v-1.4l-2-1.4V11l7.4 2.2Z"
    />
  ),
  Work: (
    <g {...S}>
      <rect x="3.5" y="7" width="17" height="12" rx="2" />
      <path d="M9 7V5.6c0-.6.5-1.1 1.1-1.1h3.8c.6 0 1.1.5 1.1 1.1V7M3.5 12h17" />
    </g>
  ),
  Personal: (
    <g {...S}>
      <rect x="3" y="5" width="18" height="14" rx="2" />
      <circle cx="8.8" cy="10.6" r="1.9" />
      <path d="M5.8 16c.5-1.6 1.6-2.4 3-2.4s2.5.8 3 2.4M14 10h4M14 13.5h4" />
    </g>
  ),
  Screenshots: (
    <g {...S}>
      <path d="M4 8V6a2 2 0 0 1 2-2h2M16 4h2a2 2 0 0 1 2 2v2M20 16v2a2 2 0 0 1-2 2h-2M8 20H6a2 2 0 0 1-2-2v-2" />
      <circle cx="12" cy="12" r="3.2" />
    </g>
  ),
  Photos: (
    <g {...S}>
      <rect x="3.5" y="5" width="17" height="14" rx="2" />
      <circle cx="9" cy="10" r="1.6" />
      <path d="m4 17 4.6-4.4 3.4 3 3.2-3.4L20 17" />
    </g>
  ),
  Audio: <path {...S} d="M4 12h0M7 9v6M10 5.5v13M13 8v8M16 10v4M19 11.5v1" />,
  Installers: (
    <g {...S}>
      <path d="M12 3.5 19.5 7.6v8.8L12 20.5l-7.5-4.1V7.6L12 3.5Z" />
      <path d="m4.5 7.6 7.5 4.2 7.5-4.2M12 11.8v8.7M8.2 5.6l7.5 4.1" />
    </g>
  ),
  arrow: <path {...S} d="M7.5 16.5 16.5 7.5M9 7.5h7.5V15" />,
  plus: (
    <g {...S}>
      <circle cx="12" cy="12" r="8.5" />
      <path d="M12 8v8M8 12h8" />
    </g>
  ),
  ask: (
    <g {...S}>
      <path d="M5.3 4.5h13.4c1 0 1.8.8 1.8 1.8v8.4c0 1-.8 1.8-1.8 1.8H12l-4.5 3.5v-3.5H5.3c-1 0-1.8-.8-1.8-1.8V6.3c0-1 .8-1.8 1.8-1.8Z" />
      <path d="M10 8.9a2.1 2.1 0 1 1 3 1.9c-.6.3-1 .7-1 1.3" />
      <path d="M12 13.9v.1" strokeWidth={2.2} />
    </g>
  ),
  branch: (
    <g {...S}>
      <circle cx="7" cy="5.5" r="2" />
      <circle cx="17" cy="5.5" r="2" />
      <circle cx="12" cy="18.5" r="2" />
      <path d="M7 7.5c0 4 5 3.5 5 9M17 7.5c0 4-5 3.5-5 9" />
    </g>
  ),
  undo: <path {...S} d="M9 14 4.5 9.5 9 5M4.5 9.5h10a5 5 0 0 1 0 10H11" />,
  share: (
    <g {...S}>
      <path d="M12 14.5V3.5M8 7.2l4-3.7 4 3.7" />
      <path d="M8.5 10H7a2 2 0 0 0-2 2v6.5a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V12a2 2 0 0 0-2-2h-1.5" />
    </g>
  ),
};

export type IconName = keyof typeof glyphs;

export function Sprite() {
  return (
    <svg width="0" height="0" style={{ position: "absolute" }} aria-hidden="true" focusable="false">
      {Object.entries(glyphs).map(([id, g]) => (
        <symbol key={id} id={`i-${id}`} viewBox="0 0 24 24">
          {g}
        </symbol>
      ))}
    </svg>
  );
}

export function Icon({ name, ...p }: { name: string } & SVGProps<SVGSVGElement>) {
  return (
    <svg className="icon" aria-hidden="true" focusable="false" {...p}>
      <use href={`#i-${name}`} />
    </svg>
  );
}

/** The menu bar glyph (app DESIGN.md §7), 18 × 18, currentColor. */
export function Glyph(p: SVGProps<SVGSVGElement>) {
  return (
    <svg viewBox="0 0 18 18" fill="currentColor" aria-hidden="true" focusable="false" {...p}>
      <circle cx="4.5" cy="3.5" r="1.4" />
      <circle cx="9" cy="4.5" r="1.4" />
      <circle cx="13.5" cy="3" r="1.4" />
      <rect x="2" y="7.25" width="14" height="1.5" rx=".75" />
      <rect x="3" y="10.4" width="12" height="2.2" rx="1.1" />
      <rect x="3" y="13.9" width="8" height="2.2" rx="1.1" />
    </svg>
  );
}
