"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { createClient } from "@/lib/supabase/client";
import { safeNextPath } from "@/lib/safe-redirect";

export function MfaForm({ next }: { next?: string }) {
  const router = useRouter();
  const [code, setCode] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function onSubmit(e: React.FormEvent) {
    e.preventDefault();
    setError(null);
    setBusy(true);
    const supabase = createClient();
    try {
      const { data: factors, error: listErr } = await supabase.auth.mfa.listFactors();
      const factor = factors?.totp?.[0];
      if (listErr || !factor) {
        setError("No authenticator is set up on this account.");
        return;
      }
      const { error } = await supabase.auth.mfa.challengeAndVerify({
        factorId: factor.id,
        code: code.trim(),
      });
      if (error) {
        setError("That code didn't work. Check the time on your phone and try the newest code.");
        setCode("");
        return;
      }
      router.replace(safeNextPath(next));
      router.refresh();
    } finally {
      setBusy(false);
    }
  }

  async function signOut() {
    await createClient().auth.signOut();
    router.replace("/login");
  }

  return (
    <form onSubmit={onSubmit} className="flex w-full flex-col gap-4">
      <div>
        <h2 className="font-display text-4xl tracking-wide">Two-step check</h2>
        <p className="text-sm text-zinc-400">
          Open your authenticator app and enter the 6-digit code for The Smoke Training.
        </p>
      </div>
      <input
        className="field text-center font-mono text-2xl tracking-[0.5em]"
        inputMode="numeric"
        autoComplete="one-time-code"
        pattern="[0-9]{6}"
        maxLength={6}
        value={code}
        onChange={(e) => setCode(e.target.value.replace(/\D/g, ""))}
        autoFocus
        required
        aria-label="6-digit code"
      />
      {error && (
        <p role="alert" className="rounded border border-red-500/30 bg-red-500/10 p-3 text-sm text-red-300">
          {error}
        </p>
      )}
      <button
        type="submit"
        disabled={busy || code.length !== 6}
        className="rounded-md bg-ember px-4 py-3 font-display text-xl tracking-widest text-white transition hover:bg-ember-bright disabled:cursor-not-allowed disabled:opacity-40"
      >
        {busy ? "Checking…" : "Verify"}
      </button>
      <button type="button" onClick={signOut} className="text-sm text-zinc-400 hover:text-white hover:underline">
        Sign out
      </button>
    </form>
  );
}
