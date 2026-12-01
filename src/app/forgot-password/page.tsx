import type { Metadata } from "next";
import { NeonSign } from "@/components/neon-sign";
import { ForgotForm } from "./forgot-form";

export const metadata: Metadata = { title: "Forgot password | The Smoke Training" };

export default function ForgotPasswordPage() {
  return (
    <main className="flex flex-1 flex-col items-center px-5 pb-12 pt-10 md:pt-14">
      <NeonSign size="sm" />
      <section className="mt-10 w-full max-w-sm rounded-lg border border-white/10 bg-black/70 p-6 md:p-7">
        <ForgotForm />
      </section>
    </main>
  );
}
