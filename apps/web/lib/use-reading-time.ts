"use client";

import { useEffect, useRef } from "react";
import { sendHeartbeat, startReading } from "@/app/(site)/biblioteca/actions";

const activity = ["scroll", "keydown", "pointerdown", "pointermove", "touchstart", "wheel"];

export function useReadingTime(slug: string, chapterId: string, enabled: boolean, onTakenOver: () => void) {
  const taken = useRef(onTakenOver);
  taken.current = onTakenOver;

  useEffect(() => {
    if (!enabled) return;
    let timer = 0;
    let stopped = false;
    let lastActivity = Date.now();
    let hidden = document.visibilityState !== "visible";
    const touch = () => { lastActivity = Date.now(); };
    const watch = () => { if (document.visibilityState !== "visible") hidden = true; };
    activity.forEach((name) => window.addEventListener(name, touch, { passive: true }));
    document.addEventListener("visibilitychange", watch);

    startReading(slug, chapterId).then((session) => {
      if (!session || stopped) return;
      let seq = 0;
      timer = window.setInterval(async () => {
        const visible = !hidden && document.visibilityState === "visible";
        hidden = document.visibilityState !== "visible";
        seq += 1;
        const status = await sendHeartbeat({ sessionId: session.sessionId, seq, visible, idleSeconds: Math.min(86400, Math.floor((Date.now() - lastActivity) / 1000)) });
        if (status !== 409 || stopped) return;
        window.clearInterval(timer);
        taken.current();
      }, session.heartbeatSeconds * 1000);
    });

    return () => {
      stopped = true;
      window.clearInterval(timer);
      activity.forEach((name) => window.removeEventListener(name, touch));
      document.removeEventListener("visibilitychange", watch);
    };
  }, [slug, chapterId, enabled]);
}
