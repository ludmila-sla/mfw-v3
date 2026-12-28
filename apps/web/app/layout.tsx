import type { Metadata } from "next";
import { Inter, Literata, Outfit } from "next/font/google";
import { themeCss } from "@mfw/design-tokens";
import { themeBootScript } from "@/lib/theme";
import "./globals.css";

const ui = Inter({ subsets: ["latin"], variable: "--font-ui" });
const display = Outfit({ subsets: ["latin"], variable: "--font-display" });
const reading = Literata({ subsets: ["latin"], variable: "--font-reading" });

export const metadata: Metadata = {
  title: { default: "MFW — Rede social literária", template: "%s · MFW" },
  description: "Uma rede social para quem escreve, lê e compartilha histórias.",
};

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="pt-BR" className={`${ui.variable} ${display.variable} ${reading.variable}`} suppressHydrationWarning>
      <head>
        <style dangerouslySetInnerHTML={{ __html: themeCss() }} />
        <script dangerouslySetInnerHTML={{ __html: themeBootScript }} />
      </head>
      <body>{children}</body>
    </html>
  );
}
