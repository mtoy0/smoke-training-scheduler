"use client";

import { useRef, useState } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { createClient } from "@/lib/supabase/client";
import { TURNSTILE_SITE_KEY } from "@/lib/env";
import { safeNextPath } from "@/lib/safe-redirect";
import { Turnstile, type TurnstileHandle } from "@/components/turnstile";

type Mode = "signin" | "signup";

export function LoginForm({ next }: { next?: string }) {
  const router = useRouter();
  const [mode, setMode] = useState<Mode>("signin");
  const [fullName, setFullName] = useState("");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const captcha = useRef<TurnstileHandle>(null);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState<{ kind: "error" | "info"; text: string } | null>(null);

  async function onSubmit(e: React.FormEvent) {
    e.preventDefault();
    setMessage(null);
    setBusy(true);
    const supabase = createClient();

    // Run the CAPTCHA now (on submit) instead of on page load.
    let captchaToken: string;
    try {
      captchaToken = await captcha.current!.getToken();
    } catch {
      setMessage({ kind: "error", text: "Security check failed. Please try again." });
      setBusy(false);
      return;
    }

    try {
      if (mode === "signin") {
        const { error } = await supabase.auth.signInWithPassword({
          email,
          password,
          options: { captchaToken },
        });
        if (error) {
          if (/captcha/i.test(error.message)) {
            // Safe to be specific: says nothing about whether the account exists.
            setMessage({ kind: "error", text: "Security check failed. Please try again." });
          } else {
            // Same message for wrong email or wrong password, so the form
            // doesn't reveal which emails have accounts.
            setMessage({ kind: "error", text: "Invalid email or password." });
          }
        } else {
          // If this account has two-step login, ask for the code next.
          const { data: aal } = await supabase.auth.mfa.getAuthenticatorAssuranceLevel();
          // Default landing: /start sends the trainer to the Dashboard
          // and clients to Book.
          const dest = next ? safeNextPath(next) : "/start";
          if (aal?.nextLevel === "aal2" && aal.currentLevel !== "aal2") {
            router.replace(`/mfa?next=${encodeURIComponent(dest)}`);
          } else {
            router.replace(dest);
          }
          router.refresh();
          return;
        }
      } else {
        const { error } = await supabase.auth.signUp({
          email,
          password,
          options: {
            captchaToken,
            emailRedirectTo: `${window.location.origin}/auth/confirm`,
            // Only the display name is sent. The role is always set to
            // "client" by the database, whatever is sent here.
            data: { full_name: fullName.trim().slice(0, 100) },
          },
        });
        if (error) {
          setMessage({ kind: "error", text: error.message });
        } else {
          setMessage({
            kind: "info",
            text: "Check your email for a link to confirm your account.",
          });
          setPassword("");
        }
      }
    } finally {
      setBusy(false);
    }
  }

  const inputClass = "field";

  return (
    <form onSubmit={onSubmit} className="flex w-full flex-col gap-4">
      <div>
        <h2 className="font-display text-4xl tracking-wide">
          {mode === "signin" ? "Sign in" : "Join the team"}
        </h2>
        <p className="text-sm text-zinc-400">
          {mode === "signin"
            ? "Welcome back. Let's get to work."
            : "Create your account to book sessions."}
        </p>
      </div>

      {mode === "signup" && (
        <label className="flex flex-col gap-1.5 text-sm text-zinc-300">
          Full name
          <input
            className={inputClass}
            value={fullName}
            onChange={(e) => setFullName(e.target.value)}
            maxLength={100}
            autoComplete="name"
            required
          />
        </label>
      )}

      <label className="flex flex-col gap-1.5 text-sm text-zinc-300">
        Email
        <input
          className={inputClass}
          type="email"
          value={email}
          onChange={(e) => setEmail(e.target.value)}
          autoComplete="email"
          required
        />
      </label>

      <label className="flex flex-col gap-1.5 text-sm text-zinc-300">
        Password
        <input
          className={inputClass}
          type="password"
          value={password}
          onChange={(e) => setPassword(e.target.value)}
          autoComplete={mode === "signin" ? "current-password" : "new-password"}
          minLength={12}
          required
        />
        {mode === "signin" && (
          <Link href="/forgot-password" className="self-end text-xs text-zinc-400 hover:text-white hover:underline">
            Forgot password?
          </Link>
        )}
        {mode === "signup" && (
          <span className="text-xs text-zinc-500">
            At least 12 characters, with upper and lower case letters, a number and a symbol.
          </span>
        )}
      </label>

      <Turnstile ref={captcha} siteKey={TURNSTILE_SITE_KEY} />

      {message && (
        <p
          role={message.kind === "error" ? "alert" : "status"}
          className={
            message.kind === "error"
              ? "rounded border border-red-500/30 bg-red-500/10 p-3 text-sm text-red-300"
              : "rounded border border-emerald-500/30 bg-emerald-500/10 p-3 text-sm text-emerald-300"
          }
        >
          {message.text}
        </p>
      )}

      <button
        type="submit"
        disabled={busy}
        className="rounded-md bg-ember px-4 py-3 font-display text-xl tracking-widest text-white transition hover:bg-ember-bright disabled:cursor-not-allowed disabled:opacity-40"
      >
        {busy ? "Checking…" : mode === "signin" ? "Sign in" : "Create account"}
      </button>

      <button
        type="button"
        className="text-sm text-zinc-400 underline-offset-4 hover:text-white hover:underline"
        onClick={() => {
          setMode(mode === "signin" ? "signup" : "signin");
          setMessage(null);
        }}
      >
        {mode === "signin" ? "New client? Create an account" : "Already have an account? Sign in"}
      </button>
    </form>
  );
}
