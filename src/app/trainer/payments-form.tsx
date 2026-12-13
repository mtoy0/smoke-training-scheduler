"use client";

import { useActionState } from "react";
import { setPayments, type ActionState } from "./actions";
import { formatPhone } from "@/lib/payments";

type Current = { cashtag: string | null; venmo: string | null; applecash: string | null };

// Where clients are sent to pay. Leave a field blank to turn that option
// off. "Cash at the session" is always shown to clients.
export function PaymentsForm({ current }: { current: Current }) {
  const [state, action, pending] = useActionState<ActionState, FormData>(setPayments, null);
  const field = "field text-sm";
  return (
    <form action={action} className="flex flex-col gap-2.5">
      <label className="flex flex-col gap-1 text-xs text-zinc-400">
        Venmo username
        <input
          name="venmo"
          defaultValue={current.venmo ? `@${current.venmo}` : ""}
          placeholder="@yourname"
          maxLength={31}
          autoComplete="off"
          autoCapitalize="none"
          spellCheck={false}
          className={field}
        />
      </label>
      <label className="flex flex-col gap-1 text-xs text-zinc-400">
        Apple Pay phone number (clients send Apple Cash here)
        <input
          name="applecash"
          type="tel"
          inputMode="tel"
          defaultValue={formatPhone(current.applecash) ?? ""}
          placeholder="405-555-0123"
          maxLength={16}
          autoComplete="off"
          className={field}
        />
      </label>
      <label className="flex flex-col gap-1 text-xs text-zinc-400">
        Cash App $Cashtag
        <input
          name="cashtag"
          defaultValue={current.cashtag ?? ""}
          placeholder="$yourname"
          maxLength={21}
          autoComplete="off"
          autoCapitalize="none"
          spellCheck={false}
          className={field}
        />
      </label>
      <button
        type="submit"
        disabled={pending}
        className="self-start rounded-md border border-white/20 px-3 py-2 text-sm hover:border-white/40 disabled:opacity-50"
      >
        {pending ? "Saving…" : "Save"}
      </button>
      {state && (
        <p role={state.ok ? "status" : "alert"} className={`text-sm ${state.ok ? "text-emerald-300" : "text-red-300"}`}>
          {state.message}
        </p>
      )}
      <p className="text-xs text-zinc-500">
        Leave a box blank to hide that option. Clients always see &quot;Cash at the session&quot;. You still mark
        bookings paid here.
      </p>
    </form>
  );
}
