import { Suspense } from "react";
import { redirect } from "next/navigation";
import { requireUser } from "@/lib/mfa";

// Landing route after sign-in: trainer -> Dashboard, everyone else -> Book.
export default function StartPage() {
  return (
    <Suspense fallback={null}>
      <Route />
    </Suspense>
  );
}

async function Route(): Promise<never> {
  const { profile } = await requireUser("/start");
  redirect(profile?.role === "trainer" ? "/trainer" : "/book");
}
