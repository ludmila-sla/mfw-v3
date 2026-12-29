import assert from "node:assert/strict";
import { test } from "node:test";
import { createActiveTime } from "../src/lib/active-time.ts";

test("conta só o tempo ativo e fecha fatias de dez minutos", () => {
  let time = 0;
  let id = 0;
  const meter = createActiveTime({ now: () => time, id: () => `e${++id}` });
  time = 30_000;
  assert.equal(meter.tick(true).activeSeconds, 30);
  time = 60_000;
  assert.equal(meter.tick(false).activeSeconds, 30);
  time = 200_000;
  assert.equal(meter.tick(true).activeSeconds, 30);
  time = 600_000;
  meter.touch();
  const last = meter.tick(true);
  assert.equal(last.eventId, "e1");
  assert.equal(last.endedAt, 600_000);
  time = 630_000;
  const next = meter.tick(true);
  assert.deepEqual([next.eventId, next.startedAt, next.activeSeconds], ["e2", 600_000, 30]);
});

test("voltar ao app abre outra fatia, para não repetir o identificador já enviado", () => {
  let time = 0;
  let id = 0;
  const meter = createActiveTime({ now: () => time, id: () => `e${++id}` });
  time = 30_000;
  assert.equal(meter.tick(true).eventId, "e1");
  time = 90_000;
  meter.resume();
  time = 100_000;
  meter.touch();
  const event = meter.tick(true);
  assert.deepEqual([event.eventId, event.startedAt, event.activeSeconds], ["e2", 90_000, 10]);
});
