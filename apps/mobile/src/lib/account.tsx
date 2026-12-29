import type { Schemas } from "@mfw/contracts";
import { createContext, use, useCallback, useEffect, useState, type ReactNode } from "react";
import { AppState } from "react-native";
import { api, onSessionExpired, session } from "./api";
import { deviceId, offline } from "./offline";

export type AccountState =
  | { status: "loading" }
  | { status: "signedOut"; expired?: boolean }
  | { status: "unavailable" }
  | { status: "signedIn"; account: Schemas["Account"] };

type AccountContext = {
  state: AccountState;
  reload: () => Promise<void>;
  signIn: (idToken: string) => Promise<string | null>;
  signOut: () => Promise<void>;
};

const Context = createContext<AccountContext | null>(null);

export function AccountProvider({ children }: { children: ReactNode }) {
  const [state, setState] = useState<AccountState>({ status: "loading" });

  const reload = useCallback(async () => {
    if (!(await session.store.get())) return setState({ status: "signedOut" });
    try {
      const { data, response } = await api.GET("/me");
      if (data) setState({ status: "signedIn", account: data });
      else if (response.status !== 401) setState({ status: "unavailable" });
    } catch {
      setState({ status: "unavailable" });
    }
  }, []);

  useEffect(() => onSessionExpired(() => setState({ status: "signedOut", expired: true })), []);
  useEffect(() => void reload(), [reload]);

  const accountId = state.status === "signedIn" && state.account.status === "active" ? state.account.id : undefined;
  useEffect(() => {
    if (!accountId) return;
    const sync = () => void offline.claim(accountId).then(() => offline.sync()).catch(() => undefined);
    sync();
    const watch = AppState.addEventListener("change", (next) => next === "active" && sync());
    return () => watch.remove();
  }, [accountId]);

  const signIn = useCallback(async (idToken: string) => {
    const { data, error } = await api.POST("/auth/google", { body: { idToken } });
    if (!data) return error.message;
    await session.store.set(data.token);
    setState({ status: "signedIn", account: data.account });
    return null;
  }, []);

  const signOut = useCallback(async () => {
    await offline.sync().catch(() => undefined);
    await api.DELETE("/me/offline/devices/{deviceId}", { params: { path: { deviceId: await deviceId() } } }).catch(() => undefined);
    await offline.wipe();
    await api.DELETE("/auth/session").catch(() => undefined);
    await session.store.delete();
    setState({ status: "signedOut" });
  }, []);

  return <Context value={{ state, reload, signIn, signOut }}>{children}</Context>;
}

export function useAccount() {
  const value = use(Context);
  if (!value) throw new Error("AccountProvider ausente");
  return value;
}
