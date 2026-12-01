import type { Metadata } from "next";
import { Suspense } from "react";
import { NeonSign } from "@/components/neon-sign";
import { MfaForm } from "./mfa-form";

export const metadata: Metadata = { title: "Two-step check | The Smoke Training" };

export default function MfaPage({ searchParams }: PageProps<"/mfa">) {
  return (
    <main className="flex flex-1 flex-col items-center px-5 pb-12 pt-10 md:pt-14">
      <NeonSign size="sm" />
      <section className="mt-10 w-full max-w-sm rounded-lg border border-white/10 bg-black/70 p-6 md:p-7">
        <Suspense fallback={<p className="text-zinc-400">Loading…</p>}>
          <MfaContent searchParams={searchParams} />
        </Suspense>
      </section>
    </main>
  );
}

async function MfaContent({ searchParams }: Pick<PageProps<"/mfa">, "searchParams">) {
  const params = await searchParams;
  const next = typeof params.next === "string" ? params.next : undefined;
  return <MfaForm next={next} />;
}
