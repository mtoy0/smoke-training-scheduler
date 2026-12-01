import type { MetadataRoute } from "next";

// Lets the trainer and clients "Add to Home Screen" so it opens like an app.
export default function manifest(): MetadataRoute.Manifest {
  return {
    name: "The Smoke Training",
    short_name: "Smoke Training",
    description: "Book private and group MMA and fitness sessions.",
    start_url: "/start",
    display: "standalone",
    background_color: "#050506",
    theme_color: "#050506",
    icons: [
      { src: "/icon", sizes: "512x512", type: "image/png" },
      { src: "/apple-icon", sizes: "180x180", type: "image/png" },
    ],
  };
}
