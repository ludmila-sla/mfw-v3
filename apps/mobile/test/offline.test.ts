import assert from "node:assert/strict";
import { test } from "node:test";
import { createOfflineStore, type Remote } from "../src/lib/offline-store.ts";

const chapter = { slug: "obra", chapterId: "c1", bookTitle: "Obra", title: "Um" };
const content = { id: "c1", title: "Um", minutes: 1, blockIds: ["a"], blocks: [{ id: "a", text: "Texto" }] };
const event = { eventId: "evento-0001", slug: "obra", chapterId: "c1", startedAt: 0, endedAt: 60_000, activeSeconds: 60 };

function setup() {
  const files = new Map<string, string>();
  const state = { time: 1_000_000, online: true, premium: true, sent: [] as string[] };
  const online = () => {
    if (!state.online) throw new Error("sem rede");
  };
  const remote: Remote = {
    authorize: async () => (online(), state.premium ? { status: 200, expiresAt: state.time + 1000_000 } : { status: 403 }),
    sync: async (_, events) => (online(), state.sent.push(...events.map((item) => item.eventId)), { status: 200, done: events.map((item) => item.eventId) }),
    progress: async () => (online(), { status: 200 }),
  };
  const store = createOfflineStore({
    vault: {
      read: async (name) => files.get(name) ?? null,
      write: async (name, value) => void files.set(name, value),
      remove: async (name) => void files.delete(name),
      clear: async () => files.clear(),
    },
    remote,
    deviceId: async () => "aparelho",
    now: () => state.time,
  });
  return { store, state, files };
}

test("sem rede: lê o que foi baixado e guarda o tempo para depois", async () => {
  const { store, state } = setup();
  await store.download(chapter, content);
  state.online = false;
  assert.equal((await store.read("obra", "c1"))?.chapter.title, "Um");
  await store.record(event);
  await assert.rejects(store.sync());
  state.online = true;
  await store.sync();
  assert.deepEqual(state.sent, ["evento-0001"]);
});

test("lote já enviado não é reenviado", async () => {
  const { store, state } = setup();
  await store.download(chapter, content);
  await store.record(event);
  await store.record(event);
  await store.sync();
  await store.sync();
  assert.deepEqual(state.sent, ["evento-0001"]);
});

test("autorização vencida bloqueia a leitura, mesmo atrasando o relógio", async () => {
  const { store, state } = setup();
  await store.download(chapter, content);
  state.time += 2000_000;
  assert.equal(await store.read("obra", "c1"), null);
  assert.equal((await store.list()).expired, true);
  state.time = 1_000_000;
  await store.read("obra", "c1");
  state.time -= 3600_000;
  assert.equal(await store.read("obra", "c1"), null);
});

test("assinatura encerrada apaga o conteúdo na sincronização", async () => {
  const { store, state, files } = setup();
  await store.download(chapter, content);
  state.premium = false;
  await store.sync();
  assert.equal(files.has("obra.c1"), false);
  assert.deepEqual((await store.list()).chapters, []);
});

test("outra conta não herda o conteúdo", async () => {
  const { store, files } = setup();
  await store.claim("a");
  await store.download(chapter, content);
  await store.claim("b");
  assert.equal(files.has("obra.c1"), false);
});
