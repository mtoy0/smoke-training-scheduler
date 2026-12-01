// Central place for public config. Fails fast if .env.local is missing a value.
function required(name: string, value: string | undefined): string {
  if (!value) {
    throw new Error(`Missing environment variable ${name}. See .env.example.`);
  }
  return value;
}

// NEXT_PUBLIC_ values must be referenced literally so Next.js can inline them.
export const SUPABASE_URL = required(
  "NEXT_PUBLIC_SUPABASE_URL",
  process.env.NEXT_PUBLIC_SUPABASE_URL,
);
export const SUPABASE_PUBLISHABLE_KEY = required(
  "NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY",
  process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY,
);
export const TURNSTILE_SITE_KEY = required(
  "NEXT_PUBLIC_TURNSTILE_SITE_KEY",
  process.env.NEXT_PUBLIC_TURNSTILE_SITE_KEY,
);
