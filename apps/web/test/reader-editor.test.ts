import assert from "node:assert/strict";
import { test } from "node:test";
import { isEmptyChapter, move, parseStored, updateBlock } from "../lib/blocks.ts";
import { defaultPrefs, parsePrefs } from "../lib/reader-prefs.ts";

test("preferências corrompidas voltam ao padrão", () => {
  for (const bad of [null, "x", 3, { size: "grande", family: "comic" }]) {
    assert.deepEqual(parsePrefs(bad), defaultPrefs);
  }
});

test("preferências fora do limite são ajustadas", () => {
  assert.equal(parsePrefs({ size: 999 }).size, 30);
  assert.equal(parsePrefs({ width: 1 }).width, 420);
});

test("editar e mover parágrafo preserva os IDs", () => {
  const blocks = [{ id: "a", text: "um" }, { id: "b", text: "dois" }];
  assert.deepEqual(updateBlock(blocks, "a", "novo")[0], { id: "a", text: "novo" });
  assert.deepEqual(move(blocks, "b", -1).map((b) => b.id), ["b", "a"]);
  assert.equal(move(blocks, "a", -1), blocks);
});

test("capítulo vazio e rascunho inválido", () => {
  assert.ok(isEmptyChapter({ id: "1", title: "t", blocks: [{ id: "a", text: "  " }] }));
  assert.ok(isEmptyChapter({ id: "1", title: "t", blocks: [] }));
  assert.equal(parseStored([{ id: 1 }]), null);
});
