import type { NextConfig } from "next";
import { PHASE_DEVELOPMENT_SERVER } from "next/constants";

// ---------------------------------------------------------------------------
// Security headers (Phase 6, control #12, ADR-019)
//
// Sent on every response. What each one stops:
//   Content-Security-Policy   which sources the browser may load scripts,
//                             frames, styles and API calls from (limits XSS
//                             and data exfiltration)
//   frame-ancestors / X-Frame-Options
//                             other sites framing the login page
//                             (clickjacking)
//   Strict-Transport-Security always use HTTPS (production only)
//   X-Content-Type-Options    browser guessing file types (MIME sniffing)
//   Referrer-Policy           full URLs leaking to other sites
//   Permissions-Policy        camera, mic, location, payment APIs (unused)
//   Cross-Origin-Opener-Policy
//   Cross-Origin-Resource-Policy   other sites loading our files
//                             other windows getting a handle on this one
// ---------------------------------------------------------------------------

const supabase = process.env.NEXT_PUBLIC_SUPABASE_URL ?? "";
const supabaseWs = supabase.replace(/^https:/, "wss:");
const TURNSTILE = "https://challenges.cloudflare.com";

// Dev vs production comes from how Next.js was started (next dev vs
// next build/start), not from NODE_ENV, which can be set differently
// on each machine.
function buildCsp(isDev: boolean) {
  return [
    "default-src 'self'",
    // 'unsafe-inline' is needed for Next.js's inline bootstrap scripts without
    // per-request nonces. Known gap; nonce-based CSP is the follow-up (ADR-019).
    // 'unsafe-eval' only in dev (React's dev tooling); never in production.
    `script-src 'self' 'unsafe-inline' ${TURNSTILE}${isDev ? " 'unsafe-eval'" : ""}`,
    "style-src 'self' 'unsafe-inline'",
    "img-src 'self' data: blob:",
    "font-src 'self'",
    `connect-src 'self' ${supabase} ${supabaseWs}${isDev ? " ws:" : ""}`,
    `frame-src ${TURNSTILE}`,
    "worker-src 'self' blob:",
    "object-src 'none'",
    "base-uri 'self'",
    "form-action 'self'",
    "frame-ancestors 'none'",
    ...(isDev ? [] : ["upgrade-insecure-requests"]),
  ].join("; ");
}

function securityHeaders(isDev: boolean) {
  return [
    { key: "Content-Security-Policy", value: buildCsp(isDev) },
    { key: "X-Frame-Options", value: "DENY" },
    { key: "X-Content-Type-Options", value: "nosniff" },
    { key: "Referrer-Policy", value: "strict-origin-when-cross-origin" },
    {
      key: "Permissions-Policy",
      value:
        "camera=(), microphone=(), geolocation=(), payment=(), usb=(), interest-cohort=()",
    },
    { key: "Cross-Origin-Opener-Policy", value: "same-origin" },
    // Other sites may not embed this site's pages or files (ZAP 90004).
    { key: "Cross-Origin-Resource-Policy", value: "same-origin" },
    // HSTS only over real HTTPS; on localhost it would just be ignored or
    // stick to the dev hostname. 1 year; add "preload" once the custom domain
    // is permanent.
    ...(isDev
      ? []
      : [
          {
            key: "Strict-Transport-Security",
            value: "max-age=31536000; includeSubDomains",
          },
        ]),
  ];
}

export default function config(phase: string): NextConfig {
  const isDev = phase === PHASE_DEVELOPMENT_SERVER;
  return {
    cacheComponents: true,
    partialPrefetching: true,
    poweredByHeader: false, // don't advertise "X-Powered-By: Next.js"
    turbopack: {
      rules: {
        "*.css": {
          loaders: ["@tailwindcss/turbopack"],
          as: "*.css",
        },
      },
    },
    async headers() {
      return [{ source: "/:path*", headers: securityHeaders(isDev) }];
    },
  };
}
