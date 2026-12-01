"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { createClient } from "@/lib/supabase/client";

type Enrollment = { factorId: string; qr: string; secret: string };

export function EnrollForm() {
  const router = useRouter();
  const [enrollment, setEnrollment] = useState<Enrollment | null>(null);
  const [code, setCode] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [showSecret, setShowSecret] = useState(false);

  async function start() {
    setError(null);
    setBusy(true);
    const supabase = createClient();
    try {
      // Clear any half-finished setups first (max 2 factors per user).
      const { data: factors } = await supabase.auth.mfa.listFactors();
      for (const f of factors?.all ?? []) {
        if (f.status !== "verified") await supabase.auth.mfa.unenroll({ factorId: f.id });
      }
      const { data, error } = await supabase.auth.mfa.enroll({
        factorType: "totp",
        friendlyName: `Authenticator ${new Date().toISOString().slice(0, 10)}`,
      });
      if (error || !data) {
        setError(error?.message ?? "Could not start setup.");
        return;
      }
      const raw = data.totp.qr_code;
      const qr = raw.startsWith("data:") ? raw : `data:image/svg+xml;utf-8,${encodeURIComponent(raw)}`;
      setEnrollment({ factorId: data.id, qr, secret: data.totp.secret });
    } finally {
      setBusy(false);
    }
  }

  async function verify(e: React.FormEvent) {
    e.preventDefault();
    if (!enrollment) return;
    setError(null);
    setBusy(true);
    const supabase = createClient();
    const { error } = await supabase.auth.mfa.challengeAndVerify({
      factorId: enrollment.factorId,
      code: code.trim(),
    });
    setBusy(false);
    if (error) {
      setError("That code didn't work. Try the newest code from the app.");
      setCode("");
      return;
    }
    router.replace("/account");
    router.refresh();
  }

  if (!enrollment) {
    return (
      <div className="flex flex-col gap-4">
        <p className="text-sm text-zinc-300">
          You&apos;ll need an authenticator app on your phone, such as Google Authenticator,
          Microsoft Authenticator or Authy.
        </p>
        {error && (
          <p role="alert" className="rounded border border-red-500/30 bg-red-500/10 p-3 text-sm text-red-300">
            {error}
          </p>
        )}
        <button
          type="button"
          onClick={start}
          disabled={busy}
          className="rounded-md bg-ember px-4 py-3 font-display text-xl tracking-widest text-white transition hover:bg-ember-bright disabled:opacity-40"
        >
          {busy ? "Starting…" : "Set up authenticator"}
        </button>
      </div>
    );
  }

  return (
    <form onSubmit={verify} className="flex flex-col gap-4">
      <ol className="list-decimal space-y-1 pl-5 text-sm text-zinc-300">
        <li>Open your authenticator app and add a new account.</li>
        <li>Scan this QR code.</li>
        <li>Enter the 6-digit code the app shows.</li>
      </ol>
      {/* eslint-disable-next-line @next/next/no-img-element -- data: URL from Supabase */}
      <img src={enrollment.qr} alt="QR code for your authenticator app" className="mx-auto h-48 w-48 rounded bg-white p-2" />
      <button type="button" onClick={() => setShowSecret((s) => !s)} className="text-xs text-zinc-400 hover:text-white hover:underline">
        {showSecret ? "Hide setup key" : "Can't scan? Show setup key"}
      </button>
      {showSecret && (
        <code className="break-all rounded bg-black/60 p-2 text-center font-mono text-sm text-zinc-200">
          {enrollment.secret}
        </code>
      )}
      <input
        className="field text-center font-mono text-2xl tracking-[0.5em]"
        inputMode="numeric"
        autoComplete="one-time-code"
        pattern="[0-9]{6}"
        maxLength={6}
        value={code}
        onChange={(e) => setCode(e.target.value.replace(/\D/g, ""))}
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
        className="rounded-md bg-ember px-4 py-3 font-display text-xl tracking-widest text-white transition hover:bg-ember-bright disabled:opacity-40"
      >
        {busy ? "Checking…" : "Turn on two-step login"}
      </button>
    </form>
  );
}
