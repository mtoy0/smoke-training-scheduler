import type { Metadata } from "next";
import { Suspense } from "react";
import Link from "next/link";
import { NeonSign } from "@/components/neon-sign";
import { AppNav } from "@/components/app-nav";
import { requireUser } from "@/lib/mfa";
import { signOut } from "./actions";

export const metadata: Metadata = { title: "My account | The Smoke Training" };

export default function AccountPage() {
  return (
    <main className="flex flex-1 flex-col items-center gap-8 px-5 pb-12 pt-10">
      <NeonSign size="sm" />
      <Suspense fallback={<p className="text-zinc-400">Loading your account…</p>}>
        <AccountDetails />
      </Suspense>
    </main>
  );
}

async function AccountDetails() {
  // Checks the session with Supabase Auth, enforces two-step login for
  // trainer/operator, and reads the profile (RLS: own row only).
  const { user, profile, mfa } = await requireUser("/account");
  const isStaff = profile?.role === "trainer" || profile?.role === "operator";

  return (
    <>
    <AppNav role={profile?.role} />
    <div className="flex w-full max-w-md flex-col gap-5 rounded-lg border border-white/10 bg-black/70 p-6 md:p-7">
      <h1 className="font-display text-5xl leading-none tracking-wide">
        Welcome, <span className="text-ember">{profile?.full_name ?? "fighter"}</span>
      </h1>
      {/* Clients see only their name. Staff keep the details below because
          they must use two-step login and may need to manage it. */}
      {isStaff && (
        <dl className="grid grid-cols-[auto_1fr] gap-x-4 gap-y-1 text-sm">
          <dt className="text-zinc-500">Email</dt>
          <dd>{user.email}</dd>
          <dt className="text-zinc-500">Role</dt>
          <dd>{profile?.role ?? "unknown"}</dd>
          <dt className="text-zinc-500">Two-step login</dt>
          <dd>
            {mfa.hasFactor ? "On" : "Off"}{" "}
            <Link href="/account/security" className="text-zinc-400 underline-offset-4 hover:text-white hover:underline">
              {mfa.hasFactor ? "(manage)" : "(turn on)"}
            </Link>
          </dd>
        </dl>
      )}
      <form action={signOut}>
        <button
          type="submit"
          className="rounded-md border border-white/20 px-4 py-2 text-sm transition hover:border-white/40"
        >
          Sign out
        </button>
      </form>
    </div>
    </>
  );
}
