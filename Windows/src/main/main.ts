import { join } from "node:path";
import { app, BrowserWindow, Menu, safeStorage } from "electron";
import { answerPage } from "./page.ts";
import { thisComputer } from "./servers/computer.ts";
import { Door } from "./servers/door.ts";
import { Library, type Vault } from "./servers/library.ts";
import { openWindow } from "./window.ts";

/** Windows ties it to the session of the person, macOS to their keychain. */
const vault: Vault = {
  get isReady() {
    return safeStorage.isEncryptionAvailable();
  },
  hide: text => safeStorage.encryptString(text).toString("base64"),
  reveal: hidden => safeStorage.decryptString(Buffer.from(hidden, "base64")),
};

if (app.requestSingleInstanceLock()) {
  app.setAppUserModelId("com.aris.trame");
  // Only a Mac needs one, for its shortcuts.
  if (process.platform !== "darwin") Menu.setApplicationMenu(null);

  void app.whenReady().then(async () => {
    const library = await Library.at(join(app.getPath("userData"), "servers.json"), vault), door = new Door(library, thisComputer());
    const open = () => {
      const window = openWindow();
      answerPage(window.webContents, library, door);
      window.once("ready-to-show", () => window.show());
    };
    open();
    app.on("activate", () => BrowserWindow.getAllWindows().length || open());
  });
  app.on("second-instance", () => {
    const [window] = BrowserWindow.getAllWindows();
    if (window?.isMinimized()) window.restore();
    window?.focus();
  });
  app.on("window-all-closed", () => app.quit());
} else {
  app.quit();
}
