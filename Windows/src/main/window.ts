import { join } from "node:path";
import { BrowserWindow, type BrowserWindowConstructorOptions, nativeTheme } from "electron";

/** Those of `--window` and `--ink` in the page, for what the system draws itself. */
const ground = () => (nativeTheme.shouldUseDarkColors ? "#0A0A0B" : "#E9E9EC");
const ink = () => (nativeTheme.shouldUseDarkColors ? "#F2F2F3" : "#1A1A1C");

/** As tall as `--strip` in the page: where Windows puts its three buttons. */
const strip = 36;
const buttons = () => ({ color: ground(), symbolColor: ink(), height: strip });

const frame: BrowserWindowConstructorOptions =
  process.platform === "darwin" ? { titleBarStyle: "hiddenInset", trafficLightPosition: { x: 19, y: 18 } } : { titleBarStyle: "hidden", titleBarOverlay: buttons() };

export function openWindow(options: BrowserWindowConstructorOptions = {}): BrowserWindow {
  const window = new BrowserWindow({
    width: 1340, height: 860, minWidth: 1080, minHeight: 640,
    title: "Trame", backgroundColor: ground(), show: false,
    ...frame, ...options,
    webPreferences: { preload: join(import.meta.dirname, "preload.cjs"), sandbox: true, contextIsolation: true, nodeIntegration: false, spellcheck: false },
  });
  // Nothing in the page leads anywhere else.
  window.webContents.setWindowOpenHandler(() => ({ action: "deny" }));
  window.webContents.on("will-navigate", event => event.preventDefault());
  window.webContents.session.setPermissionRequestHandler((_, __, allow) => allow(false));

  const follow = () => {
    window.setBackgroundColor(ground());
    if (process.platform !== "darwin") window.setTitleBarOverlay(buttons());
  };
  nativeTheme.on("updated", follow);
  window.on("closed", () => nativeTheme.off("updated", follow));

  void window.loadFile(join(import.meta.dirname, "page/index.html"));
  return window;
}
