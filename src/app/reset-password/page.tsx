import type { Metadata } from "next";
import { NeonSign } from "@/components/neon-sign";
import { ResetForm } from "./reset-form";

export const metadata: Metadata = { title: "Set a new password | The Smoke Training" };

// Reached from the reset email link (via /auth/confirm), which signs the user
// in. src/proxy.ts sends anyone without a session back to /login.
export default function ResetPasswordPage() {
  return (
    <main className="flex flex-1 flex-col items-center px-5 pb-12 pt-10 md:pt-14">
      <NeonSign size="sm" />
      <section className="mt-10 w-full max-w-sm rounded-lg border border-white/10 bg-black/70 p-6 md:p-7">
        <ResetForm />
      </section>
    </main>
  );
}
