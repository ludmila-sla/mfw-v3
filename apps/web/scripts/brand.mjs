import { fileURLToPath } from "node:url";
import { readdirSync } from "node:fs";
import sharp from "sharp";

const root = fileURLToPath(new URL("../../../", import.meta.url));
const source = readdirSync(root).find((f) => /\.jpe?g$/i.test(f));
if (!source) throw new Error("Logo original não encontrada na raiz do projeto.");
const input = root + source;
const web = fileURLToPath(new URL("../", import.meta.url));

const icon = () => sharp(input).extract({ left: 348, top: 150, width: 370, height: 370 });
await icon().resize(256).png().toFile(web + "public/brand/icon.png");
await icon().resize(64).png().toFile(web + "app/icon.png");
await sharp(input).extract({ left: 200, top: 130, width: 680, height: 680 }).png().toFile(web + "public/brand/logo.png");
