import Link from "next/link";
import type { Gym } from "@/lib/locations";

// "All gyms / Gym A / Gym B" filter as plain links (?gym=<id>), so it works
// without client-side script. Shown only when there's more than one gym.
export function GymFilter({ basePath, gyms, current }: { basePath: string; gyms: Gym[]; current?: string }) {
  if (gyms.length < 2) return null;
  return (
    <nav aria-label="Filter by gym" className="flex flex-wrap gap-1.5 text-sm">
      <GymLink href={basePath} on={!current} label="All gyms" />
      {gyms.map((g) => (
        <GymLink key={g.id} href={`${basePath}?gym=${g.id}`} on={current === g.id} label={g.name} />
      ))}
    </nav>
  );
}

function GymLink({ href, on, label }: { href: string; on: boolean; label: string }) {
  return (
    <Link
      href={href}
      aria-current={on ? "page" : undefined}
      className={`rounded-md border px-2.5 py-1.5 transition ${
        on ? "border-ember bg-ember/25 text-white" : "border-white/15 bg-black/40 text-zinc-300 hover:border-white/40"
      }`}
    >
      {label}
    </Link>
  );
}

// Accept only a UUID-shaped ?gym= value; anything else means "all gyms".
export function parseGymParam(v: string | string[] | undefined): string | undefined {
  return typeof v === "string" && /^[0-9a-f-]{36}$/i.test(v) ? v : undefined;
}
