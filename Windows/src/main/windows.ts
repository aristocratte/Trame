import { BrowserWindow } from "electron";
import type { Place } from "../bridge.ts";
import { consolePaint, openWindow } from "./window.ts";

export const samePlace = (a: Place, b: Place): boolean => a.server === b.server && a.machine === b.machine;

/** The consoles that have left their page, each in a window of its own. */
export class ConsoleWindows {
  readonly #windows = new Map<BrowserWindow, Place>();

  get open(): Place[] {
    return [...this.#windows.values()];
  }

  show(place: Place): void {
    const known = [...this.#windows].find(([, other]) => samePlace(place, other))?.[0];
    if (known) {
      if (known.isMinimized()) known.restore();
      return known.focus();
    }
    const window = openWindow({ width: 980, height: 660, minWidth: 560, minHeight: 360 }, new URLSearchParams({ server: place.server, machine: String(place.machine) }).toString(), consolePaint);
    this.#windows.set(window, place);
    window.once("ready-to-show", () => window.show());
    window.on("closed", () => {
      this.#windows.delete(window);
      this.#tell();
    });
    this.#tell();
  }

  close(isWanted: (place: Place) => boolean = () => true): void {
    for (const [window, place] of this.#windows) if (isWanted(place)) window.close();
  }

  #tell(): void {
    for (const window of BrowserWindow.getAllWindows()) window.webContents.send("consoleWindows", this.open);
  }
}
