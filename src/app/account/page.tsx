import type { Metadata } from "next";
import { Suspense } from "react";
import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { NeonSign } from "@/components/neon-sign";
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
  const supabase = await createClient();

  // getUser() checks the session with Supabase Auth, so a forged or
  // revoked session cookie is rejected.
  const {
    data: { user },
  } = await supabase.auth.getUser();
  if (!user) redirect("/login?next=/account");

  // RLS only lets a user read their own profile row.
  const { data: profile } = await supabase
    .from("profiles")
    .select("full_name, role")
    .eq("id", user.id)
    .single();

  return (
    <div className="flex w-full max-w-md flex-col gap-5 rounded-lg border border-white/10 bg-black/70 p-6 md:p-7">
      <h1 className="font-display text-5xl leading-none tracking-wide">
        Welcome, <span className="text-ember">{profile?.full_name ?? "fighter"}</span>
      </h1>
      <dl className="grid grid-cols-[auto_1fr] gap-x-4 gap-y-1 text-sm">
        <dt className="text-zinc-500">Email</dt>
        <dd>{user.email}</dd>
        <dt className="text-zinc-500">Role</dt>
        <dd>{profile?.role ?? "unknown"}</dd>
      </dl>
      <form action={signOut}>
        <button
          type="submit"
          className="rounded-md border border-white/20 px-4 py-2 text-sm transition hover:border-white/40"
        >
          Sign out
        </button>
      </form>
    </div>
  );
}
