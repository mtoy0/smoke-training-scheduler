import type { Metadata } from "next";
import { Suspense } from "react";
import { NeonSign } from "@/components/neon-sign";
import { AppNav } from "@/components/app-nav";
import { requireUser } from "@/lib/mfa";
import { formatSlot } from "@/lib/time";
import { BookForm } from "./book-form";
import { GymFilter, parseGymParam } from "@/components/gym-filter";
import { mapsUrl, type Gym } from "@/lib/locations";

export const metadata: Metadata = { title: "Book a session | The Smoke Training" };

// searchParams is read inside <Suspense> (Cache Components; see DEV_SETUP).
export default function BookPage({ searchParams }: PageProps<"/book">) {
  return (
    <main className="flex flex-1 flex-col items-center gap-6 px-5 pb-12 pt-10">
      <NeonSign size="sm" />
      <Suspense fallback={<p className="text-zinc-400">Loading open slots…</p>}>
        <OpenSlots searchParams={searchParams} />
      </Suspense>
    </main>
  );
}

type Slot = {
  id: string;
  title: string;
  starts_at: string;
  ends_at: string;
  capacity: number;
  is_group: boolean;
  spots_left: number;
  already_in: boolean;
  location_id: string | null;
  location_name: string | null;
  location_address: string | null;
};

async function OpenSlots({ searchParams }: Pick<PageProps<"/book">, "searchParams">) {
  const { supabase, profile } = await requireUser("/book");
  const { data, error } = await supabase.rpc("list_open_slots");
  const all = (data ?? []) as Slot[];
  const { data: gymRows } = await supabase.from("locations").select("id, name, address, active").eq("active", true).order("name");
  const gyms = (gymRows ?? []) as Gym[];
  const gym = parseGymParam((await searchParams).gym);
  const slots = gym ? all.filter((s) => s.location_id === gym) : all;
  const gymName = gyms.find((g) => g.id === gym)?.name;

  return (
    <>
      <AppNav role={profile?.role} />
      <section className="flex w-full max-w-md flex-col gap-4">
        <h1 className="font-display text-5xl tracking-wide">Book a session</h1>
        <p className="text-sm text-zinc-400">
          Pick an open time. <span className="text-zinc-200">Private</span> slots are just you (and any friends
          you bring). <span className="text-zinc-200">Group</span> slots are shared until full. Cancel up to 12
          hours before.
        </p>
        <GymFilter basePath="/book" gyms={gyms} current={gym} />
        {error && <p className="text-sm text-red-300">Couldn&apos;t load slots. Please refresh.</p>}
        {!error && slots.length === 0 && (
          <p className="rounded-lg border border-white/10 bg-black/70 p-5 text-zinc-300">
            {gymName ? `No open slots at ${gymName} right now. Try another gym or check back soon.` : "No open slots right now. Check back soon."}
          </p>
        )}
        {slots.map((s) => {
          const { day, time } = formatSlot(s.starts_at, s.ends_at);
          const maxParty = s.is_group ? s.spots_left : s.capacity;
          return (
            <details key={s.id} className="group rounded-lg border border-white/10 bg-black/70 p-5 open:border-ember/50">
              <summary className="flex cursor-pointer list-none items-center justify-between gap-3">
                <div>
                  <div className="font-display text-2xl tracking-wide">{day}</div>
                  <div className="text-sm text-zinc-300">{time}</div>
                  {s.location_name && <div className="text-sm text-zinc-400">{s.location_name}</div>}
                  <div className="mt-1 text-xs">
                    {s.is_group ? (
                      <span className="rounded-full bg-ember/20 px-2 py-0.5 text-red-200">
                        Group · {s.spots_left} {s.spots_left === 1 ? "spot" : "spots"} left
                      </span>
                    ) : (
                      <span className="rounded-full bg-white/10 px-2 py-0.5 text-zinc-300">
                        Private · up to {s.capacity} people
                      </span>
                    )}
                  </div>
                </div>
                <span className="rounded-md border border-white/20 px-3 py-1 text-sm group-open:hidden">
                  {s.already_in ? "Booked" : "Select"}
                </span>
              </summary>
              <div className="mt-4 flex flex-col gap-3">
                {s.location_name && (
                  <p className="text-sm text-zinc-300">
                    At <span className="text-white">{s.location_name}</span>
                    {s.location_address && (
                      <>
                        {" · "}
                        <a
                          href={mapsUrl(s.location_address)!}
                          target="_blank"
                          rel="noopener noreferrer"
                          className="text-ember underline-offset-4 hover:underline"
                        >
                          {s.location_address}
                        </a>
                      </>
                    )}
                  </p>
                )}
                {s.already_in ? (
                  <p className="text-sm text-emerald-300">You&apos;re booked in this group. See My bookings.</p>
                ) : (
                  <BookForm sessionId={s.id} capacity={maxParty} />
                )}
              </div>
            </details>
          );
        })}
      </section>
    </>
  );
}
