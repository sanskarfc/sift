import { ImageResponse } from "next/og";
import { readFile } from "node:fs/promises";
import { join } from "node:path";
import { meta } from "@/content/copy";

export const dynamic = "force-static";
export const alt = meta.pitch;
export const size = { width: 1200, height: 630 };
export const contentType = "image/png";

const fonts = join(process.cwd(), "node_modules", "@fontsource");

export default async function OG() {
  const [serif, inter, mono, icon] = await Promise.all([
    readFile(join(fonts, "source-serif-4/files/source-serif-4-latin-600-normal.woff")),
    readFile(join(fonts, "inter/files/inter-latin-600-normal.woff")),
    readFile(join(fonts, "jetbrains-mono/files/jetbrains-mono-latin-400-normal.woff")),
    readFile(join(process.cwd(), "app", "apple-icon.png")),
  ]);
  const u = (c: string) => ({ borderBottom: `4px solid ${c}`, paddingBottom: 2, marginRight: 16 });
  return new ImageResponse(
    (
      <div
        style={{
          width: "100%",
          height: "100%",
          display: "flex",
          flexDirection: "column",
          padding: "64px 80px",
          backgroundColor: "#0B0F10",
          backgroundImage: "radial-gradient(720px 480px at 50% -80px, rgba(76,214,208,.16), rgba(76,214,208,0))",
          color: "#fff",
          fontFamily: "Inter",
        }}
      >
        <div style={{ display: "flex", alignItems: "center", gap: 24 }}>
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img src={`data:image/png;base64,${icon.toString("base64")}`} width={88} height={88} style={{ borderRadius: 20 }} alt="" />
          <span style={{ fontSize: 44, fontWeight: 600 }}>Sift</span>
        </div>
        <div style={{ marginTop: 48, fontFamily: "JetBrains Mono", fontSize: 26, color: "#7F8A8B" }}>was invoice (3).pdf</div>
        <div style={{ display: "flex", flexWrap: "wrap", marginTop: 18, fontSize: 58, fontWeight: 600, lineHeight: 1.25 }}>
          <span style={u("#0A84FF")}>Nimbus Cloud Services</span>
          <span style={u("#BF5AF2")}>Invoice</span>
          <span style={u("#FF9F0A")}>2026-10-02</span>
          <span style={{ ...u("#30D158"), marginRight: 0 }}>$138.80</span>
          <span style={{ color: "#7F8A8B" }}>.pdf</span>
        </div>
        <div style={{ marginTop: "auto", fontFamily: "Source Serif 4", fontSize: 34, fontWeight: 600 }}>{`${meta.title.split(" — ")[1]}.`}</div>
        <div style={{ fontSize: 24, color: "#A3ADAE", marginTop: 8, fontWeight: 600 }}>Free and open source for Mac.</div>
      </div>
    ),
    {
      ...size,
      fonts: [
        { name: "Source Serif 4", data: serif, weight: 600 },
        { name: "Inter", data: inter, weight: 600 },
        { name: "JetBrains Mono", data: mono, weight: 400 },
      ],
    },
  );
}
