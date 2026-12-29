import assert from "node:assert/strict";
import { test } from "node:test";
import { readingPosition, resume } from "../src/lib/reading.ts";

const chapters = [
  { id: "c1", blockIds: ["a", "b"] },
  { id: "c2", blockIds: ["c", "d"] },
];

test("retoma a posição vinda da web", () => {
  assert.deepEqual(resume(chapters, { chapterId: "c2", blockId: "d" }), { chapterId: "c2", blockId: "d" });
});

test("parágrafo movido é seguido; removido volta ao início do capítulo", () => {
  assert.deepEqual(resume(chapters, { chapterId: "c1", blockId: "c" }), { chapterId: "c1", blockId: null });
  assert.deepEqual(resume(chapters, { chapterId: "x", blockId: "c" }), { chapterId: "c2", blockId: "c" });
});

test("sem progresso começa no primeiro capítulo", () => {
  assert.deepEqual(resume(chapters), { chapterId: "c1", blockId: null });
  assert.equal(resume([]), null);
});

test("posição atual e percentual ficam nos limites", () => {
  const tops = [{ id: "a", top: 0 }, { id: "b", top: 500 }];
  assert.deepEqual(readingPosition(tops, 0, 400, 1000), { blockId: "a", percent: 40 });
  assert.deepEqual(readingPosition(tops, 600, 400, 1000), { blockId: "b", percent: 100 });
  assert.deepEqual(readingPosition([], 0, 400, 0), { blockId: undefined, percent: 0 });
});
