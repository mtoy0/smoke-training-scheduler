// All times are stored in UTC and shown in the gym's time zone.
export const GYM_TZ = "America/Chicago";

export function formatSlot(startsAt: string, endsAt: string): { day: string; time: string } {
  const start = new Date(startsAt);
  const end = new Date(endsAt);
  const day = new Intl.DateTimeFormat("en-US", {
    timeZone: GYM_TZ,
    weekday: "short",
    month: "short",
    day: "numeric",
  }).format(start);
  const t = new Intl.DateTimeFormat("en-US", { timeZone: GYM_TZ, hour: "numeric", minute: "2-digit" });
  return { day, time: `${t.format(start)} – ${t.format(end)}` };
}

// Offset (ms) between the gym time zone and UTC at a given instant.
function tzOffsetMs(at: Date): number {
  const parts = new Intl.DateTimeFormat("en-US", {
    timeZone: GYM_TZ,
    hourCycle: "h23",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
    second: "2-digit",
  }).formatToParts(at);
  const get = (t: string) => Number(parts.find((p) => p.type === t)?.value);
  const asUtc = Date.UTC(get("year"), get("month") - 1, get("day"), get("hour"), get("minute"), get("second"));
  return asUtc - at.getTime();
}

// "2026-12-05" + "17:30" in gym time -> UTC Date. Returns null if invalid.
export function gymLocalToUtc(date: string, time: string): Date | null {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(date);
  const n = /^(\d{2}):(\d{2})$/.exec(time);
  if (!m || !n) return null;
  const guess = Date.UTC(+m[1], +m[2] - 1, +m[3], +n[1], +n[2]);
  if (Number.isNaN(guess)) return null;
  // Two passes handle DST changes.
  let utc = guess - tzOffsetMs(new Date(guess));
  utc = guess - tzOffsetMs(new Date(utc));
  return new Date(utc);
}

export const TWELVE_HOURS_MS = 12 * 60 * 60 * 1000;

// Current time for a request-time server render (pages call connection()
// first via requireUser, so this is evaluated per request, not prerendered).
export function requestNow(): number {
  return Date.now();
}
