import "server-only";
import { connection } from "next/server";
import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";

// Roles that MUST use two-factor login. They can see or manage every
// client's data, so a stolen password alone must not be enough.
export const MFA_REQUIRED_ROLES = new Set(["trainer", "operator"]);

// Use on protected pages. Returns the user + profile, or redirects:
// - not signed in                          -> /login
// - has MFA but hasn't entered the code    -> /mfa
// - trainer/operator without MFA set up    -> /account/security (forced setup)
//
// This is the app-level check. Phase 3 also makes the database require
// MFA (aal2) for trainer/operator access, so skipping the UI won't help.
export async function requireUser(path: string, opts: { allowMfaSetup?: boolean } = {}) {
  // Always render per request. Auth checks read the clock (token expiry),
  // which Next.js 16 won't allow while prerendering.
  await connection();
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();
  if (!user) redirect(`/login?next=${encodeURIComponent(path)}`);

  const { data: profile } = await supabase
    .from("profiles")
    .select("full_name, role")
    .eq("id", user.id)
    .single();

  // Factors come from listFactors(), which uses the fresh user record from
  // getUser() above. (The AAL "nextLevel" reads the user cached in the
  // session cookie, which can be stale right after setting up MFA.)
  // currentLevel comes from the signed access token: aal2 = code entered.
  const { data: factors } = await supabase.auth.mfa.listFactors();
  const hasFactor = (factors?.totp?.length ?? 0) > 0;
  const { data: aal } = await supabase.auth.mfa.getAuthenticatorAssuranceLevel();
  const verified = aal?.currentLevel === "aal2";

  if (hasFactor && !verified) redirect(`/mfa?next=${encodeURIComponent(path)}`);

  const mfaRequired = MFA_REQUIRED_ROLES.has(profile?.role ?? "");
  if (mfaRequired && !hasFactor && !opts.allowMfaSetup) {
    redirect("/account/security?required=1");
  }

  return { supabase, user, profile, mfa: { hasFactor, verified, required: mfaRequired } };
}
