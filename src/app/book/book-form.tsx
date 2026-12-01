"use client";

import { useActionState, useState } from "react";
import { bookSlot, type BookState } from "./actions";

export function BookForm({ sessionId, capacity }: { sessionId: string; capacity: number }) {
  const [state, action, pending] = useActionState<BookState, FormData>(bookSlot, null);
  const [party, setParty] = useState(1);

  if (state?.ok) {
    return (
      <p role="status" className="rounded border border-emerald-500/30 bg-emerald-500/10 p-3 text-sm text-emerald-300">
        {state.message}
      </p>
    );
  }

  return (
    <form action={action} className="flex flex-col gap-3">
      <input type="hidden" name="session_id" value={sessionId} />
      <label className="flex flex-col gap-1.5 text-sm text-zinc-300">
        Who&apos;s coming?
        <select
          name="party_size"
          className="field"
          value={party}
          onChange={(e) => setParty(Number(e.target.value))}
        >
          <option value={1}>Just me</option>
          {Array.from({ length: capacity - 1 }, (_, i) => i + 2).map((n) => (
            <option key={n} value={n}>
              Me + {n - 1} {n - 1 === 1 ? "friend" : "friends"} ({n} total)
            </option>
          ))}
        </select>
      </label>
      {Array.from({ length: party - 1 }, (_, i) => (
        <label key={i} className="flex flex-col gap-1.5 text-sm text-zinc-300">
          Friend {i + 1} (first name + last initial)
          <input
            name="guest"
            className="field"
            placeholder="e.g. Jordan R."
            maxLength={40}
            autoComplete="off"
            required
          />
        </label>
      ))}
      {state && !state.ok && (
        <p role="alert" className="rounded border border-red-500/30 bg-red-500/10 p-3 text-sm text-red-300">
          {state.message}
        </p>
      )}
      <button
        type="submit"
        disabled={pending}
        className="rounded-md bg-ember px-4 py-2.5 font-display text-lg tracking-widest text-white transition hover:bg-ember-bright disabled:opacity-40"
      >
        {pending ? "Booking…" : "Book this slot"}
      </button>
    </form>
  );
}
