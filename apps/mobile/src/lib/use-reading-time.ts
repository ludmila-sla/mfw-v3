import { useEffect, useRef } from "react";
import { AppState } from "react-native";
import { api } from "./api";

export function useReadingTime(slug: string, chapterId: string, enabled: boolean) {
  const lastActivity = useRef(Date.now());

  useEffect(() => {
    if (!enabled) return;
    lastActivity.current = Date.now();
    let timer: ReturnType<typeof setInterval> | undefined;
    let stopped = false;
    let hidden = AppState.currentState !== "active";
    const watch = AppState.addEventListener("change", (next) => {
      if (next !== "active") hidden = true;
    });

    api.POST("/me/reading/sessions", { body: { slug, chapterId } }).then(
      ({ data }) => {
        if (!data || stopped) return;
        let seq = 0;
        timer = setInterval(async () => {
          const visible = !hidden && AppState.currentState === "active";
          hidden = AppState.currentState !== "active";
          seq += 1;
          const idleSeconds = Math.min(86400, Math.floor((Date.now() - lastActivity.current) / 1000));
          const beat = await api.POST("/me/reading/heartbeats", { body: { sessionId: data.sessionId, seq, visible, idleSeconds } }).catch(() => undefined);
          if (beat?.response.status === 409 && !stopped) clearInterval(timer);
        }, data.heartbeatSeconds * 1000);
      },
      () => undefined,
    );

    return () => {
      stopped = true;
      clearInterval(timer);
      watch.remove();
    };
  }, [slug, chapterId, enabled]);

  return () => void (lastActivity.current = Date.now());
}
