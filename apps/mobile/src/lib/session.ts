import { createCoreClient } from "@mfw/contracts";

export type TokenStore = {
  get(): Promise<string | null>;
  set(token: string): Promise<void>;
  delete(): Promise<void>;
};

export function createSession(options: {
  baseUrl: string;
  store: TokenStore;
  onExpired: () => void;
  fetch?: (request: Request) => Promise<Response>;
}) {
  const { store } = options;
  const client = createCoreClient({ baseUrl: options.baseUrl, fetch: options.fetch });
  client.use({
    async onRequest({ request }) {
      const token = await store.get();
      if (token) request.headers.set("authorization", `Bearer ${token}`);
      return request;
    },
    async onResponse({ request, response }) {
      if (response.status !== 401) return;
      const sent = request.headers.get("authorization");
      const token = await store.get();
      if (!token || sent !== `Bearer ${token}`) return;
      await store.delete();
      options.onExpired();
    },
  });
  return { client, store };
}
