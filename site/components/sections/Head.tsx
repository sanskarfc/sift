export function Head({ id, eyebrow, h2, lede, center }: { id: string; eyebrow: string; h2: string; lede?: string; center?: boolean }) {
  return (
    <div className={"head" + (center ? " center" : "")} data-reveal>
      <p className="eyebrow">{eyebrow}</p>
      <h2 className="h2" id={id}>
        {h2}
      </h2>
      {lede && <p className="lede">{lede}</p>}
    </div>
  );
}
