// Cash App payment link (ADR-025). The database enforces the same format;
// this copy keeps the app from ever building a link from anything else.
export const CASHTAG = /^\$(?=[A-Za-z0-9]*[A-Za-z])[A-Za-z0-9]{1,20}$/;

// "dboy2022", " $dboy2022 " -> "$dboy2022"; blank -> null; bad -> undefined.
export function normalizeCashtag(input: string): string | null | undefined {
  const raw = input.trim();
  if (raw === "") return null;
  const tag = raw.startsWith("$") ? raw : `$${raw}`;
  return CASHTAG.test(tag) ? tag : undefined;
}

export function cashAppUrl(tag: string | null | undefined): string | null {
  return tag && CASHTAG.test(tag) ? `https://cash.app/${tag}` : null;
}
