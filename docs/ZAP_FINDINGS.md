# ZAP Baseline Findings

Control #16 · ADR-023. Passive OWASP ZAP baseline scans of `https://thesmoketraining.com/`, run from GitHub Actions. Every finding gets a decision: **fixed**, **accepted** (with reason and follow-up) or **false positive**. Overrides live in [`.zap/rules.tsv`](../.zap/rules.tsv).

## Scan 1: 2026-12-01 (run #1, 2 min 28 s)
**Result: 0 High · 2 Medium · 4 Low · 10 Informational**

| ID | Risk | ZAP rule | Where | Decision |
|---|---|---|---|---|
| F-1 | Medium | 10055 CSP: `script-src 'unsafe-inline'` | all pages | **Accepted (known gap, ADR-019).** Next.js inlines its startup scripts; removing `'unsafe-inline'` needs a per-request nonce, which makes every page render per request. Mitigations already in place: strict allowlist (self + Turnstile only), no user content is rendered as HTML, React escapes output. **Follow-up:** nonce-based CSP. Kept as WARN so it stays visible |
| F-2 | Medium | 10055 CSP: `style-src 'unsafe-inline'` | all pages | **Accepted.** Inline styles (React `style=` and Next font loading) can't run script; style injection risk is low with no user HTML. Revisit with F-1 |
| F-3 | Low | 90004 Cross-Origin-Resource-Policy missing | pages + `/_next/static/*` | **Fixed:** `Cross-Origin-Resource-Policy: same-origin` in `next.config.ts` (pages) and `netlify.toml` (static files) |
| F-3b | Low | 90004 Cross-Origin-Embedder-Policy missing | `/` | **Accepted.** COEP `require-corp` would block the Cloudflare Turnstile CAPTCHA iframe. It's only needed for cross-origin isolation features the app doesn't use |
| F-4 | Low | 10021 X-Content-Type-Options missing; 10063 Permissions-Policy missing | `/_next/static/*` only | **Fixed.** Netlify's CDN serves these files directly, so `next.config.ts` headers never reached them. Added the headers in `netlify.toml`. Pages already had both (confirmed live) |
| F-5 | Info | 10094 Base64 disclosure | a JS bundle | **False positive:** the evidence is the base64 *alphabet* (`A–Z a–z 0–9 + /`) inside a library, not encoded data |
| F-5 | Info | 90005 Sec-Fetch-* headers missing | `/`, robots, sitemap | **False positive:** these are *request* headers that browsers send; ZAP's spider doesn't send them |
| F-5 | Info | 10027 Suspicious comments | `/.netlify/scripts/hud` | **Not our code:** Netlify's injected toolbar/badge script. Turned off the "Powered by Netlify" badge to drop the third-party script |
| F-5 | Info | 10109 Modern web application; 10049 storable content; 10050 retrieved from cache; 10015 re-examine cache-control | various | **Informational.** Public pages and static files are cacheable by design (`public, max-age=0, must-revalidate` for pages; long cache for hashed static files). Signed-in pages send `private, no-store` (verified in DevTools) |

**What the scan did not cover:** pages behind sign-in (baseline doesn't log in). Those are covered by the database tests (25 access, 45 booking, 26 audit, 13 rate-limit) and manual review.

## Scan 2
_Re-run after deploying F-3/F-4 fixes. Expected: Lows for X-Content-Type-Options, Permissions-Policy and CORP gone; F-1/F-2/F-3b remain as WARN._
