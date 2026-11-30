import type { Field } from "@/content/samples";
import { FIELD_LABEL } from "@/content/samples";

/** An evidence phrase on a page: <mark data-field> with its own box and tag, so it survives resize (spec §5.1). */
export function Ev({
  f,
  children,
  dashed,
  below,
  tag = true,
}: {
  f: Field;
  children: React.ReactNode;
  dashed?: boolean;
  below?: boolean;
  tag?: boolean;
}) {
  return (
    <mark className={"ev" + (dashed ? " dashed" : "")} data-f={f} data-field={f}>
      {children}
      <svg aria-hidden="true" focusable="false">
        <rect x="0" y="0" width="100%" height="100%" rx="3" pathLength={1} />
      </svg>
      {tag && (
        <span className={"tag" + (below ? " below" : "")} aria-hidden="true">
          {FIELD_LABEL[f]}
        </span>
      )}
    </mark>
  );
}
