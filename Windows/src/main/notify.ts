import { type BrowserWindow, BrowserWindow as Windows, Notification, type NotificationConstructorOptions } from "electron";

/** Those on show: nothing else holds on to them, and one that is collected is never clicked on. */
const shown = new Set<Notification>();

/** @returns whether somebody has clicked on it, which brings the window to the front */
export function notify(options: NotificationConstructorOptions, window: BrowserWindow): Promise<boolean> {
  // Whoever is in front of the app sees it there.
  if (!Notification.isSupported() || Windows.getFocusedWindow()) return Promise.resolve(false);
  return new Promise(resolve => {
    const notification = new Notification(options), settle = (isWanted: boolean) => {
      shown.delete(notification);
      resolve(isWanted);
    };
    shown.add(notification);
    notification.on("click", () => {
      if (!window.isDestroyed()) bringBack(window);
      settle(true);
    });
    notification.on("close", () => settle(false));
    notification.on("failed", () => settle(false));
    notification.show();
  });
}

export function bringBack(window: BrowserWindow): void {
  if (window.isMinimized()) window.restore();
  window.show();
  window.focus();
}
