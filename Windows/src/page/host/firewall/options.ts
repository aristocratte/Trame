import { ArrowLeftRight, CircleQuestionMark, Droplets, FlagOff, Megaphone, Radar, ScrollText, Server, Sparkles, SquareSplitHorizontal, Waypoints } from "lucide-react";
import { option } from "../../machines/option.ts";
import { wall } from "../../proxmox/firewall.ts";

/** What can be set on the firewall of a host and on that of the whole server, as people find it. */
export const serverOptions = {
  host: option(wall.isHostFiltered, "Filtrer aussi le serveur", Server), floods: option(wall.resistsFloods, "Freiner les inondations", Droplets), flags: option(wall.stopsImpossibleFlags, "Jeter les paquets impossibles", FlagOff),
  smurfs: option(wall.stopsSmurfs, "Jeter les fausses diffusions", Megaphone), invalid: option(wall.allowsInvalidPackets, "Accepter les paquets égarés", CircleQuestionMark), neighbors: option(wall.allowsNeighborDiscovery, "Découverte des voisins IPv6", Radar),
  frames: option(wall.filtersFrames, "Filtrer ce qui n’est pas de l’IP", SquareSplitHorizontal), connections: option(wall.logsConnections, "Noter les connexions suivies", Waypoints), flagsLog: option(wall.impossibleFlagsLog, "Journal des paquets impossibles", ScrollText),
  smurfsLog: option(wall.smurfLog, "Journal des fausses diffusions", ScrollText), nftables: option(wall.usesNftables, "Nouveau moteur (nftables)", Sparkles), forwarded: option(wall.forwardedPolicy, "Le reste de ce qui traverse", ArrowLeftRight),
  forwardedLog: option(wall.forwardedLog, "Journal traversant", ScrollText),
};
