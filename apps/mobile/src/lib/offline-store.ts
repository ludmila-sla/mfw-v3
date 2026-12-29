import type { Schemas } from "@mfw/contracts";

export type Vault = {
  read(name: string): Promise<string | null>;
  write(name: string, content: string): Promise<void>;
  remove(name: string): Promise<void>;
  clear(): Promise<void>;
};

export type SavedChapter = { slug: string; chapterId: string; bookTitle: string; title: string };
export type SavedProgress = { chapterId: string; blockId: string; percent: number; readAt: string };

export type Remote = {
  authorize(deviceId: string): Promise<{ status: number; expiresAt?: number }>;
  sync(deviceId: string, events: Schemas["OfflineEvent"][]): Promise<{ status: number; done?: string[] }>;
  progress(slug: string, progress: SavedProgress): Promise<{ status: number }>;
};

type Index = {
  accountId: string | null;
  expiresAt: number;
  seenAt: number;
  chapters: SavedChapter[];
  events: Schemas["OfflineEvent"][];
  progress: Record<string, SavedProgress>;
};

const empty = (): Index => ({ accountId: null, expiresAt: 0, seenAt: 0, chapters: [], events: [], progress: {} });
const CLOCK_TOLERANCE = 5 * 60_000;
const BATCH = 50;
const file = (chapter: { slug: string; chapterId: string }) => `${chapter.slug}.${chapter.chapterId}`;

export function createOfflineStore(options: { vault: Vault; remote: Remote; deviceId: () => Promise<string>; now?: () => number }) {
  const { vault, remote, deviceId } = options;
  const now = options.now ?? Date.now;
  let queue: Promise<unknown> = Promise.resolve();

  function exclusive<T>(action: () => Promise<T>): Promise<T> {
    const result = queue.then(action, action);
    queue = result.catch(() => undefined);
    return result;
  }

  async function load(): Promise<Index> {
    const content = await vault.read("index");
    return content ? (JSON.parse(content) as Index) : empty();
  }

  const save = (index: Index) => vault.write("index", JSON.stringify(index));

  async function dropContent(index: Index) {
    for (const chapter of index.chapters) await vault.remove(file(chapter));
    index.chapters = [];
    index.expiresAt = 0;
  }

  async function valid(index: Index) {
    const time = now();
    if (time < index.seenAt - CLOCK_TOLERANCE || time >= index.expiresAt) return false;
    index.seenAt = Math.max(index.seenAt, time);
    await save(index);
    return true;
  }

  async function renew(index: Index) {
    const answer = await remote.authorize(await deviceId());
    if (answer.expiresAt) {
      index.expiresAt = answer.expiresAt;
      index.seenAt = now();
    } else if (answer.status === 403 || answer.status === 409) {
      await dropContent(index);
    }
    await save(index);
    return answer;
  }

  return {
    claim: (accountId: string) =>
      exclusive(async () => {
        let index = await load();
        if (index.accountId === accountId) return;
        if (index.accountId) {
          await vault.clear();
          index = empty();
        }
        await save({ ...index, accountId });
      }),

    download: (chapter: SavedChapter, content: Schemas["Chapter"]) =>
      exclusive(async () => {
        const index = await load();
        const answer = await renew(index);
        if (!answer.expiresAt) return answer.status;
        await vault.write(file(chapter), JSON.stringify(content));
        index.chapters = [...index.chapters.filter((item) => file(item) !== file(chapter)), chapter];
        await save(index);
        return 200;
      }),

    list: () =>
      exclusive(async () => {
        const index = await load();
        const active = index.chapters.length > 0 && (await valid(index));
        return { chapters: index.chapters, expired: index.chapters.length > 0 && !active, expiresAt: index.expiresAt };
      }),

    read: (slug: string, chapterId: string) =>
      exclusive(async () => {
        const index = await load();
        if (!(await valid(index))) return null;
        const content = await vault.read(file({ slug, chapterId }));
        return content ? { chapter: JSON.parse(content) as Schemas["Chapter"], progress: index.progress[slug] } : null;
      }),

    record: (event: Schemas["OfflineEvent"]) =>
      exclusive(async () => {
        const index = await load();
        index.events = [...index.events.filter((item) => item.eventId !== event.eventId), event];
        await save(index);
      }),

    remember: (slug: string, progress: SavedProgress) =>
      exclusive(async () => {
        const index = await load();
        index.progress[slug] = progress;
        await save(index);
      }),

    sync: () =>
      exclusive(async () => {
        const index = await load();
        if (!index.chapters.length && !index.events.length && !Object.keys(index.progress).length) return;
        for (const [slug, progress] of Object.entries(index.progress)) {
          const { status } = await remote.progress(slug, progress);
          if (status < 500 && status !== 401 && status !== 429) delete index.progress[slug];
        }
        await save(index);
        const device = await deviceId();
        if (index.events.length) await remote.authorize(device);
        while (index.events.length) {
          const answer = await remote.sync(device, index.events.slice(0, BATCH));
          if (!answer.done?.length) break;
          index.events = index.events.filter((event) => !answer.done!.includes(event.eventId));
          await save(index);
        }
        if (index.chapters.length) await renew(index);
      }),

    wipe: () => exclusive(() => vault.clear()),
  };
}
