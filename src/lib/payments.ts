// Venmo and Apple Pay (Apple Cash) payment options (ADR-027). The
// database enforces the same formats; these copies make sure the app
// only ever builds links from valid values.

// Venmo: 5-30 letters, numbers, "-" or "_". Stored without the "@".
export const VENMO_USERNAME = /^[A-Za-z0-9_-]{5,30}$/;

// "@thesmoke2022", " thesmoke2022 ", "venmo.com/u/thesmoke2022" -> "thesmoke2022";
// blank -> null; invalid -> undefined.
export function normalizeVenmo(input: string): string | null | undefined {
  let v = input.trim();
  if (v === "") return null;
  v = v.replace(/^(https?:\/\/)?(www\.)?venmo\.com\/(u\/)?/i, "").replace(/^@/, "");
  return VENMO_USERNAME.test(v) ? v : undefined;
}

export function venmoUrl(username: string | null | undefined): string | null {
  return username && VENMO_USERNAME.test(username) ? `https://venmo.com/u/${username}` : null;
}

// Apple Cash: a 10-digit US number, stored as digits only.
export const US_PHONE = /^[2-9][0-9]{2}[2-9][0-9]{6}$/;

// "405-458-2214", "(405) 458 2214", "+1 405 458 2214" -> "4054582214";
// blank -> null; invalid -> undefined.
export function normalizePhone(input: string): string | null | undefined {
  if (input.trim() === "") return null;
  let d = input.replace(/\D/g, "");
  if (d.length === 11 && d.startsWith("1")) d = d.slice(1);
  return US_PHONE.test(d) ? d : undefined;
}

export function formatPhone(digits: string | null | undefined): string | null {
  return digits && US_PHONE.test(digits) ? `${digits.slice(0, 3)}-${digits.slice(3, 6)}-${digits.slice(6)}` : null;
}

// Opens Messages to that number, where the client taps + then Apple Cash.
export function appleCashSmsUrl(digits: string | null | undefined): string | null {
  return digits && US_PHONE.test(digits) ? `sms:+1${digits}` : null;
}
