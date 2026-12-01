"use server";

import { revalidatePath } from "next/cache";
import { createClient } from "@/lib/supabase/server";
import { bookingErrorMessage } from "@/lib/booking-errors";

export type CancelState = { ok: boolean; message: string } | null;

// The database enforces "own booking only" and the 12-hour rule.
export async function cancelBooking(_prev: CancelState, formData: FormData): Promise<CancelState> {
  const bookingId = String(formData.get("booking_id") ?? "");
  if (!/^[0-9a-f-]{36}$/i.test(bookingId)) return { ok: false, message: "Invalid request." };

  const supabase = await createClient();
  const { error } = await supabase.rpc("cancel_booking", { p_booking_id: bookingId });
  if (error) return { ok: false, message: bookingErrorMessage(error.message) };

  revalidatePath("/bookings");
  revalidatePath("/book");
  return { ok: true, message: "Booking cancelled." };
}
