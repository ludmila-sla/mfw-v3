const SLICE_MS = 10 * 60_000;
const IDLE_MS = 2 * 60_000;

export function createActiveTime(options: { now: () => number; id: () => string }) {
  let slice = start();
  let last = options.now();
  let touchedAt = last;

  function start() {
    const startedAt = options.now();
    return { eventId: options.id(), startedAt, activeMs: 0 };
  }

  function snapshot(endedAt: number) {
    return { eventId: slice.eventId, startedAt: slice.startedAt, endedAt, activeSeconds: Math.floor(slice.activeMs / 1000) };
  }

  return {
    touch: () => void (touchedAt = options.now()),
    resume() {
      slice = start();
      last = touchedAt = slice.startedAt;
    },
    tick(visible: boolean) {
      const time = options.now();
      if (visible && time - touchedAt < IDLE_MS) slice.activeMs += Math.max(0, time - last);
      last = time;
      const event = snapshot(time);
      if (time - slice.startedAt >= SLICE_MS) slice = start();
      return event;
    },
  };
}
