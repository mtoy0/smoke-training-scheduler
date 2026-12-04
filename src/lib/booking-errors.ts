// Friendly messages for errors raised by the booking functions.
const MESSAGES: Record<string, string> = {
  not_signed_in: "Please sign in again.",
  no_profile: "Your account isn't set up yet. Contact the trainer.",
  slot_unavailable: "That slot is no longer available.",
  slot_in_past: "That slot has already started.",
  slot_taken: "That slot just filled up. Pick another time.",
  not_enough_spots: "Not enough spots left for your whole group. Try fewer people or another time.",
  already_booked: "You're already booked in this slot.",
  not_trainer: "Only the trainer can do that.",
  bad_booker_name: "Enter the person's name (up to 60 characters).",
  party_too_large: "That's more people than this slot allows.",
  bad_guest_name: "Each guest needs a name (up to 40 characters).",
  guest_count_mismatch: "Enter a name for each guest.",
  booking_not_found: "Booking not found.",
  not_cancellable: "That booking can't be cancelled.",
  too_late_to_cancel: "It's less than 12 hours before your session. Contact the trainer to cancel.",
  too_many_upcoming: "You already have 8 upcoming sessions booked. Cancel one or text the trainer to add more.",
  location_inactive: "That gym isn't on the active list. Pick another gym.",
  rate_limited: "Too many changes in a short time. Please wait a bit and try again, or text the trainer.",
};

export function bookingErrorMessage(raw: string | undefined): string {
  if (!raw) return "Something went wrong. Please try again.";
  const key = Object.keys(MESSAGES).find((k) => raw.includes(k));
  return key ? MESSAGES[key] : "Something went wrong. Please try again.";
}
