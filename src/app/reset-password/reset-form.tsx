"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { createClient } from "@/lib/supabase/client";

export function ResetForm() {
  const router = useRouter();
  const [password, setPassword] = useState("");
  const [confirm, setConfirm] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function onSubmit(e: React.FormEvent) {
    e.preventDefault();
    setError(null);
    if (password !== confirm) {
      setError("Passwords don't match.");
      return;
    }
    setBusy(true);
    const supabase = createClient();
    const { error } = await supabase.auth.updateUser({ password });
    setBusy(false);
    if (error) {
      setError(error.message);
      return;
    }
    router.replace("/account");
    router.refresh();
  }

  return (
    <form onSubmit={onSubmit} className="flex w-full flex-col gap-4">
      <div>
        <h2 className="font-display text-4xl tracking-wide">Set a new password</h2>
        <p className="text-sm text-zinc-400">
          At least 12 characters, with upper and lower case letters, a number and a symbol.
        </p>
      </div>
      <label className="flex flex-col gap-1.5 text-sm text-zinc-300">
        New password
        <input
          className="field"
          type="password"
          value={password}
          onChange={(e) => setPassword(e.target.value)}
          autoComplete="new-password"
          minLength={12}
          required
        />
      </label>
      <label className="flex flex-col gap-1.5 text-sm text-zinc-300">
        Confirm new password
        <input
          className="field"
          type="password"
          value={confirm}
          onChange={(e) => setConfirm(e.target.value)}
          autoComplete="new-password"
          minLength={12}
          required
        />
      </label>
      {error && (
        <p role="alert" className="rounded border border-red-500/30 bg-red-500/10 p-3 text-sm text-red-300">
          {error}
        </p>
      )}
      <button
        type="submit"
        disabled={busy}
        className="rounded-md bg-ember px-4 py-3 font-display text-xl tracking-widest text-white transition hover:bg-ember-bright disabled:cursor-not-allowed disabled:opacity-40"
      >
        {busy ? "Saving…" : "Save password"}
      </button>
    </form>
  );
}
