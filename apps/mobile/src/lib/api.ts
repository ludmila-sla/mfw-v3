import * as SecureStore from "expo-secure-store";
import { createSession } from "./session";

const KEY = "mfw_session";
const listeners = new Set<() => void>();

export const session = createSession({
  baseUrl: process.env.EXPO_PUBLIC_CORE_URL ?? "http://10.0.2.2:8080/v1",
  store: {
    get: () => SecureStore.getItemAsync(KEY),
    set: (token) => SecureStore.setItemAsync(KEY, token),
    delete: () => SecureStore.deleteItemAsync(KEY),
  },
  onExpired: () => listeners.forEach((listener) => listener()),
});

export const api = session.client;

export function onSessionExpired(listener: () => void) {
  listeners.add(listener);
  return () => void listeners.delete(listener);
}
