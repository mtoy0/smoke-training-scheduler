import type { Metadata } from "next";
import { Suspense } from "react";
import { NeonSign } from "@/components/neon-sign";
import { LoginForm } from "./login-form";

export const metadata: Metadata = { title: "Sign in | The Smoke Training" };

export default function LoginPage({ searchParams }: PageProps<"/login">) {
  return (
    <main className="flex flex-1 flex-col items-center px-5 pb-12 pt-10 md:pt-14">
      <NeonSign />
      <p className="mt-2 font-display text-base tracking-[0.2em] text-zinc-400 sm:text-lg sm:tracking-[0.35em]">
        MMA · STRIKING · GRAPPLING · STRENGTH
      </p>

      <section className="mt-10 w-full max-w-sm rounded-lg border border-white/10 bg-black/70 p-6 md:p-7">
        {/* searchParams is request data, so it streams in behind Suspense
            (required with Cache Components). */}
        <Suspense fallback={<p className="text-zinc-400">Loading…</p>}>
          <LoginContent searchParams={searchParams} />
        </Suspense>
      </section>
    </main>
  );
}

async function LoginContent({ searchParams }: Pick<PageProps<"/login">, "searchParams">) {
  const params = await searchParams;
  const next = typeof params.next === "string" ? params.next : undefined;
  const error = params.error === "confirm";

  return (
    <>
      {error && (
        <p role="alert" className="mb-4 rounded border border-red-500/30 bg-red-500/10 p-3 text-sm text-red-300">
          That confirmation link is invalid or has expired. Try signing in, or sign up again.
        </p>
      )}
      <LoginForm next={next} />
    </>
  );
}
