import { contextBridge, ipcRenderer, webUtils } from "electron";
import type { Bridge, ConsoleEars, Place, Refusal } from "./bridge.ts";

const ears = new Map<string, ConsoleEars>();
ipcRenderer.on("console", async (_, id: string, bytes: Uint8Array) => {
  await ears.get(id)?.hear(bytes);
  ipcRenderer.send("consoleRead", id, bytes.length);
});
ipcRenderer.on("consoleEnd", (_, id: string, refusal: Refusal | undefined) => {
  ears.get(id)?.end(refusal);
  ears.delete(id);
});

const uploads = new Map<string, (share: number) => void>();
ipcRenderer.on("uploadProgress", (_, upload: string, share: number) => uploads.get(upload)?.(share));

let losses = (): string[] => [];
ipcRenderer.on("closing", () => ipcRenderer.send("losses", losses()));

const bridge: Bridge = {
  system: process.platform,
  setAppearance: appearance => ipcRenderer.invoke("setAppearance", appearance),
  notify: (title, detail, isSilent) => ipcRenderer.invoke("notify", title, detail, isSilent),
  beforeClosing: tell => { losses = tell; },
  servers: () => ipcRenderer.invoke("servers"),
  signIn: form => ipcRenderer.invoke("signIn", form),
  confirm: (attempt, code) => ipcRenderer.invoke("confirm", attempt, code),
  forget: server => ipcRenderer.invoke("forget", server),
  rename: (server, name) => ipcRenderer.invoke("rename", server, name),
  enterAsRoot: (server, password) => ipcRenderer.invoke("enterAsRoot", server, password),
  confirmRoot: (server, code) => ipcRenderer.invoke("confirmRoot", server, code),
  leaveRoot: server => ipcRenderer.invoke("leaveRoot", server),
  openLink: address => ipcRenderer.invoke("openLink", address),
  call: (server, method, path, parameters) => ipcRenderer.invoke("call", server, method, path, parameters),
  callAsRoot: (server, method, path, parameters) => ipcRenderer.invoke("callAsRoot", server, method, path, parameters),
  knock: server => ipcRenderer.invoke("knock", server),
  upload: async (server, upload, path, fields, file, name, tell) => {
    uploads.set(upload, tell);
    try {
      return await ipcRenderer.invoke("upload", server, upload, path, fields, webUtils.getPathForFile(file), name);
    } finally {
      uploads.delete(upload);
    }
  },
  stopUpload: upload => ipcRenderer.send("stopUpload", upload),
  openConsole: async (server, target, own) => {
    const id = crypto.randomUUID();
    ears.set(id, own);
    const answer = (await ipcRenderer.invoke("openConsole", server, id, target)) as { ok: true; password: string } | { ok: false; refusal: Refusal };
    if (!answer.ok) {
      ears.delete(id);
      return answer;
    }
    return {
      ok: true,
      line: {
        password: answer.password, send: bytes => ipcRenderer.send("consoleSend", id, bytes), resize: (columns, rows) => ipcRenderer.send("consoleResize", id, columns, rows),
        close: () => ipcRenderer.send("consoleClose", id),
      },
    };
  },
  showConsoleWindow: place => ipcRenderer.invoke("showConsoleWindow", place),
  closeConsoleWindow: place => ipcRenderer.invoke("closeConsoleWindow", place),
  watchConsoleWindows: tell => {
    const hear = (_: unknown, open: Place[]) => tell(open);
    ipcRenderer.on("consoleWindows", hear);
    void (ipcRenderer.invoke("consoleWindows") as Promise<Place[]>).then(tell);
    return () => void ipcRenderer.off("consoleWindows", hear);
  },
};

contextBridge.exposeInMainWorld("trame", bridge);
