import { join } from "node:path";
import { app, BrowserWindow, Menu, safeStorage } from "electron";
import { guardClosing } from "./closing.ts";
import { bringBack } from "./notify.ts";
import { answerPages } from "./page.ts";
import { thisComputer } from "./servers/computer.ts";
import { Door } from "./servers/door.ts";
import { Library, type Vault } from "./servers/library.ts";
import { openWindow } from "./window.ts";
import { ConsoleWindows } from "./windows.ts";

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
    const library = await Library.at(join(app.getPath("userData"), "servers.json"), vault), door = new Door(library, thisComputer()), consoles = new ConsoleWindows();
    answerPages(library, door, consoles);
    let main: BrowserWindow | undefined;
    const open = () => {
      const window = openWindow();
      main = window;
      window.once("ready-to-show", () => window.show());
      guardClosing(window);
      // A console in its own window has nothing to come back to.
      window.on("closed", () => (main = undefined, consoles.close()));
    };
    open();
    app.on("activate", () => main || open());
    app.on("second-instance", () => void (main && bringBack(main)));
  });
  app.on("window-all-closed", () => app.quit());
} else {
  app.quit();
}
