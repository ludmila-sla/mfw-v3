"use client";

import Script from "next/script";
import { useEffect, useRef } from "react";
import type { Ad } from "@/lib/ads";

declare global {
  interface Window {
    adsbygoogle?: object[] & { requestNonPersonalizedAds?: number };
  }
}

export function AdSlot({ client, slot }: Ad) {
  const requested = useRef(false);

  useEffect(() => {
    if (requested.current) return;
    requested.current = true;
    try {
      const queue = (window.adsbygoogle ||= []);
      queue.requestNonPersonalizedAds = 1;
      queue.push({});
    } catch {
      requested.current = false;
    }
  }, []);

  return (
    <aside aria-label="Publicidade" className="ad">
      <p className="muted">Publicidade</p>
      <Script src={`https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js?client=${encodeURIComponent(client)}`} strategy="lazyOnload" crossOrigin="anonymous" />
      <ins className="adsbygoogle" style={{ display: "block" }} data-ad-client={client} data-ad-slot={slot} data-ad-format="auto" data-full-width-responsive="true" />
    </aside>
  );
}
