import type { Metadata, Viewport } from "next";
import localFont from "next/font/local";
import "./globals.css";
import { meta, skip } from "@/content/copy";
import { SITE_URL } from "@/content/links";
import { DEVICE_SCRIPT } from "@/lib/platform";
import Toast from "@/components/demos/Toast";
import Analytics from "@/components/ui/Analytics";
import { PageEffects } from "@/components/ui/Client";

const serif = localFont({
  src: "./fonts/source-serif-4-latin-opsz-wght.woff2",
  weight: "400 700",
  display: "swap",
  variable: "--sift-serif",
  preload: true,
  fallback: ["New York", "ui-serif", "Georgia", "serif"],
  adjustFontFallback: "Times New Roman",
});

export const metadata: Metadata = {
  metadataBase: new URL(SITE_URL),
  title: meta.title,
  description: meta.pitch,
  alternates: { canonical: "/" },
  openGraph: { type: "website", siteName: "Sift", title: meta.title, description: meta.pitch, url: "/" },
  twitter: { card: "summary_large_image", title: meta.title, description: meta.pitch },
  robots: { index: true, follow: true },
};

export const viewport: Viewport = {
  width: "device-width",
  initialScale: 1,
  viewportFit: "cover",
  themeColor: [
    { media: "(prefers-color-scheme: light)", color: "#F4F6F6" },
    { media: "(prefers-color-scheme: dark)", color: "#0B0F10" },
  ],
};

// Sets data-theme before paint and marks JS so reveals can hide their resting state (spec §7).
const themeScript = `try{var t=localStorage.getItem("sift-theme");if(t==="light"||t==="dark")document.documentElement.dataset.theme=t}catch(e){}document.documentElement.classList.add("js");${DEVICE_SCRIPT}`;



export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="en" className={serif.variable} suppressHydrationWarning>
      <head>
        <script dangerouslySetInnerHTML={{ __html: themeScript }} />
        <meta name="sift-jsonld" content="" />
      </head>
      <body id="top">
        <a className="skip" href="#main">
          {skip}
        </a>
        {children}
        <Toast />
        <PageEffects />
        <Analytics />
      </body>
    </html>
  );
}
