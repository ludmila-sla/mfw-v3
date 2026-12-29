import { aesDecryptAsync, aesEncryptAsync, AESEncryptionKey, AESSealedData, randomUUID } from "expo-crypto";
import { Directory, File, Paths } from "expo-file-system";
import * as SecureStore from "expo-secure-store";
import { api } from "./api";
import { createOfflineStore } from "./offline-store";

const KEY = "mfw_offline_key";
const DEVICE = "mfw_device";
const directory = () => new Directory(Paths.document, "offline");

async function key() {
  const saved = await SecureStore.getItemAsync(KEY);
  if (saved) return AESEncryptionKey.import(saved, "base64");
  const created = await AESEncryptionKey.generate();
  await SecureStore.setItemAsync(KEY, await created.encoded("base64"));
  return created;
}

export async function deviceId() {
  const saved = await SecureStore.getItemAsync(DEVICE);
  if (saved) return saved;
  const created = randomUUID();
  await SecureStore.setItemAsync(DEVICE, created);
  return created;
}

export const offline = createOfflineStore({
  deviceId,
  vault: {
    async read(name) {
      const file = new File(directory(), name);
      if (!file.exists) return null;
      const plain = await aesDecryptAsync(AESSealedData.fromCombined(await file.bytes()), await key());
      return new TextDecoder().decode(plain as Uint8Array);
    },
    async write(name, content) {
      directory().create({ idempotent: true, intermediates: true });
      const sealed = await aesEncryptAsync(new TextEncoder().encode(content), await key());
      new File(directory(), name).write(await sealed.combined());
    },
    async remove(name) {
      const file = new File(directory(), name);
      if (file.exists) file.delete();
    },
    async clear() {
      if (directory().exists) directory().delete();
      await SecureStore.deleteItemAsync(KEY);
    },
  },
  remote: {
    async authorize(id) {
      const { data, response } = await api.PUT("/me/offline/devices/{deviceId}", { params: { path: { deviceId: id } }, body: { name: "Celular" } });
      return { status: response.status, expiresAt: data?.expiresAt };
    },
    async sync(id, events) {
      const { data, response } = await api.POST("/me/offline/sync", { body: { deviceId: id, events } });
      return { status: response.status, done: data?.items.map((item) => item.eventId) };
    },
    async progress(slug, progress) {
      const { response } = await api.PUT("/me/progress/{slug}", { params: { path: { slug } }, body: progress });
      return { status: response.status };
    },
  },
});
