const base = process.env.BASE_URL ?? "http://127.0.0.1:8080/v1";
const concurrency = Number(process.env.CONCURRENCY ?? 50);
const seconds = Number(process.env.DURATION_SECONDS ?? 30);
const targets = { p95: 300, errorRate: 0.001, requestsPerSecond: 200 };

const read = async (path) => {
  const response = await fetch(base + path);
  if (!response.ok) throw new Error(`${path}: ${response.status}`);
  return response.json();
};

const { items } = await read("/books");
if (!items.length) throw new Error("O catálogo está vazio: publique obras antes do teste.");
const paths = ["/categories", "/books", "/health"];
for (const { slug } of items.slice(0, 5)) {
  const book = await read(`/books/${slug}`);
  paths.push(`/books/${slug}`);
  if (book.chapters[0]) paths.push(`/books/${slug}/chapters/${book.chapters[0].id}`);
}

const times = [];
let errors = 0;
const started = Date.now();
const deadline = started + seconds * 1000;
await Promise.all(
  Array.from({ length: concurrency }, async (_, worker) => {
    for (let turn = worker; Date.now() < deadline; turn++) {
      const before = performance.now();
      try {
        const response = await fetch(base + paths[turn % paths.length]);
        await response.arrayBuffer();
        if (!response.ok) errors++;
      } catch {
        errors++;
      }
      times.push(performance.now() - before);
    }
  }),
);

times.sort((a, b) => a - b);
const at = (share) => Math.round(times[Math.floor((times.length - 1) * share)]);
const result = {
  requests: times.length,
  requestsPerSecond: Math.round(times.length / ((Date.now() - started) / 1000)),
  p50: at(0.5),
  p95: at(0.95),
  p99: at(0.99),
  errorRate: errors / times.length,
};
console.log(JSON.stringify({ concurrency, seconds, targets, result }));
const passed =
  result.p95 <= targets.p95 && result.errorRate <= targets.errorRate && result.requestsPerSecond >= targets.requestsPerSecond;
process.exit(passed ? 0 : 1);
