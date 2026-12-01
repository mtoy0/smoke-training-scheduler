"use client";

import { useActionState, useState } from "react";
import { trainerBook, trainerEditBooking, type ActionState } from "./actions";

type Props =
  | { mode: "add"; sessionId: string; maxParty: number }
  | {
      mode: "edit";
      bookingId: string;
      maxParty: number;
      bookerName: string;
      accountName?: string | null;
      partySize: number;
      guests: string[];
    };

// Add a booking for someone who texted, or edit names / party on any booking.
export function TrainerBookingForm(props: Props) {
  const [state, action, pending] = useActionState<ActionState, FormData>(
    props.mode === "add" ? trainerBook : trainerEditBooking,
    null,
  );
  const [party, setParty] = useState(props.mode === "edit" ? props.partySize : 1);
  const guests = props.mode === "edit" ? props.guests : [];

  if (props.mode === "add" && state?.ok) {
    return <p className="text-sm text-emerald-300">{state.message}</p>;
  }

  return (
    <form action={action} className="flex flex-col gap-2.5">
      {props.mode === "add" ? (
        <input type="hidden" name="session_id" value={props.sessionId} />
      ) : (
        <input type="hidden" name="booking_id" value={props.bookingId} />
      )}
      <label className="flex flex-col gap-1 text-xs text-zinc-400">
        {props.mode === "edit" && props.accountName ? "Name (leave blank to use their account name)" : "Name"}
        <input
          name="booker_name"
          className="field text-sm"
          defaultValue={props.mode === "edit" ? props.bookerName : ""}
          placeholder={props.mode === "edit" && props.accountName ? props.accountName : "e.g. Marcus T."}
          maxLength={60}
          autoComplete="off"
          required={props.mode === "add" || !(props.mode === "edit" && props.accountName)}
        />
      </label>
      <label className="flex flex-col gap-1 text-xs text-zinc-400">
        How many people
        <select
          name="party_size"
          className="field text-sm"
          value={party}
          onChange={(e) => setParty(Number(e.target.value))}
        >
          {Array.from({ length: Math.max(1, props.maxParty) }, (_, i) => i + 1).map((n) => (
            <option key={n} value={n}>
              {n === 1 ? "Just them" : `${n} people`}
            </option>
          ))}
        </select>
      </label>
      {Array.from({ length: party - 1 }, (_, i) => (
        <label key={i} className="flex flex-col gap-1 text-xs text-zinc-400">
          Friend {i + 1}
          <input
            name="guest"
            className="field text-sm"
            defaultValue={guests[i] ?? ""}
            placeholder="First name + last initial"
            maxLength={40}
            autoComplete="off"
            required
          />
        </label>
      ))}
      {state && !state.ok && <p role="alert" className="text-sm text-red-300">{state.message}</p>}
      {props.mode === "edit" && state?.ok && <p role="status" className="text-sm text-emerald-300">{state.message}</p>}
      <button
        type="submit"
        disabled={pending}
        className="self-start rounded-md bg-ember px-4 py-2 font-display text-base tracking-widest text-white transition hover:bg-ember-bright disabled:opacity-40"
      >
        {pending ? "Saving…" : props.mode === "add" ? "Add booking" : "Save changes"}
      </button>
    </form>
  );
}
