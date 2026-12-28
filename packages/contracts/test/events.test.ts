import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

const yaml = readFileSync(new URL("../openapi/events.yaml", import.meta.url), "utf8");
const pattern = new RegExp(JSON.parse(yaml.match(/pattern: (".*")/)![1]));

test("type aceita sublinhado em qualquer segmento", () => {
  for (const type of ["book.published", "reading_session.closed", "reading_list.created"]) assert.match(type, pattern);
  for (const type of ["book", "Book.published", "book."]) assert.doesNotMatch(type, pattern);
});
