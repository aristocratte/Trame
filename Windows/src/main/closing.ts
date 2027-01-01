import { type BrowserWindow, dialog, ipcMain } from "electron";

/** Asks before something is lost by closing the window. What a server has started, it finishes without us. */
export function guardClosing(window: BrowserWindow): void {
  let isAsking = false;
  window.on("close", event => {
    event.preventDefault();
    if (isAsking) return;
    isAsking = true;
    void lossesOf(window).then(async losses => {
      isAsking = false;
      if (window.isDestroyed()) return;
      if (losses.length) {
        const { response } = await dialog.showMessageBox(window, { type: "warning", title: "Trame", message: "Quitter Trame maintenant\u00A0?", detail: losses.slice(0, 6).join("\n"), buttons: ["Rester", "Quitter"], defaultId: 0, cancelId: 0, noLink: true });
        if (response === 0) return;
      }
      window.destroy();
    });
  });
}

/** A page that says nothing has nothing to lose, and does not keep the window open. */
function lossesOf(window: BrowserWindow): Promise<string[]> {
  const { webContents } = window;
  return new Promise(resolve => {
    const settle = (losses: string[]) => {
      clearTimeout(timer);
      ipcMain.off("losses", hear);
      resolve(losses);
    };
    const hear = ({ sender }: { sender: unknown }, losses: unknown) => void (sender === webContents && settle(Array.isArray(losses) ? losses.map(String) : []));
    const timer = setTimeout(() => settle([]), 1_000);
    ipcMain.on("losses", hear);
    webContents.send("closing");
  });
}
