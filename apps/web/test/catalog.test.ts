import assert from "node:assert/strict";
import { test } from "node:test";
import { filterBooks } from "../lib/catalog.ts";

const list = [
  { title: "Órbita baixa", category: "Ficção científica", tags: ["espaço"], author: "caio.meireles" },
  { title: "Café frio", category: "Contos", tags: [], author: "nina.albuquerque" },
];

test("busca ignora acentos e caixa", () => {
  assert.equal(filterBooks(list, "ORBITA", null)[0].title, "Órbita baixa");
  assert.equal(filterBooks(list, "caio meireles", null).length, 1);
});

test("categoria e termo sem resultado", () => {
  assert.equal(filterBooks(list, "", "Contos").length, 1);
  assert.deepEqual(filterBooks(list, "orbita", "Contos"), []);
});

test("título longo não quebra a busca", () => {
  assert.deepEqual(filterBooks(list, "x".repeat(10_000), null), []);
});
