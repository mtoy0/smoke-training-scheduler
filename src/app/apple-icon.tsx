import { ImageResponse } from "next/og";

export const size = { width: 180, height: 180 };
export const contentType = "image/png";

// App icon: red neon "ST" on black.
export default function AppleIcon() {
  return new ImageResponse(
    (
      <div
        style={{
          width: "100%",
          height: "100%",
          display: "flex",
          alignItems: "center",
          justifyContent: "center",
          background: "#050506",
          color: "#fff1f1",
          fontSize: 92,
          fontWeight: 700,
          fontStyle: "italic",
          textShadow: "0 0 8px #ff2d3d, 0 0 16px #e0001a",
          letterSpacing: -4,
        }}
      >
        ST
      </div>
    ),
    size,
  );
}
