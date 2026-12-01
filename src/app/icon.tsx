import { ImageResponse } from "next/og";

export const size = { width: 512, height: 512 };
export const contentType = "image/png";

// App icon: red neon "ST" on black.
export default function Icon() {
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
          fontSize: 260,
          fontWeight: 700,
          fontStyle: "italic",
          textShadow: "0 0 18px #ff2d3d, 0 0 40px #e0001a",
          letterSpacing: -10,
        }}
      >
        ST
      </div>
    ),
    size,
  );
}
