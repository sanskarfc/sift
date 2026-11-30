/**
 * Phones and tablets are marked before first paint (spec §6.1) so the right call to action is the first one drawn.
 * iPadOS reports a Mac user agent, so a "Mac" with a touch screen counts as a tablet. No Mac has one.
 */
export const DEVICE_SCRIPT = `var n=navigator,u=n.userAgent;if(/iPhone|iPad|iPod|Android/.test(u)||(/Mac/.test(u)&&n.maxTouchPoints>1))document.documentElement.dataset.device="touch"`;

export const isTouchDevice = () => document.documentElement.dataset.device === "touch";

export const SEND_METHODS = ["share", "copy", "email"] as const;
export type SendMethod = (typeof SEND_METHODS)[number];

/** The method a Mac visitor used on their phone to get here, read from ?via=. */
export function arrivedVia(): SendMethod | null {
  const v = new URLSearchParams(location.search).get("via") as SendMethod | null;
  return v && SEND_METHODS.includes(v) && !isTouchDevice() ? v : null;
}
