import { join } from "node:path";
import { BrowserWindow, type BrowserWindowConstructorOptions, nativeTheme } from "electron";

/** What the system draws itself: the ground before the page is there, and the three buttons of Windows. */
type Paint = { ground: string; ink: string; /** As tall as the bar of the page they are in. */ strip: number };
/** Those of `--window` and `--ink` in the page. */
const usual = (): Paint => (nativeTheme.shouldUseDarkColors ? { ground: "#0A0A0B", ink: "#F2F2F3", strip: 36 } : { ground: "#E9E9EC", ink: "#1A1A1C", strip: 36 });
/** A console is dark in both themes. */
export const consolePaint = (): Paint => ({ ground: "#1A1A1C", ink: "#F2F2F3", strip: 44 });
const buttons = ({ ground, ink, strip }: Paint) => ({ color: ground, symbolColor: ink, height: strip });

/** What a page of ours may ask of the system. A console copies and pastes, fills the screen, and then wants every key. */
const allowed = new Set(["clipboard-read", "clipboard-sanitized-write", "fullscreen", "keyboardLock"]);

/** @param hash what the window is about, nothing for the usual one */
export function openWindow(options: BrowserWindowConstructorOptions = {}, hash = "", paint = usual): BrowserWindow {
  const window = new BrowserWindow({
    width: 1340, height: 860, minWidth: 1080, minHeight: 640,
    title: "Trame", backgroundColor: paint().ground, show: false,
    ...(process.platform === "darwin" ? { titleBarStyle: "hiddenInset", trafficLightPosition: { x: 19, y: (paint().strip - 14) / 2 + 3 } } : { titleBarStyle: "hidden", titleBarOverlay: buttons(paint()) }),
    ...options,
    webPreferences: { preload: join(import.meta.dirname, "preload.cjs"), sandbox: true, contextIsolation: true, nodeIntegration: false, spellcheck: false },
  });
  // Nothing in the page leads anywhere else.
  window.webContents.setWindowOpenHandler(() => ({ action: "deny" }));
  window.webContents.on("will-navigate", event => event.preventDefault());
  window.webContents.session.setPermissionRequestHandler((_, permission, allow) => allow(allowed.has(permission)));

  const follow = () => {
    window.setBackgroundColor(paint().ground);
    if (process.platform !== "darwin") window.setTitleBarOverlay(buttons(paint()));
  };
  nativeTheme.on("updated", follow);
  window.on("closed", () => nativeTheme.off("updated", follow));

  void window.loadFile(join(import.meta.dirname, "page/index.html"), { hash });
  return window;
}
