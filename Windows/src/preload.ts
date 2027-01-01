import { contextBridge, ipcRenderer } from "electron";
import type { Bridge } from "./bridge.ts";

const bridge: Bridge = {
  system: process.platform,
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
};

contextBridge.exposeInMainWorld("trame", bridge);
