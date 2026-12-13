import type { Metadata } from "next";
import { Suspense } from "react";
import { redirect } from "next/navigation";
import { NeonSign } from "@/components/neon-sign";
import { AppNav } from "@/components/app-nav";
import { requireUser } from "@/lib/mfa";
import { GYM_TZ } from "@/lib/time";

export const metadata: Metadata = { title: "Audit log | The Smoke Training" };

export default function AuditPage() {
  return (
    <main className="flex flex-1 flex-col items-center gap-6 px-5 pb-12 pt-10">
      <NeonSign size="sm" />
      <Suspense fallback={<p className="text-zinc-400">Loading audit log…</p>}>
        <AuditLog />
      </Suspense>
    </main>
  );
}

type Entry = {
  id: number;
  at: string;
  actor_role: string | null;
  action: string;
  record_id: string | null;
  details: Record<string, unknown>;
};

const ACTION_LABEL: Record<string, string> = {
  "booking.created": "Booking made",
  "booking.updated": "Booking changed",
  "booking.cancelled": "Booking cancelled",
  "session.created": "Slot posted",
  "session.updated": "Slot changed",
  "session.cancelled": "Slot cancelled",
  "profile.created": "Account created",
  "profile.updated": "Profile edited",
  "profile.role_changed": "Role changed",
  "settings.cashapp_changed": "Cash App $Cashtag changed",
  "settings.venmo_changed": "Venmo username changed",
  "settings.applecash_changed": "Apple Pay number changed",
  "location.created": "Gym added",
  "location.updated": "Gym changed",
  "retention.purged": "Old names cleared",
};

const when = new Intl.DateTimeFormat("en-US", {
  timeZone: GYM_TZ,
  month: "short",
  day: "numeric",
  hour: "numeric",
  minute: "2-digit",
});

// Turn {"status":["booked","cancelled"],"party_size":[2,1]} into readable text.
function describe(details: Record<string, unknown>): string {
  return Object.entries(details)
    .filter(([k]) => k !== "session_id")
    .map(([k, v]) => {
      const key = k.replace(/_/g, " ");
      if (Array.isArray(v) && v.length === 2) return `${key}: ${String(v[0])} → ${String(v[1])}`;
      if (v === true) return key;
      return `${key}: ${String(v)}`;
    })
    .join(" · ");
}

async function AuditLog() {
  const { supabase, profile } = await requireUser("/audit");
  // The database only returns rows to a two-step-verified operator;
  // this redirect just keeps other roles off an empty page.
  if (profile?.role !== "operator") redirect("/start");

  const { data, error } = await supabase
    .from("audit_log")
    .select("id, at, actor_role, action, record_id, details")
    .order("at", { ascending: false })
    .limit(200);
  const entries = (data ?? []) as Entry[];

  return (
    <div className="flex w-full max-w-2xl flex-col gap-4">
      <AppNav role={profile?.role} />
      <div className="rounded-lg border border-white/10 bg-black/70 p-5">
        <h1 className="font-display text-3xl tracking-widest text-white">Audit log</h1>
        <p className="mt-1 text-sm text-zinc-400">
          Last 200 changes. Entries can&apos;t be edited or deleted, never contain names, and are kept for one year.
        </p>
      </div>
      {error && <p role="alert" className="text-sm text-red-300">Couldn&apos;t load the audit log.</p>}
      {!error && entries.length === 0 && <p className="text-sm text-zinc-400">No entries yet.</p>}
      <ul className="flex flex-col gap-2">
        {entries.map((e) => (
          <li key={e.id} className="rounded-md border border-white/10 bg-black/60 px-4 py-3 text-sm">
            <div className="flex flex-wrap items-baseline justify-between gap-2">
              <span className="text-white">{ACTION_LABEL[e.action] ?? e.action}</span>
              <span className="text-xs text-zinc-500">{when.format(new Date(e.at))}</span>
            </div>
            <div className="mt-1 text-xs text-zinc-400">
              by {e.actor_role ?? "unknown"}
              {e.record_id ? ` · #${e.record_id.slice(0, 8)}` : ""}
            </div>
            {describe(e.details) && <div className="mt-1 break-words text-xs text-zinc-300">{describe(e.details)}</div>}
          </li>
        ))}
      </ul>
    </div>
  );
}
