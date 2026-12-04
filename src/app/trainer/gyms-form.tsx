"use client";

import { useActionState } from "react";
import { addGym, setGymActive, updateGym, type ActionState } from "./actions";
import { GYM_ADDRESS_MAX, GYM_NAME_MAX, type Gym } from "@/lib/locations";

function Fields({ gym }: { gym?: Gym }) {
  return (
    <>
      <label className="flex flex-col gap-1 text-xs text-zinc-400">
        Gym name
        <input
          name="name"
          defaultValue={gym?.name ?? ""}
          placeholder="e.g. Elite MMA"
          maxLength={GYM_NAME_MAX}
          required
          autoComplete="off"
          className="field text-sm"
        />
      </label>
      <label className="flex flex-col gap-1 text-xs text-zinc-400">
        Address (optional, gives clients a directions link)
        <input
          name="address"
          defaultValue={gym?.address ?? ""}
          placeholder="123 Main St, Oklahoma City, OK"
          maxLength={GYM_ADDRESS_MAX}
          autoComplete="off"
          className="field text-sm"
        />
      </label>
    </>
  );
}

function Message({ state }: { state: ActionState }) {
  return state ? (
    <p role={state.ok ? "status" : "alert"} className={`text-sm ${state.ok ? "text-emerald-300" : "text-red-300"}`}>
      {state.message}
    </p>
  ) : null;
}

function GymRow({ gym }: { gym: Gym }) {
  const [state, action, pending] = useActionState<ActionState, FormData>(updateGym, null);
  return (
    <div className={`rounded-md border border-white/10 bg-black/40 p-3 ${gym.active ? "" : "opacity-60"}`}>
      <details>
        <summary className="flex cursor-pointer list-none items-center justify-between gap-2 text-sm">
          <span>
            <span className="text-white">{gym.name}</span>
            {gym.address && <span className="text-zinc-400"> · {gym.address}</span>}
            {!gym.active && <span className="ml-2 rounded-full bg-white/10 px-2 py-0.5 text-[11px] text-zinc-300">hidden</span>}
          </span>
          <span className="text-xs text-zinc-400 hover:text-white">Edit</span>
        </summary>
        <form action={action} className="mt-3 flex flex-col gap-2.5">
          <input type="hidden" name="location_id" value={gym.id} />
          <Fields gym={gym} />
          <button
            type="submit"
            disabled={pending}
            className="self-start rounded-md border border-white/20 px-3 py-2 text-sm hover:border-white/40 disabled:opacity-50"
          >
            {pending ? "Saving…" : "Save"}
          </button>
          <Message state={state} />
        </form>
      </details>
      <form action={setGymActive} className="mt-2">
        <input type="hidden" name="location_id" value={gym.id} />
        <input type="hidden" name="active" value={gym.active ? "false" : "true"} />
        <button type="submit" className="text-xs text-zinc-500 hover:text-white hover:underline">
          {gym.active ? "Stop using this gym (existing slots keep it)" : "Use this gym again"}
        </button>
      </form>
    </div>
  );
}

export function GymsForm({ gyms }: { gyms: Gym[] }) {
  const [state, action, pending] = useActionState<ActionState, FormData>(addGym, null);
  return (
    <div className="flex flex-col gap-3">
      {gyms.length === 0 && <p className="text-sm text-zinc-400">Add the gyms you train at, then pick one when posting slots.</p>}
      {gyms.map((g) => (
        <GymRow key={g.id} gym={g} />
      ))}
      <form action={action} className="flex flex-col gap-2.5 rounded-md border border-dashed border-white/15 p-3">
        <span className="text-sm text-zinc-300">+ Add a gym</span>
        <Fields />
        <button
          type="submit"
          disabled={pending}
          className="self-start rounded-md border border-white/20 px-3 py-2 text-sm hover:border-white/40 disabled:opacity-50"
        >
          {pending ? "Adding…" : "Add gym"}
        </button>
        <Message state={state} />
      </form>
    </div>
  );
}
