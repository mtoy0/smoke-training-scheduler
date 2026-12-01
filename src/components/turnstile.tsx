"use client";

import { useEffect, useImperativeHandle, useRef, type Ref } from "react";

// Cloudflare Turnstile CAPTCHA, run on demand.
//
// The widget is created hidden and only runs when the form calls getToken()
// (on "Sign in" / "Create account"). With appearance "interaction-only",
// Cloudflare shows the box only if it actually needs the person to click it;
// most people never see it. Nothing visible loads with the page, which also
// avoids a Chrome/AMD GPU glitch where the CAPTCHA iframe left a ghost
// rectangle on screen.
//
// Tokens are single-use: getToken() resets the widget and fetches a new one.

type TurnstileApi = {
  render: (el: HTMLElement, opts: Record<string, unknown>) => string;
  execute: (widgetId: string) => void;
  reset: (widgetId: string) => void;
  remove: (widgetId: string) => void;
};

declare global {
  interface Window {
    turnstile?: TurnstileApi;
  }
}

export type TurnstileHandle = {
  getToken: () => Promise<string>;
};

const SCRIPT_SRC = "https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit";
const TOKEN_TIMEOUT_MS = 30_000;

function loadScript(): Promise<void> {
  if (window.turnstile) return Promise.resolve();
  const existing = document.querySelector<HTMLScriptElement>(`script[src="${SCRIPT_SRC}"]`);
  if (existing) {
    return new Promise((resolve, reject) => {
      existing.addEventListener("load", () => resolve());
      existing.addEventListener("error", () => reject(new Error("Could not load CAPTCHA")));
    });
  }
  return new Promise((resolve, reject) => {
    const s = document.createElement("script");
    s.src = SCRIPT_SRC;
    s.async = true;
    s.onload = () => resolve();
    s.onerror = () => reject(new Error("Could not load CAPTCHA"));
    document.head.appendChild(s);
  });
}

export function Turnstile({ siteKey, ref }: { siteKey: string; ref?: Ref<TurnstileHandle> }) {
  const container = useRef<HTMLDivElement>(null);
  const widgetId = useRef<string | null>(null);
  const pending = useRef<{ resolve: (t: string) => void; reject: (e: Error) => void } | null>(null);
  const ready = useRef<Promise<void> | null>(null);

  useEffect(() => {
    let cancelled = false;
    ready.current = loadScript().then(() => {
      // React dev mode mounts components twice; the first, cancelled mount
      // just stops here quietly.
      if (cancelled) return;
      if (!container.current || !window.turnstile) {
        throw new Error("CAPTCHA unavailable");
      }
      if (widgetId.current) return;
      widgetId.current = window.turnstile.render(container.current, {
        sitekey: siteKey,
        theme: "dark",
        execution: "execute",
        appearance: "interaction-only",
        callback: (token: string) => {
          pending.current?.resolve(token);
          pending.current = null;
        },
        "error-callback": (code: string) => {
          console.error("[Turnstile] error code:", code);
          pending.current?.reject(new Error(`captcha error ${code}`));
          pending.current = null;
        },
        "expired-callback": () => {
          if (widgetId.current) window.turnstile?.reset(widgetId.current);
        },
      });
    });
    ready.current.catch((err) => console.error("[Turnstile]", err));

    return () => {
      cancelled = true;
      if (widgetId.current && window.turnstile) {
        window.turnstile.remove(widgetId.current);
        widgetId.current = null;
      }
    };
  }, [siteKey]);

  useImperativeHandle(ref, () => ({
    async getToken() {
      await ready.current;
      const id = widgetId.current;
      if (!id || !window.turnstile) throw new Error("CAPTCHA unavailable");
      window.turnstile.reset(id); // tokens are single-use
      return new Promise<string>((resolve, reject) => {
        const timer = setTimeout(() => {
          pending.current = null;
          reject(new Error("captcha timeout"));
        }, TOKEN_TIMEOUT_MS);
        pending.current = {
          resolve: (t) => {
            clearTimeout(timer);
            resolve(t);
          },
          reject: (e) => {
            clearTimeout(timer);
            reject(e);
          },
        };
        window.turnstile!.execute(id);
      });
    },
  }));

  // Empty unless Cloudflare needs the person to interact.
  return <div ref={container} className="flex justify-center empty:hidden" />;
}
