import type { Metadata } from "next";
import { Suspense } from "react";
import Link from "next/link";
import { NeonSign } from "@/components/neon-sign";
import { AppNav } from "@/components/app-nav";
import { requireUser } from "@/lib/mfa";
import { formatSlot, requestNow, TWELVE_HOURS_MS } from "@/lib/time";
import { CancelButton } from "./cancel-button";
import { cashAppUrl } from "@/lib/cashapp";
import { mapsUrl } from "@/lib/locations";

export const metadata: Metadata = { title: "My bookings | The Smoke Training" };

export default function BookingsPage() {
  return (
    <main className="flex flex-1 flex-col items-center gap-6 px-5 pb-12 pt-10">
      <NeonSign size="sm" />
      <Suspense fallback={<p className="text-zinc-400">Loading your bookings…</p>}>
        <MyBookings />
      </Suspense>
    </main>
  );
}

type Row = {
  id: string;
  status: string;
  party_size: number;
  guest_names: string[];
  payment_status: string;
  session: { starts_at: string; ends_at: string; location: { name: string; address: string | null } | null } | null;
};

const STATUS_LABEL: Record<string, string> = {
  booked: "Booked",
  attended: "Attended",
  no_show: "No-show",
  cancelled: "Cancelled",
};

async function MyBookings() {
  const { supabase, user, profile } = await requireUser("/bookings");
  // RLS returns only this user's bookings; the filter is just for clarity.
  const { data } = await supabase
    .from("bookings")
    .select("id, status, party_size, guest_names, payment_status, session:sessions(starts_at, ends_at, location:locations(name, address))")
    .eq("client_id", user.id)
    .order("created_at", { ascending: false })
    .limit(50);
  const rows = (data ?? []) as unknown as Row[];
  const { data: settings } = await supabase.from("business_settings").select("cashapp_tag").maybeSingle();
  const payUrl = cashAppUrl(settings?.cashapp_tag as string | null | undefined);
  const now = requestNow();
  const upcoming = rows.filter((r) => r.session && new Date(r.session.starts_at).getTime() > now && r.status === "booked");
  const past = rows.filter((r) => !upcoming.includes(r));

  return (
    <>
      <AppNav role={profile?.role} />
      <section className="flex w-full max-w-md flex-col gap-4">
        <h1 className="font-display text-5xl tracking-wide">My bookings</h1>
        {upcoming.length === 0 && (
          <p className="rounded-lg border border-white/10 bg-black/70 p-5 text-zinc-300">
            No upcoming sessions.{" "}
            <Link href="/book" className="text-ember underline-offset-4 hover:underline">Book one</Link>
          </p>
        )}
        {upcoming
          .sort((a, b) => a.session!.starts_at.localeCompare(b.session!.starts_at))
          .map((r) => {
            const { day, time } = formatSlot(r.session!.starts_at, r.session!.ends_at);
            const canCancel = new Date(r.session!.starts_at).getTime() - now >= TWELVE_HOURS_MS;
            const gym = r.session!.location;
            const directions = mapsUrl(gym?.address);
            return (
              <div key={r.id} className="flex flex-col gap-3 rounded-lg border border-white/10 bg-black/70 p-5">
                <div>
                  <div className="font-display text-2xl tracking-wide">{day}</div>
                  <div className="text-sm text-zinc-300">{time}</div>
                  {gym && (
                    <div className="text-sm text-zinc-400">
                      {gym.name}
                      {directions && (
                        <>
                          {" · "}
                          <a href={directions} target="_blank" rel="noopener noreferrer" className="text-ember underline-offset-4 hover:underline">
                            Directions
                          </a>
                        </>
                      )}
                    </div>
                  )}
                </div>
                <div className="text-sm text-zinc-300">
                  {r.party_size === 1 ? "Just you" : `You + ${r.guest_names.join(", ")}`}
                  {" · "}
                  {r.payment_status === "unpaid" ? "Pay at the session" : "Paid"}
                </div>
                {r.payment_status === "unpaid" && payUrl && (
                  <div className="flex flex-col gap-1">
                    <a
                      href={payUrl}
                      target="_blank"
                      rel="noopener noreferrer"
                      className="self-start rounded-md bg-[#00d64f] px-4 py-2 text-sm font-semibold text-black transition hover:brightness-110"
                    >
                      Pay with Cash App
                    </a>
                    <span className="text-xs text-zinc-500">Put your name in the Cash App note. Or just pay at the session.</span>
                  </div>
                )}
                <CancelButton bookingId={r.id} canCancel={canCancel} />
              </div>
            );
          })}
        {past.length > 0 && (
          <details className="rounded-lg border border-white/10 bg-black/50 p-4 text-sm text-zinc-400">
            <summary className="cursor-pointer">Past and cancelled ({past.length})</summary>
            <ul className="mt-3 space-y-1">
              {past.map((r) => (
                <li key={r.id}>
                  {r.session ? formatSlot(r.session.starts_at, r.session.ends_at).day : "Removed slot"} ·{" "}
                  {r.session?.location ? `${r.session.location.name} · ` : ""}
                  {STATUS_LABEL[r.status] ?? r.status}
                </li>
              ))}
            </ul>
          </details>
        )}
      </section>
    </>
  );
}
