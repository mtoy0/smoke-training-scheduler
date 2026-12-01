import type { Metadata, Viewport } from "next";
import { Bebas_Neue, Geist, Geist_Mono, Neonderthaw } from "next/font/google";
import { SmokeCanvas } from "@/components/smoke-canvas";
import "./globals.css";

const geistSans = Geist({
  variable: "--font-geist-sans",
  subsets: ["latin"],
});

const geistMono = Geist_Mono({
  variable: "--font-geist-mono",
  subsets: ["latin"],
});

// Condensed "fight poster" font for headings and buttons.
const bebas = Bebas_Neue({
  variable: "--font-bebas",
  weight: "400",
  subsets: ["latin"],
});

// Script font designed to look like bent neon tubing.
const neon = Neonderthaw({
  variable: "--font-neonderthaw",
  weight: "400",
  subsets: ["latin"],
});

export const metadata: Metadata = {
  title: "The Smoke Training",
  description: "Book private and group MMA and fitness sessions with The Smoke Training.",
};

export const viewport: Viewport = {
  themeColor: "#050506",
  width: "device-width",
  initialScale: 1,
};

export default function RootLayout({ children }: LayoutProps<"/">) {
  return (
    <html
      lang="en"
      className={`${geistSans.variable} ${geistMono.variable} ${bebas.variable} ${neon.variable} h-full antialiased`}
    >
      <body className="min-h-full flex flex-col">
        <SmokeCanvas />
        {children}
      </body>
    </html>
  );
}
