"use client";

import { useRef, useState } from "react";
import Link from "next/link";
import { createClient } from "@/lib/supabase/client";
import { TURNSTILE_SITE_KEY } from "@/lib/env";
import { Turnstile, type TurnstileHandle } from "@/components/turnstile";

export function ForgotForm() {
  const captcha = useRef<TurnstileHandle>(null);
  const [email, setEmail] = useState("");
  const [busy, setBusy] = useState(false);
  const [sent, setSent] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function onSubmit(e: React.FormEvent) {
    e.preventDefault();
    setError(null);
    setBusy(true);
    try {
      let captchaToken: string;
      try {
        captchaToken = await captcha.current!.getToken();
      } catch {
        setError("Security check failed. Please try again.");
        return;
      }
      const supabase = createClient();
      const { error } = await supabase.auth.resetPasswordForEmail(email, {
        captchaToken,
        redirectTo: `${window.location.origin}/auth/confirm?next=/reset-password`,
      });
      if (error && /captcha/i.test(error.message)) {
        setError("Security check failed. Please try again.");
        return;
      }
      // Same message whether or not the email has an account, so this form
      // can't be used to find out who's a client. Rate-limit errors also
      // land here on purpose.
      setSent(true);
    } finally {
      setBusy(false);
    }
  }

  if (sent) {
    return (
      <div className="flex flex-col gap-4">
        <h2 className="font-display text-4xl tracking-wide">Check your email</h2>
        <p className="text-sm text-zinc-300">
          If an account exists for <span className="text-white">{email}</span>, we sent a link to
          reset your password. It expires in 15 minutes. Open it on this device.
        </p>
        <Link href="/login" className="text-sm text-zinc-400 hover:text-white hover:underline">
          Back to sign in
        </Link>
      </div>
    );
  }

  return (
    <form onSubmit={onSubmit} className="flex w-full flex-col gap-4">
      <div>
        <h2 className="font-display text-4xl tracking-wide">Forgot password</h2>
        <p className="text-sm text-zinc-400">Enter your email and we&apos;ll send you a reset link.</p>
      </div>
      <label className="flex flex-col gap-1.5 text-sm text-zinc-300">
        Email
        <input
          className="field"
          type="email"
          value={email}
          onChange={(e) => setEmail(e.target.value)}
          autoComplete="email"
          required
        />
      </label>
      <Turnstile ref={captcha} siteKey={TURNSTILE_SITE_KEY} />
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
        {busy ? "Checking…" : "Send reset link"}
      </button>
      <Link href="/login" className="text-center text-sm text-zinc-400 hover:text-white hover:underline">
        Back to sign in
      </Link>
    </form>
  );
}
