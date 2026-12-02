"use client";

import { useActionState } from "react";
import { setCashtag, type ActionState } from "./actions";

// Trainer sets the $Cashtag clients are sent to. Leave blank to hide the button.
export function CashAppForm({ current }: { current: string | null }) {
  const [state, action, pending] = useActionState<ActionState, FormData>(setCashtag, null);
  return (
    <form action={action} className="flex flex-col gap-2.5">
      <label className="flex flex-col gap-1 text-xs text-zinc-400">
        Your $Cashtag (leave blank to turn the button off)
        <input
          name="cashtag"
          defaultValue={current ?? ""}
          placeholder="$yourname"
          maxLength={21}
          autoComplete="off"
          autoCapitalize="none"
          spellCheck={false}
          className="field text-sm"
        />
      </label>
      <button
        type="submit"
        disabled={pending}
        className="self-start rounded-md border border-white/20 px-3 py-2 text-sm hover:border-white/40 disabled:opacity-50"
      >
        {pending ? "Saving…" : "Save"}
      </button>
      {state && <p className={`text-sm ${state.ok ? "text-emerald-300" : "text-red-300"}`}>{state.message}</p>}
      <p className="text-xs text-zinc-500">
        Clients see a &quot;Pay with Cash App&quot; button on unpaid bookings. You still mark bookings paid here.
      </p>
    </form>
  );
}
