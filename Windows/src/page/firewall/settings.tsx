import { ArrowDownLeft, ArrowUpRight, Barcode, Network, Radar, Router, ScanLine, ScrollText, Shield } from "lucide-react";
import { type Choice, Picker, Switch } from "../design/controls.tsx";
import { OptionRow } from "../machines/marks.tsx";
import { type Option, option } from "../machines/option.ts";
import { type Firewall, wall } from "../proxmox/firewall.ts";
import type { FirewallDesk } from "./desk.ts";
import { logLevels } from "./rules.ts";

/** What can be set on the firewall of a machine as a whole, as people find it. */
export const wallOptions = {
  isOn: option(wall.isOn, "Pare-feu", Shield, "enable firewall protection filtrer"),
  incomingPolicy: option(wall.incomingPolicy, "Le reste de ce qui entre", ArrowDownLeft, "policy_in input policy politique entrante drop reject accept pare-feu"),
  outgoingPolicy: option(wall.outgoingPolicy, "Le reste de ce qui sort", ArrowUpRight, "policy_out output policy politique sortante drop reject accept pare-feu"),
  dhcp: option(wall.allowsDHCP, "Recevoir une adresse par DHCP", Network, "dhcp ip automatique pare-feu"),
  incomingLog: option(wall.incomingLog, "Journal entrant", ScrollText, "log_level_in log noter pare-feu"),
  outgoingLog: option(wall.outgoingLog, "Journal sortant", ScrollText, "log_level_out log noter pare-feu"),
  hardwareAddresses: option(wall.filtersHardwareAddresses, "Vérifier l’adresse MAC", Barcode, "macfilter mac filter usurpation spoofing pare-feu"),
  addresses: option(wall.filtersAddresses, "Vérifier l’adresse IP", ScanLine, "ipfilter ip filter usurpation spoofing pare-feu"),
  neighborDiscovery: option(wall.allowsNeighborDiscovery, "Découverte des voisins IPv6", Radar, "ndp neighbor discovery protocol pare-feu"),
  routerAdvertisement: option(wall.allowsRouterAdvertisement, "S’annoncer comme routeur IPv6", Router, "radv router advertisement pare-feu"),
};

type RowProps<Value> = { desk: FirewallDesk; firewall: Firewall; option: Option<Value>; help?: string };
// The rows of a firewall's settings: each one is sent as soon as it is changed.
export const WallSwitch = ({ desk, firewall, option, help }: RowProps<boolean>) => <OptionRow option={option} help={help}><Switch label={option.title} isOn={firewall.options.get(option.setting)} set={isOn => desk.set(option.setting, isOn)} /></OptionRow>;
export const WallPicker = ({ desk, firewall, option, help, choices }: RowProps<string> & { choices: readonly Choice[] }) => <OptionRow option={option} help={help}><Picker label={option.title} value={firewall.options.get(option.setting)} set={value => desk.set(option.setting, value)} choices={choices} width={172} /></OptionRow>;
export const WallLog = (row: RowProps<string>) => <WallPicker {...row} choices={[{ value: "nolog", title: "Non" }, ...logLevels]} />;
