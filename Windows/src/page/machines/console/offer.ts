import type { ConsoleKind } from "../../consoles/call.ts";
import type { Machine } from "../../proxmox/cluster.ts";
import type { Configuration } from "../../proxmox/configuration/configuration.ts";
import { device, virtual } from "../../proxmox/configuration/settings.ts";
import { kindOf } from "../hardware/display.ts";

/**
 * What a console wants, and the machine has not.
 *
 * `serialPort`: Proxmox only opens a port that ends on the server, `serial0: socket`. `displayOffSerialPort`: all it shows is text, on its serial port, `vga: serial0`. `display`: nothing draws its picture, `vga: none`. `displayOffCard`: its picture comes out of a graphics card of the host, plugged into this slot.
 */
export type Lack = { is: "serialPort" | "displayOffSerialPort" | "display" } | { is: "displayOffCard"; slot: string };
/** `atNextStart`: the machine runs without it, and will have it then. `onceApplied`: chosen here, and not applied yet. */
export type Gap = { is: "atNextStart" } | { is: "onceApplied" } | { is: "missing"; lack: Lack };
/** One way into a machine, and what stands before it. */
export type Way = { kind: ConsoleKind; gap: Gap | undefined };
/** What the machine runs with, what it will start with, and what it will have once its changes are applied. */
export type Inventory = { running: Configuration; stored: Configuration; wanted: Configuration };

/** The serial port that serves as a display: `serial0`. */
const displayPort = (configuration: Configuration) => (kindOf(configuration.get(virtual.display)) === "serial" ? configuration.get(virtual.display) : undefined);

function lackOfScreen(configuration: Configuration): Lack | undefined {
  // Proxmox then leaves the virtual display out, whatever is written about it.
  const slot = configuration.slots("hostpci").find(slot => configuration.get(device.isMainGraphics(slot)));
  if (slot) return { is: "displayOffCard", slot };
  // Proxmox would open the serial port again to show it, and whoever comes second finds that mute.
  if (displayPort(configuration)) return { is: "displayOffSerialPort" };
  return kindOf(configuration.get(virtual.display)) === "none" ? { is: "display" } : undefined;
}
function lackOfTerminal(configuration: Configuration): Lack | undefined {
  // The port that serves as a display, or else the first one that ends on the server.
  const display = displayPort(configuration), ports = display ? [display] : configuration.slots("serial");
  return ports.some(port => configuration.get(device.serialPort(port)) === "socket") ? undefined : { is: "serialPort" };
}
function gapIn({ running, stored, wanted }: Inventory, lackOf: (configuration: Configuration) => Lack | undefined): Gap | undefined {
  const lack = lackOf(running);
  if (!lack) return undefined;
  return !lackOf(stored) ? { is: "atNextStart" } : !lackOf(wanted) ? { is: "onceApplied" } : { is: "missing", lack };
}

/** The consoles of a machine: what can be opened comes first. There is always one, open or not. */
export function waysInto(kind: Machine["kind"], inventory: Inventory): Way[] {
  if (kind === "container") return [{ kind: "terminal", gap: undefined }];
  const screen: Way = { kind: "screen", gap: gapIn(inventory, lackOfScreen) }, terminal: Way = { kind: "terminal", gap: gapIn(inventory, lackOfTerminal) };
  return screen.gap && !terminal.gap ? [terminal, screen] : [screen, terminal];
}
/** Without those that are not there, unless nothing is. */
export const onlyOpen = (ways: Way[]): Way[] => { const open = ways.filter(({ gap }) => !gap); return open.length ? open : ways; };

/** Whether a container asks who is there before it lets anybody in its console. `askedUntilNextStart`: for the last time, since a running container only takes the change at its next start. `skipped`: whoever opens it is root. */
export const loginOf = ({ running, stored }: Pick<Inventory, "running" | "stored">): "asked" | "askedUntilNextStart" | "skipped" => {
  const opensShell = (configuration: Configuration) => configuration.options.cmode === "shell";
  return opensShell(running) ? "skipped" : opensShell(stored) ? "askedUntilNextStart" : "asked";
};
