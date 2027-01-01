import { createReadStream } from "node:fs";
import { stat } from "node:fs/promises";
import { Readable } from "node:stream";
import { type Load, Refused } from "./line.ts";

/** A form with a file in it, written as it is sent: the file may be larger than the memory. @param fields Proxmox reads them only when they come before the file @param tell from 0 to 1 */
export async function uploadOf(path: string, name: string, fields: Record<string, string>, tell: (share: number) => void, stop: AbortSignal): Promise<Load> {
  const found = await stat(path).catch(() => undefined);
  if (!found?.isFile()) throw new Refused({ kind: "rejected", message: "Ce fichier ne se lit pas." });
  const boundary = `trame-${crypto.randomUUID()}`, part = (disposition: string, more = "") => `--${boundary}\r\nContent-Disposition: form-data; ${disposition}\r\n${more}\r\n`;
  const head = Buffer.from(Object.entries(fields).map(([field, value]) => `${part(`name="${field}"`)}${value}\r\n`).join("") + part(`name="filename"; filename="${name}"`, "Content-Type: application/octet-stream\r\n")), tail = Buffer.from(`\r\n--${boundary}--\r\n`);
  const size = head.length + found.size + tail.length;
  let told = 0;
  return {
    size, stop, type: `multipart/form-data; boundary=${boundary}`,
    tell: sent => {
      // A hundred times is enough to see it move.
      if (sent < size && sent - told < size / 100) return;
      told = sent;
      tell(Math.min(1, sent / size));
    },
    open: () => Readable.from((async function* () {
      yield head;
      yield* createReadStream(path, { highWaterMark: 1 << 20 });
      yield tail;
    })()),
  };
}
