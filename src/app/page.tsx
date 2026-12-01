import Link from "next/link";
import { NeonSign } from "@/components/neon-sign";

export default function Home() {
  return (
    <main className="flex flex-1 flex-col items-center justify-center gap-6 px-5 py-12 text-center">
      <NeonSign />
      <p className="font-display text-base tracking-[0.2em] text-zinc-400 sm:text-lg sm:tracking-[0.35em]">
        MMA · STRIKING · GRAPPLING · STRENGTH
      </p>
      <p className="max-w-md text-zinc-300">
        Private sessions and group classes. Pick your time and lock in your spot.
      </p>
      <div className="mt-2 flex flex-wrap justify-center gap-3">
        <Link
          href="/login"
          className="rounded-md bg-ember px-7 py-3 font-display text-xl tracking-widest text-white transition hover:bg-ember-bright"
        >
          Sign in / Join
        </Link>
        <Link
          href="/account"
          className="rounded-md border border-white/20 bg-black/50 px-7 py-3 font-display text-xl tracking-widest transition hover:border-white/40"
        >
          My account
        </Link>
      </div>
    </main>
  );
}
