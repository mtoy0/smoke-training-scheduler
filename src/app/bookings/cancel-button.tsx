"use client";

import { useActionState } from "react";
import { cancelBooking, type CancelState } from "./actions";

export function CancelButton({ bookingId, canCancel }: { bookingId: string; canCancel: boolean }) {
  const [state, action, pending] = useActionState<CancelState, FormData>(cancelBooking, null);

  if (!canCancel) {
    return <p className="text-xs text-zinc-500">Less than 12 hours away. Contact the trainer to cancel.</p>;
  }
  return (
    <form
      action={action}
      onSubmit={(e) => {
        if (!confirm("Cancel this booking?")) e.preventDefault();
      }}
      className="flex flex-col gap-2"
    >
      <input type="hidden" name="booking_id" value={bookingId} />
      <button
        type="submit"
        disabled={pending}
        className="self-start rounded-md border border-white/20 px-3 py-1.5 text-sm transition hover:border-red-400 hover:text-red-300 disabled:opacity-40"
      >
        {pending ? "Cancelling…" : "Cancel booking"}
      </button>
      {state && (
        <p role={state.ok ? "status" : "alert"} className={state.ok ? "text-sm text-emerald-300" : "text-sm text-red-300"}>
          {state.message}
        </p>
      )}
    </form>
  );
}
