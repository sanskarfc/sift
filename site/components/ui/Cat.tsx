import { Icon } from "./Icon";

export function Cat({ c }: { c: string }) {
  return (
    <span className="cat" data-c={c} aria-hidden="true">
      <Icon name={c === "Inbox" ? "tray" : c} />
    </span>
  );
}

export function Dest({ c, label }: { c: string; label?: string }) {
  return (
    <span className="dest">
      <Cat c={c} />
      {label ?? c}
    </span>
  );
}
