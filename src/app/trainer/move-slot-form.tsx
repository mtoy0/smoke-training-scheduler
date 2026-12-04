"use client";

import { useActionState } from "react";
import { moveSlot, type ActionState } from "./actions";
import type { Gym } from "@/lib/locations";

// Change which gym one slot is at. Only active gyms are offered; the
// database rejects anything else.
export function MoveSlotForm({ sessionId, currentId, gyms }: { sessionId: string; currentId: string | null; gyms: Gym[] }) {
  const [state, action, pending] = useActionState<ActionState, FormData>(moveSlot, null);
  const choices = gyms.filter((g) => g.active && g.id !== currentId);
  if (choices.length === 0) return null;
  return (
    <form action={action} className="flex flex-wrap items-end gap-2">
      <input type="hidden" name="session_id" value={sessionId} />
      <label className="flex flex-col gap-1 text-xs text-zinc-400">
        {currentId ? "Move to" : "Set gym"}
        <select name="location_id" defaultValue={choices[0].id} className="field text-sm">
          {choices.map((g) => (
            <option key={g.id} value={g.id}>
              {g.name}
            </option>
          ))}
        </select>
      </label>
      <button
        type="submit"
        disabled={pending}
        className="rounded-md border border-white/20 px-3 py-2 text-sm hover:border-white/40 disabled:opacity-50"
      >
        {pending ? "Saving…" : currentId ? "Move" : "Set"}
      </button>
      {state && <p className={`w-full text-sm ${state.ok ? "text-emerald-300" : "text-red-300"}`}>{state.message}</p>}
    </form>
  );
}
