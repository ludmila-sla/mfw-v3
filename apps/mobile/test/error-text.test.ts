import assert from "node:assert/strict";
import { test } from "node:test";
import { errorText } from "../src/lib/error-text.ts";

test("mostra o erro do campo em vez da mensagem genérica", () => {
  assert.equal(errorText({ message: "Requisição inválida", fields: { phone: "Este número não pode ser usado." } }), "Este número não pode ser usado.");
});

test("sem campos usa a mensagem", () => {
  assert.equal(errorText({ message: "Indisponível" }), "Indisponível");
  assert.equal(errorText({ message: "Indisponível", fields: {} }), "Indisponível");
});
