import { createServer } from "node:http";
import { filterBooks } from "../lib/catalog.ts";
import { authors, books } from "../lib/data.ts";

const summary = (book: (typeof books)[number]) => ({
  slug: book.slug,
  title: book.title,
  author: { username: book.author, name: authors.find((a) => a.username === book.author)!.name },
  category: book.category,
  tags: book.tags,
  age: book.age,
  rating: book.rating,
  coverUrl: null,
});

const chapterSummary = ({ id, title, minutes, blocks }: (typeof books)[number]["chapters"][number]) => ({
  id,
  title,
  minutes,
  blockIds: blocks.map((block) => block.id),
});

type Draft = { id: string; title: string; status: string; blocks: unknown[]; version: number };
const studios = new Map<string, Draft[]>();

const studio = (token: string) => {
  if (!studios.has(token))
    studios.set(token, books[0].chapters.map(({ id, title, blocks }) => ({ id, title, blocks, status: "published", version: 0 })));
  return studios.get(token)!;
};

const accounts = new Map<string, Record<string, unknown>>();
const decided = new Set<string>();
const leaving = new Set<string>();
const exported = new Set<string>();
const responded = new Set<string>();
const openCase = { id: "c1", bookSlug: "obra", title: "Obra denunciada", status: "awaiting_response", allegation: "Trecho copiado", responseDueAt: "2099-01-01T00:00:00Z" };
const openReport = { id: "ana:book:1", targetType: "book", reporter: "ana", owner: "caio.meireles", reason: "plagiarism", details: "", evidence: { title: "Obra copiada" }, bookSlug: null, attachments: [], status: "open", createdAt: "2026-12-28T12:00:00Z", dueAt: "2027-01-02T12:00:00Z" };

type Shelf = { favorites: Set<string>; lists: { id: string; name: string; public: boolean; slugs: Set<string> }[] };
const shelves = new Map<string, Shelf>();

const shelf = (token: string) => {
  if (!shelves.has(token)) shelves.set(token, { favorites: new Set(), lists: [] });
  return shelves.get(token)!;
};

const pick = (slugs: Set<string>) => books.filter((b) => slugs.has(b.slug)).map(summary);

const relations = new Map<string, { following: Set<string>; blocked: Set<string> }>();

const relation = (token: string) => {
  if (!relations.has(token)) relations.set(token, { following: new Set(), blocked: new Set() });
  return relations.get(token)!;
};

const card = (username: string) => ({ ...authors.find((a) => a.username === username)!, avatarUrl: null });

const subscriptions = new Set<string>();
const withdrawals = new Map<string, Record<string, unknown>[]>();
const reported = new Set<string>();
const ratings = new Map<string, number>();
const inboxes = new Map<string, { read: boolean; preferences: Record<string, boolean> }>();

const inbox = (token: string) => {
  if (!inboxes.has(token))
    inboxes.set(token, { read: false, preferences: { followers: true, comments: true, likes: true, chapters: true, books: true } });
  return inboxes.get(token)!;
};

type Note = { id: string; text: string; spoiler: boolean; blockId: string | null; likes: number; liked: boolean };
const notes = new Map<string, Note[]>();

const account = (token: string) => {
  if (!accounts.has(token))
    accounts.set(token, { id: token, email: "ana@example.com", roles: ["reader"], status: "pending", phoneVerified: false, username: null, name: null, adultEligible: true, adultContent: false, suspended: false });
  return accounts.get(token)!;
};

createServer(async (request, response) => {
  let raw = "";
  for await (const chunk of request) raw += chunk;
  const body = raw ? JSON.parse(raw) : {};
  const token = request.headers.authorization?.replace("Bearer ", "");
  const reply = (status: number, payload?: unknown) => {
    response.writeHead(status, { "content-type": "application/json" });
    response.end(payload ? JSON.stringify(payload) : undefined);
  };
  const route = `${request.method} ${request.url}`;
  const profile = request.method === "GET" && request.url?.match(/^\/v1\/authors\/([^/]+)$/);
  if (profile) {
    const author = authors.find((a) => a.username === profile[1]);
    return author ? reply(200, { ...author, avatarUrl: null }) : reply(404, { code: "not_found", message: "Não encontrado", requestId: "stub" });
  }
  const url = new URL(request.url!, "http://stub");
  if (request.method === "GET" && url.pathname === "/v1/authors")
    return reply(200, { items: authors.map((a) => card(a.username)) });
  const missing = { code: "not_found", message: "Não encontrado", requestId: "stub" };
  if (request.method === "GET" && url.pathname === "/v1/categories")
    return reply(200, { items: [...new Set(books.map((b) => b.category))] });
  if (request.method === "GET" && url.pathname === "/v1/books") {
    const by = url.searchParams.get("author");
    const listed = books.filter((b) => b.age !== "18+" && (!by || b.author === by));
    const found = filterBooks(listed, url.searchParams.get("q") ?? "", url.searchParams.get("category"));
    return reply(200, { items: found.map(summary), nextCursor: null });
  }
  if (request.method === "GET" && url.pathname === "/v1/ads") return reply(200, { show: true });
  const talk = url.pathname.match(/^\/v1\/books\/[^/]+\/chapters\/([^/]+)\/comments$/);
  if (talk) {
    const all = notes.get(talk[1]) ?? [];
    const view = (note: Note) => ({ ...note, author: { username: "helena.vaz", name: "Helena Vaz" }, byBookAuthor: true, changed: false, canDelete: Boolean(token), createdAt: "2026-01-01T00:00:00Z" });
    if (request.method === "POST") {
      const note = { id: `nota-${talk[1]}-${all.length}`, text: body.text, spoiler: body.spoiler, blockId: body.blockId ?? null, likes: 0, liked: false };
      notes.set(talk[1], [note, ...all]);
      return reply(201, view(note));
    }
    const block = url.searchParams.get("block");
    const blockCounts: Record<string, number> = {};
    for (const note of all) if (note.blockId) blockCounts[note.blockId] = (blockCounts[note.blockId] ?? 0) + 1;
    return reply(200, { items: all.filter((n) => !block || n.blockId === block).map(view), nextCursor: null, blockCounts, total: all.length });
  }
  const page = request.method === "GET" && url.pathname.match(/^\/v1\/books\/([^/]+)(?:\/chapters\/([^/]+))?$/);
  if (page) {
    const book = books.find((b) => b.slug === page[1]);
    if (!book) return reply(404, missing);
    if (!page[2])
      return reply(200, { ...summary(book), synopsis: book.synopsis, warnings: book.warnings, chapters: book.chapters.map(chapterSummary) });
    const chapter = book.chapters.find((c) => c.id === page[2]);
    return chapter ? reply(200, { ...chapterSummary(chapter), blocks: chapter.blocks }) : reply(404, missing);
  }
  if (!token) return reply(401, { code: "unauthenticated", message: "Autenticação necessária", requestId: "stub" });
  const current = account(token);
  if (route === "GET /v1/subscription")
    return reply(200, { status: subscriptions.has(token) ? "active" : "inactive", premiumUntil: subscriptions.has(token) ? Date.UTC(2099, 0, 15) : null, priceCents: 1990 });
  if (route === "DELETE /v1/subscription") {
    subscriptions.delete(token);
    return reply(204);
  }
  if (route === "GET /v1/earnings") {
    const availableCents = token.includes("rich") ? 5000 : 0;
    return reply(200, { availableCents, pendingCents: 0, periods: [] });
  }
  const paid = withdrawals.get(token) ?? [];
  if (route === "GET /v1/withdrawals") return reply(200, { items: paid });
  if (route === "POST /v1/withdrawals") {
    withdrawals.set(token, [...paid, { id: body.requestId, amountCents: body.amountCents, pixKey: `***${body.pixKey.slice(-4)}`, status: "paid", createdAt: 0 }]);
    return reply(201, withdrawals.get(token)!.at(-1));
  }
  if (route === "POST /v1/me/reading/sessions") return reply(201, { sessionId: "s1", heartbeatSeconds: 1, idleSeconds: 120 });
  if (route === "POST /v1/me/reading/heartbeats")
    return token?.includes("elsewhere") ? reply(409, { code: "conflict", message: "conflict" }) : reply(200, { creditedSeconds: 1 });
  if (/^GET \/v1\/me\/books\/[^/]+\/stats$/.test(route))
    return reply(200, { readers: 2, seconds: 5400, chapters: [{ chapterId: "1", number: 1, title: "O silêncio", readers: 2, seconds: 5400 }] });
  if (route === "GET /v1/me/cases")
    return reply(200, { items: token?.startsWith("author-case") ? [responded.has(token) ? { ...openCase, status: "under_review", response: "Sou o autor" } : openCase] : [] });
  if (route === "POST /v1/me/cases/c1/response") {
    responded.add(token!);
    return reply(204);
  }
  if (token?.startsWith("admin")) {
    if (url.pathname === "/v1/admin/cases") return reply(200, { items: [] });
    if (url.pathname === "/v1/admin/indicators")
      return reply(200, { accounts: 3, suspendedAccounts: 0, publishedBooks: 1, openReports: 1, openCases: 0, readers30d: 2, readingSeconds30d: 60 });
    if (url.pathname === "/v1/admin/settings")
      return reply(200, { reading_heartbeat_seconds: 30, reading_idle_seconds: 120, reading_daily_limit_seconds: 57600, ad_every_chapters: 3 });
    if (route === "GET /v1/me") return reply(200, { ...current, roles: ["reader", "admin"], status: "active", username: "root" });
    if (url.pathname === "/v1/admin/reports") return reply(200, { items: decided.has(token) ? [] : [openReport] });
    if (url.pathname === "/v1/admin/users") return reply(200, { items: [], nextCursor: null });
    if (url.pathname === "/v1/admin/audit") return reply(200, { items: decided.has(token) ? [{ id: "a1", actor: "root", action: "report.resolved", data: {}, at: "2026-12-28T12:00:00Z" }] : [], nextCursor: null });
    if (route === "POST /v1/admin/reports/ana:book:1/decision" || route === "POST /v1/admin/reports/ana%3Abook%3A1/decision") {
      decided.add(token);
      return reply(204);
    }
  }
  if (route === "POST /v1/me/deletion") {
    leaving.add(token);
    return reply(200, { deleteAt: "2027-01-28T12:00:00Z" });
  }
  if (route === "DELETE /v1/me/deletion") {
    if (token.startsWith("leaving-late")) return reply(409, { code: "conflict", message: "Conflito" });
    leaving.delete(token);
    return reply(204);
  }
  if (route === "GET /v1/me" && token.startsWith("leaving"))
    return reply(200, { ...current, status: "active", username: "helena.vaz", deleteAt: leaving.has(token) || token.startsWith("leaving-late") ? "2027-01-28T12:00:00Z" : null });
  if (route.startsWith("GET /v1/test/exported/"))
    return reply(200, { asked: exported.has(route.split("/").pop()!) });
  if (route === "GET /v1/me/export" && token?.startsWith("limited")) return reply(429, { code: "rate_limited", message: "Muitas requisições" });
  if (route === "GET /v1/me/export") return reply(200, { account: { email: "ana@example.com" } });
  if (route === "GET /v1/export") {
    exported.add(token!);
    if (token.startsWith("leaving-late")) return reply(503, { code: "unavailable", message: "Indisponível" });
    return reply(200, { subscriptions: [], payments: [], earnings: { pendingCents: 0, availableCents: 0, periods: [] }, ledger: [], withdrawals: [], readingTime: [] });
  }
  if (route === "GET /v1/me") return reply(200, token.startsWith("author") ? { ...current, status: "active", username: "helena.vaz" } : current);
  const social = relation(token);
  const related = url.pathname.match(/^\/v1\/me\/(relations|following|blocks)\/([^/]+)$/);
  if (related) {
    const [, kind, username] = related;
    if (kind === "relations")
      return reply(200, { following: social.following.has(username), blocked: social.blocked.has(username) });
    const set = kind === "following" ? social.following : social.blocked;
    if (request.method === "PUT") set.add(username);
    else set.delete(username);
    if (kind === "blocks" && request.method === "PUT") social.following.delete(username);
    return reply(204);
  }
  const box = inbox(token);
  const actor = { username: "helena.vaz", name: "Helena Vaz" };
  const published = { slug: books[0].slug, title: books[0].title };
  if (request.method === "GET" && url.pathname === "/v1/me/notifications")
    return reply(200, {
      items: [{ id: "n1", type: "book", createdAt: "2026-01-01T12:00:00Z", read: box.read, actor, book: published }],
      nextCursor: null,
      unread: box.read ? 0 : 1,
    });
  if (route === "POST /v1/me/notifications/read") {
    box.read = true;
    return reply(204);
  }
  if (route === "GET /v1/me/notification-preferences") return reply(200, box.preferences);
  if (route === "PUT /v1/me/notification-preferences") {
    box.preferences = body;
    return reply(204);
  }
  if (request.method === "GET" && url.pathname === "/v1/me/feed")
    return reply(200, { items: [{ type: "book", createdAt: "2026-01-01T12:00:00Z", book: summary(books[0]) }], nextCursor: null });
  const rated = url.pathname.match(/^\/v1\/me\/ratings\/([^/]+)$/);
  if (rated) {
    const key = `${token}:${rated[1]}`;
    if (request.method === "GET") return reply(200, { stars: ratings.get(key) ?? null });
    if (request.method === "PUT") ratings.set(key, body.stars);
    else ratings.delete(key);
    return reply(204);
  }
  if (route === "POST /v1/reports") {
    const key = `${token}:${body.targetType}:${body.targetId}`;
    if (reported.has(key)) return reply(409, { code: "conflict", message: "Conflito com o estado atual", requestId: "stub" });
    reported.add(key);
    return reply(201, { id: key, status: "open", dueAt: "2026-01-06T00:00:00Z" });
  }
  if (route === "PUT /v1/me/adult-content") {
    current.adultContent = body.enabled;
    return reply(204);
  }
  if (route === "GET /v1/me/blocks") return reply(200, { items: [...social.blocked].map(card) });
  const mine = shelf(token);
  const listing = (items: unknown[]) => reply(200, { items, nextCursor: null });
  if (route.startsWith("GET /v1/me/progress/")) return reply(404, missing);
  if (url.pathname.startsWith("/v1/me/progress/"))
    return reply(200, { book: summary(books[0]), chapterNumber: 1, ...body });
  if (request.method === "GET" && /^\/v1\/me\/(progress|history|bookmarks\/[^/]+)$/.test(url.pathname)) return listing([]);
  if (request.method === "GET" && url.pathname === "/v1/me/favorites") return listing(pick(mine.favorites));
  const favorite = url.pathname.match(/^\/v1\/me\/favorites\/([^/]+)$/);
  if (favorite) {
    if (request.method === "GET") return reply(200, { favorite: mine.favorites.has(favorite[1]) });
    if (request.method === "PUT") mine.favorites.add(favorite[1]);
    else mine.favorites.delete(favorite[1]);
    return reply(204);
  }
  const view = (list: Shelf["lists"][number]) => ({ id: list.id, name: list.name, public: list.public, bookCount: list.slugs.size, preview: pick(list.slugs).slice(0, 4) });
  if (request.method === "GET" && url.pathname === "/v1/me/lists") return listing(mine.lists.map(view));
  if (route === "POST /v1/me/lists") {
    const list = { id: `lista-${mine.lists.length}`, name: body.name, public: body.public, slugs: new Set<string>() };
    mine.lists.push(list);
    return reply(201, view(list));
  }
  const entry = url.pathname.match(/^\/v1\/me\/lists\/([^/]+)\/books\/([^/]+)$/);
  if (entry) {
    const list = mine.lists.find((l) => l.id === entry[1]);
    if (!list) return reply(404, missing);
    if (request.method === "PUT") list.slugs.add(entry[2]);
    else list.slugs.delete(entry[2]);
    return reply(204);
  }
  const own = url.pathname.match(/^\/v1\/me\/books(?:\/([^/]+)(?:\/chapters(?:\/([^/]+))?)?)?$/);
  if (own) {
    const chapters = studio(token);
    const ownBook = {
      ...summary(books[0]),
      synopsis: books[0].synopsis,
      warnings: books[0].warnings,
      chapters: chapters.map(({ id, title, status }) => ({ id, title, status })),
      state: "published",
      version: 0,
      deleteAt: null,
    };
    if (!own[1]) return reply(200, { items: [{ ...summary(books[0]), state: "published", chapterCount: chapters.length }] });
    if (own[1] !== books[0].slug) return reply(404, missing);
    if (request.method === "POST") {
      const chapter = { id: `novo-${chapters.length}`, title: body.title, status: "draft", blocks: [], version: 0 };
      chapters.push(chapter);
      return reply(201, chapter);
    }
    if (!own[2]) return reply(200, ownBook);
    const chapter = chapters.find((c) => c.id === own[2]);
    return chapter ? reply(200, chapter) : reply(404, missing);
  }
  if (route === "POST /v1/me/phone" && body.phone.endsWith("0000"))
    return reply(429, { code: "rate_limited", message: "Muitas requisições", requestId: "stub" });
  if (route === "POST /v1/me/phone" || route === "DELETE /v1/auth/session") return reply(204);
  if (route === "POST /v1/me/phone/verify") {
    if (body.code !== "123456")
      return reply(400, { code: "validation_failed", message: "Requisição inválida", requestId: "stub", fields: { code: "Código inválido ou expirado" } });
    return reply(200, Object.assign(current, { phoneVerified: true }));
  }
  if (route === "POST /v1/me/registration") return reply(200, Object.assign(current, body, { status: "active" }));
  return reply(404, { code: "not_found", message: "Não encontrado", requestId: "stub" });
}).listen(3101, "127.0.0.1");
