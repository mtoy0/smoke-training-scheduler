import type { Metadata } from "next";
import { Suspense } from "react";
import { redirect } from "next/navigation";
import { NeonSign } from "@/components/neon-sign";
import { AppNav } from "@/components/app-nav";
import { requireUser } from "@/lib/mfa";
import { formatSlot, GYM_TZ, requestNow } from "@/lib/time";
import { PostSlotForm } from "./post-slot-form";
import { cancelSlot, updateBooking } from "./actions";
import { TrainerBookingForm } from "./booking-form";
import { PaymentsForm } from "./payments-form";
import { GymsForm } from "./gyms-form";
import { MoveSlotForm } from "./move-slot-form";
import type { Gym } from "@/lib/locations";
import { GymFilter, parseGymParam } from "@/components/gym-filter";

export const metadata: Metadata = { title: "Trainer dashboard | The Smoke Training" };

// searchParams is read inside <Suspense> (Cache Components won't prerender
// a page that reads it at the top level; see DEV_SETUP).
export default function TrainerPage({ searchParams }: PageProps<"/trainer">) {
  return (
    <main className="flex flex-1 flex-col items-center gap-6 px-5 pb-12 pt-10">
      <NeonSign size="sm" />
      <Suspense fallback={<p className="text-zinc-400">Loading dashboard…</p>}>
        <Dashboard searchParams={searchParams} />
      </Suspense>
    </main>
  );
}

type Booking = {
  id: string;
  client_id: string | null;
  booker_name: string | null;
  status: string;
  party_size: number;
  guest_names: string[];
  payment_status: string;
  client: { full_name: string; phone: string | null } | null;
};
type Slot = {
  id: string;
  starts_at: string;
  ends_at: string;
  capacity: number;
  is_group: boolean;
  location_id: string | null;
  location: { name: string } | null;
  bookings: Booking[];
};

async function Dashboard({ searchParams }: Pick<PageProps<"/trainer">, "searchParams">) {
  // requireUser enforces two-step login for trainers; RLS enforces it again.
  const { supabase, profile } = await requireUser("/trainer");
  if (profile?.role !== "trainer") redirect("/account");

  const gymFilter = parseGymParam((await searchParams).gym);

  const now = requestNow();
  const from = new Date(now - 24 * 60 * 60 * 1000).toISOString();
  const { data } = await supabase
    .from("sessions")
    .select(
      "id, starts_at, ends_at, capacity, is_group, location_id, location:locations(name), bookings(id, client_id, booker_name, status, party_size, guest_names, payment_status, client:profiles(full_name, phone))",
    )
    .eq("status", "scheduled")
    .gte("starts_at", from)
    .order("starts_at")
    .limit(100);
  const slots = (data ?? []) as unknown as Slot[];
  const { data: settings } = await supabase
    .from("business_settings")
    .select("cashapp_tag, venmo_username, applecash_phone")
    .maybeSingle();
  const pay = {
    cashtag: (settings?.cashapp_tag as string | null | undefined) ?? null,
    venmo: (settings?.venmo_username as string | null | undefined) ?? null,
    applecash: (settings?.applecash_phone as string | null | undefined) ?? null,
  };
  const payOn = [pay.cashtag && "Cash App", pay.venmo && "Venmo", pay.applecash && "Apple Pay", "Cash"].filter(Boolean);
  const { data: gymRows } = await supabase.from("locations").select("id, name, address, active").order("name");
  const gyms = (gymRows ?? []) as Gym[];
  const activeGyms = gyms.filter((g) => g.active);
  // Filter the Upcoming list by gym (?gym=<id>).
  const showGym = activeGyms.length > 1 ? gymFilter : undefined;
  const shown = showGym ? slots.filter((s) => s.location_id === showGym) : slots;
  const today = new Intl.DateTimeFormat("en-CA", { timeZone: GYM_TZ }).format(new Date(now));

  return (
    <>
      <AppNav role={profile?.role} />
      <section className="flex w-full max-w-2xl flex-col gap-5">
        <h1 className="font-display text-5xl tracking-wide">Dashboard</h1>

        <div className="rounded-lg border border-white/10 bg-black/70 p-5">
          <h2 className="mb-4 font-display text-2xl tracking-wide">Post open slots</h2>
          <PostSlotForm today={today} gyms={activeGyms} />
        </div>

        <details className="rounded-lg border border-white/10 bg-black/70 p-5" open={gyms.length === 0}>
          <summary className="cursor-pointer font-display text-2xl tracking-wide">
            Gyms <span className="font-sans text-sm text-zinc-400">· {activeGyms.length} active</span>
          </summary>
          <div className="mt-4">
            <GymsForm gyms={gyms} />
          </div>
        </details>

        <details className="rounded-lg border border-white/10 bg-black/70 p-5">
          <summary className="cursor-pointer font-display text-2xl tracking-wide">
            Payments <span className="font-sans text-sm text-zinc-400">· {payOn.join(", ")}</span>
          </summary>
          <div className="mt-4">
            <PaymentsForm current={pay} />
          </div>
        </details>

        <h2 className="font-display text-3xl tracking-wide">Upcoming</h2>
        <GymFilter basePath="/trainer" gyms={activeGyms} current={showGym} />
        {shown.length === 0 && (
          <p className="text-zinc-400">{showGym ? "No upcoming slots at this gym." : "No upcoming slots. Post one above."}</p>
        )}
        {shown.map((s) => {
          const { day, time } = formatSlot(s.starts_at, s.ends_at);
          const active = s.bookings.filter((b) => b.status !== "cancelled");
          const filled = active.reduce((n, b) => n + b.party_size, 0);
          const full = s.is_group ? filled >= s.capacity : active.length > 0;
          const spotsLeft = s.is_group ? s.capacity - filled : s.capacity;
          return (
            <div key={s.id} className="flex flex-col gap-3 rounded-lg border border-white/10 bg-black/70 p-5">
              <div className="flex items-start justify-between gap-3">
                <div>
                  <div className="font-display text-2xl tracking-wide">{day}</div>
                  <div className="text-sm text-zinc-300">
                    {time} · {s.is_group ? "Group" : "Private"} · {filled}/{s.capacity} people
                  </div>
                  <div className="text-sm text-zinc-400">{s.location?.name ?? "No gym set"}</div>
                </div>
                <span
                  className={`rounded-full px-3 py-1 text-xs ${
                    full ? "bg-ember/20 text-red-200" : active.length ? "bg-amber-500/15 text-amber-200" : "bg-emerald-500/15 text-emerald-300"
                  }`}
                >
                  {full ? "Full" : active.length ? "Filling" : "Open"}
                </span>
              </div>

              {active.map((b) => (
                <div key={b.id} className="rounded-md border border-white/10 bg-black/40 p-3 text-sm">
                  <div className="flex flex-wrap items-center gap-2 text-white">
                    {b.booker_name ?? b.client?.full_name ?? "Client"}
                    {b.client?.phone ? <span className="text-zinc-400">· {b.client.phone}</span> : null}
                    {!b.client_id && (
                      <span className="rounded-full bg-white/10 px-2 py-0.5 text-[11px] text-zinc-300">added by you</span>
                    )}
                  </div>
                  {b.guest_names.length > 0 && (
                    <div className="text-zinc-400">+ {b.guest_names.join(", ")} ({b.party_size} total)</div>
                  )}
                  <form action={updateBooking} className="mt-3 flex flex-wrap items-end gap-2">
                    <input type="hidden" name="booking_id" value={b.id} />
                    <label className="flex flex-col gap-1 text-xs text-zinc-400">
                      Status
                      <select name="status" defaultValue={b.status} className="field text-sm">
                        <option value="booked">Booked</option>
                        <option value="attended">Attended</option>
                        <option value="no_show">No-show</option>
                        <option value="cancelled">Cancelled</option>
                      </select>
                    </label>
                    <label className="flex flex-col gap-1 text-xs text-zinc-400">
                      Payment
                      <select name="payment_status" defaultValue={b.payment_status} className="field text-sm">
                        <option value="unpaid">Unpaid</option>
                        <option value="paid_in_person">Paid in person</option>
                        <option value="paid_online">Paid online</option>
                      </select>
                    </label>
                    <button type="submit" className="rounded-md border border-white/20 px-3 py-2 text-sm hover:border-white/40">
                      Save
                    </button>
                  </form>
                  <details className="mt-3">
                    <summary className="cursor-pointer text-xs text-zinc-400 hover:text-white">Edit names / party</summary>
                    <div className="mt-3">
                      <TrainerBookingForm
                        mode="edit"
                        bookingId={b.id}
                        maxParty={s.is_group ? s.capacity - (filled - b.party_size) : s.capacity}
                        bookerName={b.booker_name ?? ""}
                        accountName={b.client_id ? b.client?.full_name : null}
                        partySize={b.party_size}
                        guests={b.guest_names}
                      />
                    </div>
                  </details>
                </div>
              ))}

              {!full && (
                <details className="rounded-md border border-dashed border-white/15 p-3">
                  <summary className="cursor-pointer text-sm text-zinc-300 hover:text-white">
                    + Add booking (someone who texted you)
                  </summary>
                  <div className="mt-3">
                    <TrainerBookingForm mode="add" sessionId={s.id} maxParty={spotsLeft} />
                  </div>
                </details>
              )}

              <MoveSlotForm sessionId={s.id} currentId={s.location_id} gyms={gyms} />

              <form action={cancelSlot}>
                <input type="hidden" name="session_id" value={s.id} />
                <button type="submit" className="text-xs text-zinc-500 hover:text-red-300 hover:underline">
                  Cancel this slot{active.length ? ` (also cancels ${active.length === 1 ? "the booking" : "all bookings"})` : ""}
                </button>
              </form>
            </div>
          );
        })}
      </section>
    </>
  );
}

