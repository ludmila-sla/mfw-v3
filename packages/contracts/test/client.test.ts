import assert from "node:assert/strict";
import { test } from "node:test";
import { createCoreClient } from "../src/index.ts";

function fakeCore(status: number, body: unknown) {
  const requests: Request[] = [];
  const client = createCoreClient({
    baseUrl: "http://core.test/v1",
    fetch: async (request) => {
      requests.push(request);
      return Response.json(body, { status });
    },
  });
  return { client, requests };
}

test("monta caminho e query a partir do contrato", async () => {
  const { client, requests } = fakeCore(200, { items: [], nextCursor: null });
  const { data } = await client.GET("/books", { params: { query: { q: "torre", limit: 5 } } });
  assert.equal(requests[0].url, "http://core.test/v1/books?q=torre&limit=5");
  assert.deepEqual(data, { items: [], nextCursor: null });
});

test("devolve o erro padronizado", async () => {
  const body = { code: "not_found", message: "Livro não encontrado", requestId: "r1" };
  const { client } = fakeCore(404, body);
  const { data, error } = await client.GET("/books/{slug}", { params: { path: { slug: "x" } } });
  assert.equal(data, undefined);
  assert.deepEqual(error, body);
});

test("escapa parâmetros de caminho", async () => {
  const { client, requests } = fakeCore(404, {});
  await client.GET("/authors/{username}", { params: { path: { username: "a/b" } } });
  assert.equal(requests[0].url, "http://core.test/v1/authors/a%2Fb");
});

for (const [name, response] of [
  ["sem corpo", () => new Response(null, { status: 502, headers: { "content-length": "0" } })],
  ["com HTML", () => new Response("<h1>Bad Gateway</h1>", { status: 502 })],
  ["com código desconhecido", () => Response.json({ code: "novo", message: "x", requestId: "r" }, { status: 502 })],
] as const) {
  test(`normaliza erro ${name}`, async () => {
    const client = createCoreClient({ baseUrl: "http://core.test/v1", fetch: async () => response() });
    const { error } = await client.GET("/health");
    assert.equal(error?.code, "internal");
    assert.equal(typeof error?.requestId, "string");
  });
}
