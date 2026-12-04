"use client";

import { useActionState, useMemo, useState } from "react";
import { postSlots, type ActionState } from "./actions";
import type { Gym } from "@/lib/locations";

const HOURS = Array.from({ length: 17 }, (_, i) => i + 5); // 5 AM .. 9 PM
const LENGTHS = [30, 45, 60, 90];

function label12(time: string) {
  const [h, m] = time.split(":").map(Number);
  const suffix = h >= 12 ? "PM" : "AM";
  const hr = h % 12 === 0 ? 12 : h % 12;
  return m === 0 ? `${hr} ${suffix}` : `${hr}:${String(m).padStart(2, "0")} ${suffix}`;
}

// today = "YYYY-MM-DD" in the gym's time zone (from the server).
function nextDays(today: string, count: number) {
  const [y, m, d] = today.split("-").map(Number);
  return Array.from({ length: count }, (_, i) => {
    const dt = new Date(Date.UTC(y, m - 1, d + i));
    const value = dt.toISOString().slice(0, 10);
    const weekday = dt.toLocaleDateString("en-US", { weekday: "short", timeZone: "UTC" });
    const month = dt.toLocaleDateString("en-US", { month: "short", timeZone: "UTC" });
    return { value, weekday, day: dt.getUTCDate(), month, isFirstOfMonth: dt.getUTCDate() === 1 || i === 0 };
  });
}

const chip = (on: boolean) =>
  `rounded-md border px-2.5 py-2 text-sm transition ${
    on ? "border-ember bg-ember/25 text-white" : "border-white/15 bg-black/40 text-zinc-300 hover:border-white/40"
  }`;

export function PostSlotForm({ today, gyms }: { today: string; gyms: Gym[] }) {
  const [state, action, pending] = useActionState<ActionState, FormData>(postSlots, null);
  const days = useMemo(() => nextDays(today, 21), [today]);
  const [selDays, setSelDays] = useState<string[]>([]);
  const [times, setTimes] = useState<string[]>([]);
  const [customTimes, setCustomTimes] = useState<string[]>([]);
  const [custom, setCustom] = useState("");
  const [minutes, setMinutes] = useState(60);
  const [type, setType] = useState<"private" | "group">("private");
  const [capacity, setCapacity] = useState(4);
  // One gym: pick it automatically. Two or more: he chooses each time.
  const [gymId, setGymId] = useState<string>(gyms.length === 1 ? gyms[0].id : "");

  const toggle = (list: string[], set: (v: string[]) => void, v: string) =>
    set(list.includes(v) ? list.filter((x) => x !== v) : [...list, v]);

  const count = selDays.length * times.length;
  const gymPicked = gyms.some((g) => g.id === gymId);
  const allTimes = [...HOURS.map((h) => `${String(h).padStart(2, "0")}:00`), ...customTimes].sort();

  return (
    <form action={action} className="flex flex-col gap-5">
      {selDays.map((d) => <input key={d} type="hidden" name="date" value={d} />)}
      {times.map((t) => <input key={t} type="hidden" name="time" value={t} />)}
      <input type="hidden" name="minutes" value={minutes} />
      <input type="hidden" name="type" value={type} />
      <input type="hidden" name="capacity" value={capacity} />
      <input type="hidden" name="location_id" value={gymId} />

      <fieldset className="flex flex-col gap-2">
        <legend className="mb-2 text-sm text-zinc-300">1. Gym</legend>
        {gyms.length === 0 ? (
          <p className="text-sm text-amber-200">Add your gyms under &quot;Gyms&quot; below first.</p>
        ) : (
          <div className="flex flex-wrap gap-1.5">
            {gyms.map((g) => (
              <button key={g.id} type="button" onClick={() => setGymId(g.id)} aria-pressed={gymId === g.id} className={chip(gymId === g.id)}>
                {g.name}
              </button>
            ))}
          </div>
        )}
      </fieldset>

      <fieldset className="flex flex-col gap-2">
        <legend className="mb-2 text-sm text-zinc-300">2. Days <span className="text-zinc-500">(tap all that apply)</span></legend>
        <div className="grid grid-cols-7 gap-1.5">
          {days.map((d) => (
            <button
              key={d.value}
              type="button"
              onClick={() => toggle(selDays, setSelDays, d.value)}
              aria-pressed={selDays.includes(d.value)}
              className={`${chip(selDays.includes(d.value))} flex flex-col items-center px-1 py-1.5 leading-tight`}
            >
              <span className="text-[10px] uppercase tracking-wide text-zinc-400">{d.weekday}</span>
              <span className="text-base">{d.day}</span>
              {d.isFirstOfMonth && <span className="text-[10px] text-zinc-500">{d.month}</span>}
            </button>
          ))}
        </div>
      </fieldset>

      <fieldset className="flex flex-col gap-2">
        <legend className="mb-2 text-sm text-zinc-300">3. Start times</legend>
        <div className="flex flex-wrap gap-1.5">
          {allTimes.map((t) => (
            <button
              key={t}
              type="button"
              onClick={() => toggle(times, setTimes, t)}
              aria-pressed={times.includes(t)}
              className={chip(times.includes(t))}
            >
              {label12(t)}
            </button>
          ))}
        </div>
        <div className="flex items-center gap-2">
          <input
            type="time"
            step={900}
            value={custom}
            onChange={(e) => setCustom(e.target.value)}
            className="field max-w-[9rem] py-1.5"
            aria-label="Custom start time"
          />
          <button
            type="button"
            onClick={() => {
              if (/^\d{2}:\d{2}$/.test(custom) && !allTimes.includes(custom)) {
                setCustomTimes([...customTimes, custom]);
                setTimes([...times, custom]);
              }
              setCustom("");
            }}
            className="rounded-md border border-white/20 px-3 py-1.5 text-sm hover:border-white/40"
          >
            + Add time
          </button>
        </div>
      </fieldset>

      <div className="grid gap-4 sm:grid-cols-3">
        <fieldset>
          <legend className="mb-2 text-sm text-zinc-300">4. Length</legend>
          <div className="flex flex-wrap gap-1.5">
            {LENGTHS.map((m) => (
              <button key={m} type="button" onClick={() => setMinutes(m)} aria-pressed={minutes === m} className={chip(minutes === m)}>
                {m < 60 ? `${m}m` : m === 60 ? "1 hr" : `${m / 60} hr`}
              </button>
            ))}
          </div>
        </fieldset>

        <fieldset>
          <legend className="mb-2 text-sm text-zinc-300">5. Type</legend>
          <div className="flex gap-1.5">
            <button type="button" onClick={() => setType("private")} aria-pressed={type === "private"} className={chip(type === "private")}>
              Private
            </button>
            <button type="button" onClick={() => setType("group")} aria-pressed={type === "group"} className={chip(type === "group")}>
              Group
            </button>
          </div>
        </fieldset>

        <fieldset>
          <legend className="mb-2 text-sm text-zinc-300">6. Max people</legend>
          <div className="flex items-center gap-2">
            <button type="button" onClick={() => setCapacity(Math.max(1, capacity - 1))} className={chip(false)} aria-label="Fewer">–</button>
            <span className="w-8 text-center font-display text-2xl">{capacity}</span>
            <button type="button" onClick={() => setCapacity(Math.min(20, capacity + 1))} className={chip(false)} aria-label="More">+</button>
          </div>
        </fieldset>
      </div>

      <p className="text-xs text-zinc-500">
        {type === "private"
          ? "Private: one client books it and can bring friends, up to the max."
          : "Group: stays open until full. Different clients can book spots, and their friends count too."}
      </p>

      {state && (
        <p role={state.ok ? "status" : "alert"} className={`text-sm ${state.ok ? "text-emerald-300" : "text-red-300"}`}>
          {state.message}
        </p>
      )}

      <button
        type="submit"
        disabled={pending || count === 0 || !gymPicked}
        className="rounded-md bg-ember px-4 py-3 font-display text-xl tracking-widest text-white transition hover:bg-ember-bright disabled:opacity-40"
      >
        {pending
          ? "Posting…"
          : !gymPicked
            ? "Pick a gym"
            : count === 0
              ? "Pick days and times"
              : `Post ${count} ${count === 1 ? "slot" : "slots"} at ${gyms.find((g) => g.id === gymId)?.name}`}
      </button>
    </form>
  );
}
