// Red neon sign in script lettering. Each word is its own "tube" and
// flickers on separately, like a real sign warming up.
// Phones: two lines ("Smoke" / "Training"). Wider screens: one line.
export function NeonSign({ size = "lg" }: { size?: "sm" | "lg" }) {
  const big = size === "lg";
  return (
    <div
      role="img"
      aria-label="Smoke Training"
      className={`neon flex select-none flex-col items-center leading-[0.85] sm:flex-row sm:gap-[0.25em] sm:whitespace-nowrap ${
        big ? "text-[5.5rem] sm:text-[5.5rem] md:text-[8rem]" : "text-6xl sm:text-5xl md:text-6xl"
      }`}
    >
      <span className="neon-tube">Smoke</span>
      <span className="neon-tube neon-late neon-buzz">Training</span>
    </div>
  );
}
