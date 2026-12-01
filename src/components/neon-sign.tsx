// Red neon sign in script lettering. Each word is its own "tube" and
// flickers on separately, like a real sign warming up.
//
// Each tube is two stacked copies of the same word:
//   1. unlit glass (dark red, always visible)
//   2. lit tube: near-white core with a red glow (text-shadow)
// The flicker only animates the opacity of the lit layer.
function Tube({ word, className = "" }: { word: string; className?: string }) {
  return (
    <span className={`neon-tube ${className}`}>
      <span className="neon-glass">{word}</span>
      <span className="neon-lit" aria-hidden="true">
        <span className="neon-core">{word}</span>
      </span>
    </span>
  );
}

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
      <Tube word="Smoke" />
      <Tube word="Training" className="neon-late neon-buzz" />
    </div>
  );
}
