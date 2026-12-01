import Link from "next/link";

// Simple top nav for signed-in pages.
export function AppNav({ role }: { role?: string | null }) {
  const link = "rounded-md px-3 py-1.5 text-sm text-zinc-300 transition hover:bg-white/10 hover:text-white";
  return (
    <nav className="flex flex-wrap justify-center gap-1">
      {role === "trainer" && <Link href="/trainer" className={link}>Dashboard</Link>}
      <Link href="/book" className={link}>Book</Link>
      <Link href="/bookings" className={link}>My bookings</Link>
      {role === "operator" && <Link href="/audit" className={link}>Audit log</Link>}
      <Link href="/account" className={link}>Account</Link>
    </nav>
  );
}
