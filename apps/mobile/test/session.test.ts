import assert from "node:assert/strict";
import { test } from "node:test";
import { createSession } from "../src/lib/session.ts";

function setup(status: number, initial: string | null) {
  let token = initial;
  let expired = 0;
  const sent: (string | null)[] = [];
  const session = createSession({
    baseUrl: "http://core.test/v1",
    store: {
      get: async () => token,
      set: async (value) => void (token = value),
      delete: async () => void (token = null),
    },
    onExpired: () => expired++,
    fetch: async (request) => {
      sent.push(request.headers.get("authorization"));
      return Response.json({ code: "unauthenticated", message: "x", requestId: "r" }, { status });
    },
  });
  return { session, sent, token: () => token, expired: () => expired };
}

test("sessão expirada apaga o token e avisa uma vez", async () => {
  const run = setup(401, "abc");
  await run.session.client.GET("/me");
  await run.session.client.GET("/me");
  assert.deepEqual(run.sent, ["Bearer abc", null]);
  assert.equal(run.token(), null);
  assert.equal(run.expired(), 1);
});

test("falha do servidor mantém a sessão", async () => {
  const run = setup(503, "abc");
  await run.session.client.GET("/me");
  assert.equal(run.token(), "abc");
  assert.equal(run.expired(), 0);
});

test("401 sem sessão não dispara expiração", async () => {
  const run = setup(401, null);
  await run.session.client.GET("/me");
  assert.equal(run.expired(), 0);
});
