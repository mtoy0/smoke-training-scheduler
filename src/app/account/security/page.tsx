import type { Metadata } from "next";
import { Suspense } from "react";
import Link from "next/link";
import { NeonSign } from "@/components/neon-sign";
import { requireUser } from "@/lib/mfa";
import { EnrollForm } from "./enroll-form";

export const metadata: Metadata = { title: "Security | The Smoke Training" };

export default function SecurityPage({ searchParams }: PageProps<"/account/security">) {
  return (
    <main className="flex flex-1 flex-col items-center px-5 pb-12 pt-10 md:pt-14">
      <NeonSign size="sm" />
      <section className="mt-10 w-full max-w-sm rounded-lg border border-white/10 bg-black/70 p-6 md:p-7">
        <Suspense fallback={<p className="text-zinc-400">Loading…</p>}>
          <SecurityContent searchParams={searchParams} />
        </Suspense>
      </section>
    </main>
  );
}

async function SecurityContent({ searchParams }: Pick<PageProps<"/account/security">, "searchParams">) {
  const params = await searchParams;
  const { mfa } = await requireUser("/account/security", { allowMfaSetup: true });

  return (
    <div className="flex flex-col gap-4">
      <h1 className="font-display text-4xl tracking-wide">Two-step login</h1>
      {params.required === "1" && !mfa.hasFactor && (
        <p role="alert" className="rounded border border-amber-500/30 bg-amber-500/10 p-3 text-sm text-amber-200">
          Your account manages client data, so two-step login is required before you can continue.
        </p>
      )}
      {mfa.hasFactor ? (
        <>
          <p className="rounded border border-emerald-500/30 bg-emerald-500/10 p-3 text-sm text-emerald-300">
            Two-step login is on. You&apos;ll enter a code from your authenticator app each time you
            sign in.
          </p>
          <Link href="/account" className="text-sm text-zinc-400 hover:text-white hover:underline">
            Back to my account
          </Link>
        </>
      ) : (
        <EnrollForm />
      )}
    </div>
  );
}
