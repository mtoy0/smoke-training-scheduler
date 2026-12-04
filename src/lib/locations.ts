// Gym locations (ADR-026). The database enforces the same limits; these
// copies give friendly messages before a request is sent.
export type Gym = { id: string; name: string; address: string | null; active: boolean };

export const GYM_NAME_MAX = 60;
export const GYM_ADDRESS_MAX = 200;

// Trim and collapse inner spaces. Returns null if empty or too long.
export function cleanGymName(input: string): string | null {
  const v = input.replace(/\s+/g, " ").trim();
  return v.length >= 1 && v.length <= GYM_NAME_MAX ? v : null;
}

// Blank -> null (no address). Too long -> undefined (invalid).
export function cleanGymAddress(input: string): string | null | undefined {
  const v = input.replace(/\s+/g, " ").trim();
  if (v === "") return null;
  return v.length <= GYM_ADDRESS_MAX ? v : undefined;
}

// Directions link. Built only from the stored address, URL-encoded, and
// always to Google Maps, so a gym address can't become any other link.
export function mapsUrl(address: string | null | undefined): string | null {
  return address ? `https://www.google.com/maps/search/?api=1&query=${encodeURIComponent(address)}` : null;
}
