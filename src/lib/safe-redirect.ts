// Only allow redirects to paths on this site, e.g. "/account".
// Blocks open redirects like "https://evil.com" or "//evil.com"
// being smuggled in through a ?next= parameter.
export function safeNextPath(next: string | null | undefined, fallback = "/account"): string {
  if (!next) return fallback;
  if (!next.startsWith("/") || next.startsWith("//") || next.startsWith("/\\")) {
    return fallback;
  }
  return next;
}
