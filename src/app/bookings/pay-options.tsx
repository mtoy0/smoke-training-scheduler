import { cashAppUrl } from "@/lib/cashapp";
import { appleCashSmsUrl, formatPhone, venmoUrl } from "@/lib/payments";

export type PaySettings = {
  cashapp_tag?: string | null;
  venmo_username?: string | null;
  applecash_phone?: string | null;
};

// Payment choices on an unpaid booking (ADR-025, ADR-027). Every link is
// built only from a format-checked value, to that service's own domain.
// The trainer still marks bookings paid on his Dashboard.
export function PayOptions({ settings }: { settings: PaySettings }) {
  const cashApp = cashAppUrl(settings.cashapp_tag);
  const venmo = venmoUrl(settings.venmo_username);
  const appleSms = appleCashSmsUrl(settings.applecash_phone);
  const applePhone = formatPhone(settings.applecash_phone);
  const btn = "rounded-md px-4 py-2 text-sm font-semibold transition hover:brightness-110";

  return (
    <div className="flex flex-col gap-2">
      <span className="text-xs uppercase tracking-wider text-zinc-500">How to pay</span>
      <div className="flex flex-wrap gap-2">
        {venmo && (
          <a href={venmo} target="_blank" rel="noopener noreferrer" className={`${btn} bg-[#008cff] text-white`}>
            Venmo @{settings.venmo_username}
          </a>
        )}
        {cashApp && (
          <a href={cashApp} target="_blank" rel="noopener noreferrer" className={`${btn} bg-[#00d64f] text-black`}>
            Cash App {settings.cashapp_tag}
          </a>
        )}
        {appleSms && (
          <a href={appleSms} className={`${btn} bg-white text-black`}>
            Apple Pay {applePhone}
          </a>
        )}
        <span className={`${btn} border border-white/20 font-normal text-zinc-200 hover:brightness-100`}>Cash at the session</span>
      </div>
      <span className="text-xs text-zinc-500">
        Put your name in the payment note.
        {appleSms && " Apple Pay: on iPhone, the button opens Messages. Tap +, then Apple Cash."}
      </span>
    </div>
  );
}
