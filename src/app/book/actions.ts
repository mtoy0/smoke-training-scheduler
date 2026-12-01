"use server";

import { revalidatePath } from "next/cache";
import { createClient } from "@/lib/supabase/server";
import { bookingErrorMessage } from "@/lib/booking-errors";

export type BookState = { ok: boolean; message: string } | null;

// Calls the locked database function. All real checks (signed in, slot open,
// party size, guest names, no double booking) happen in the database.
export async function bookSlot(_prev: BookState, formData: FormData): Promise<BookState> {
  const sessionId = String(formData.get("session_id") ?? "");
  const partySize = Number(formData.get("party_size") ?? 1);
  const guests = formData
    .getAll("guest")
    .map((g) => String(g).trim())
    .slice(0, Math.max(0, partySize - 1));

  if (!/^[0-9a-f-]{36}$/i.test(sessionId) || !Number.isInteger(partySize) || partySize < 1 || partySize > 20) {
    return { ok: false, message: "Invalid request." };
  }

  const supabase = await createClient();
  const { error } = await supabase.rpc("book_session", {
    p_session_id: sessionId,
    p_party_size: partySize,
    p_guest_names: guests,
  });
  if (error) return { ok: false, message: bookingErrorMessage(error.message) };

  revalidatePath("/book");
  revalidatePath("/bookings");
  return { ok: true, message: "You're booked! See it under My bookings." };
}
