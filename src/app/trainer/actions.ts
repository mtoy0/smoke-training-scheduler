"use server";

import { revalidatePath } from "next/cache";
import { requireUser } from "@/lib/mfa";
import { gymLocalToUtc } from "@/lib/time";
import { bookingErrorMessage } from "@/lib/booking-errors";
import { normalizeCashtag } from "@/lib/cashapp";

export type ActionState = { ok: boolean; message: string } | null;

const UUID = /^[0-9a-f-]{36}$/i;

// Every action re-checks the user (and two-step login) on the server.
// The database also requires a verified trainer session (RLS, ADR-014),
// so these checks can't be skipped by calling the API directly.
async function trainer() {
  const ctx = await requireUser("/trainer");
  if (ctx.profile?.role !== "trainer") throw new Error("forbidden");
  return ctx;
}

const LENGTHS = [30, 45, 60, 75, 90, 120];
const MAX_BATCH = 60;

// Posts every selected day x time combination. Past times and overlaps
// (with existing slots or each other) are skipped and reported.
export async function postSlots(_prev: ActionState, formData: FormData): Promise<ActionState> {
  const { supabase, user } = await trainer();
  const dates = [...new Set(formData.getAll("date").map(String))];
  const times = [...new Set(formData.getAll("time").map(String))];
  const minutes = Number(formData.get("minutes") ?? 60);
  const capacity = Number(formData.get("capacity") ?? 4);
  const isGroup = formData.get("type") === "group";

  if (dates.length === 0 || times.length === 0) return { ok: false, message: "Pick at least one day and one time." };
  if (dates.length * times.length > MAX_BATCH) {
    return { ok: false, message: `That's too many at once (max ${MAX_BATCH}). Pick fewer days or times.` };
  }
  if (!LENGTHS.includes(minutes)) return { ok: false, message: "Pick a session length." };
  if (!Number.isInteger(capacity) || capacity < 1 || capacity > 20) {
    return { ok: false, message: "Max people must be 1 to 20." };
  }

  const now = Date.now();
  let skippedPast = 0;
  let invalid = 0;
  const wanted: { start: Date; end: Date }[] = [];
  for (const d of dates) {
    for (const t of times) {
      const start = gymLocalToUtc(d, t);
      if (!start) {
        invalid++;
        continue;
      }
      if (start.getTime() <= now) {
        skippedPast++;
        continue;
      }
      wanted.push({ start, end: new Date(start.getTime() + minutes * 60_000) });
    }
  }
  wanted.sort((a, b) => a.start.getTime() - b.start.getTime());
  if (wanted.length === 0) {
    return { ok: false, message: invalid ? "Invalid date or time." : "All of those times have already passed." };
  }

  // Existing scheduled slots in the same range, to avoid double-booking him.
  const { data: existing } = await supabase
    .from("sessions")
    .select("starts_at, ends_at")
    .eq("status", "scheduled")
    .lt("starts_at", wanted[wanted.length - 1].end.toISOString())
    .gt("ends_at", wanted[0].start.toISOString());
  const taken = (existing ?? []).map((e) => ({ s: new Date(e.starts_at).getTime(), e: new Date(e.ends_at).getTime() }));

  let skippedOverlap = 0;
  const rows: { starts_at: string; ends_at: string; capacity: number; is_group: boolean; created_by: string }[] = [];
  for (const w of wanted) {
    const s = w.start.getTime();
    const e = w.end.getTime();
    if (taken.some((x) => s < x.e && e > x.s)) {
      skippedOverlap++;
      continue;
    }
    taken.push({ s, e });
    rows.push({
      starts_at: w.start.toISOString(),
      ends_at: w.end.toISOString(),
      capacity,
      is_group: isGroup,
      created_by: user.id,
    });
  }

  if (rows.length > 0) {
    const { error } = await supabase.from("sessions").insert(rows);
    if (error) return { ok: false, message: "Couldn't post the slots. Try again." };
  }

  revalidatePath("/trainer");
  revalidatePath("/book");
  const notes = [
    skippedOverlap ? `${skippedOverlap} skipped (overlaps another slot)` : "",
    skippedPast ? `${skippedPast} skipped (already passed)` : "",
  ].filter(Boolean);
  return {
    ok: rows.length > 0,
    message:
      rows.length > 0
        ? `Posted ${rows.length} ${rows.length === 1 ? "slot" : "slots"}.${notes.length ? " " + notes.join(", ") + "." : ""}`
        : `Nothing posted: ${notes.join(", ")}.`,
  };
}

const BOOKING_STATUSES = ["booked", "attended", "no_show", "cancelled"] as const;
const PAYMENT_STATUSES = ["unpaid", "paid_in_person", "paid_online"] as const;

export async function updateBooking(formData: FormData): Promise<void> {
  const { supabase } = await trainer();
  const id = String(formData.get("booking_id") ?? "");
  const status = String(formData.get("status") ?? "");
  const payment = String(formData.get("payment_status") ?? "");
  if (!UUID.test(id)) return;

  const patch: Record<string, string | null> = {};
  if ((BOOKING_STATUSES as readonly string[]).includes(status)) {
    patch.status = status;
    patch.cancelled_at = status === "cancelled" ? new Date().toISOString() : null;
  }
  if ((PAYMENT_STATUSES as readonly string[]).includes(payment)) patch.payment_status = payment;
  if (Object.keys(patch).length === 0) return;

  await supabase.from("bookings").update(patch).eq("id", id);
  revalidatePath("/trainer");
}

export async function cancelSlot(formData: FormData): Promise<void> {
  const { supabase } = await trainer();
  const id = String(formData.get("session_id") ?? "");
  if (!UUID.test(id)) return;
  // Cancel any active booking first, then the slot.
  await supabase
    .from("bookings")
    .update({ status: "cancelled", cancelled_at: new Date().toISOString() })
    .eq("session_id", id)
    .eq("status", "booked");
  await supabase.from("sessions").update({ status: "cancelled" }).eq("id", id);
  revalidatePath("/trainer");
  revalidatePath("/book");
}

function partyFrom(formData: FormData) {
  const partySize = Number(formData.get("party_size") ?? 1);
  const guests = formData
    .getAll("guest")
    .map((g) => String(g).trim())
    .slice(0, Math.max(0, partySize - 1));
  return { partySize, guests };
}

// Book for someone who texted (no account needed). Seat rules are enforced
// in the database function, which also requires a 2-step-verified trainer.
export async function trainerBook(_prev: ActionState, formData: FormData): Promise<ActionState> {
  const { supabase } = await trainer();
  const sessionId = String(formData.get("session_id") ?? "");
  const name = String(formData.get("booker_name") ?? "").trim();
  const { partySize, guests } = partyFrom(formData);
  if (!UUID.test(sessionId) || !Number.isInteger(partySize)) return { ok: false, message: "Invalid request." };

  const { error } = await supabase.rpc("trainer_book", {
    p_session_id: sessionId,
    p_booker_name: name,
    p_party_size: partySize,
    p_guest_names: guests,
  });
  if (error) return { ok: false, message: bookingErrorMessage(error.message) };
  revalidatePath("/trainer");
  revalidatePath("/book");
  return { ok: true, message: `Booked for ${name}.` };
}

export async function trainerEditBooking(_prev: ActionState, formData: FormData): Promise<ActionState> {
  const { supabase } = await trainer();
  const bookingId = String(formData.get("booking_id") ?? "");
  const name = String(formData.get("booker_name") ?? "").trim();
  const { partySize, guests } = partyFrom(formData);
  if (!UUID.test(bookingId) || !Number.isInteger(partySize)) return { ok: false, message: "Invalid request." };

  const { error } = await supabase.rpc("trainer_edit_booking", {
    p_booking_id: bookingId,
    p_booker_name: name,
    p_party_size: partySize,
    p_guest_names: guests,
  });
  if (error) return { ok: false, message: bookingErrorMessage(error.message) };
  revalidatePath("/trainer");
  revalidatePath("/book");
  revalidatePath("/bookings");
  return { ok: true, message: "Saved." };
}

// Where clients are sent to pay (ADR-025). The database only lets a
// two-step-verified trainer change it, checks the format, and audits it.
export async function setCashtag(_prev: ActionState, formData: FormData): Promise<ActionState> {
  const { supabase } = await trainer();
  const tag = normalizeCashtag(String(formData.get("cashtag") ?? ""));
  if (tag === undefined) {
    return { ok: false, message: "That doesn't look like a $Cashtag. Use letters and numbers only, like $name123." };
  }
  const { data, error } = await supabase
    .from("business_settings")
    .update({ cashapp_tag: tag })
    .eq("id", true)
    .select("cashapp_tag");
  if (error || !data || data.length !== 1) {
    return { ok: false, message: "Couldn't save. Sign out and back in with your 2-step code, then try again." };
  }
  revalidatePath("/trainer");
  revalidatePath("/bookings");
  return { ok: true, message: tag ? `Saved. Clients now see "Pay with Cash App" (${tag}).` : "Removed. Clients now see pay at the session only." };
}
