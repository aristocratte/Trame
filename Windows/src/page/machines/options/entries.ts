import {
  Anvil, ArrowDownUp, ArrowRightToLine, AtSign, Barcode, Calendar, CalendarClock, ChartNetwork, ChevronsLeftRightEllipsis, CircleArrowDown, CirclePlay, Clock, ClockCheck, Cpu, Disc, FileText, Folder, Globe, Hash, HardDriveUpload, Hourglass,
  IdCard, KeyRound, Keyboard, Layers2, ListOrdered, Lock, MemoryStick, MessagesSquare, Moon, MousePointer2, Network, Package, Pause, Plug, PlugZap, Power, Puzzle, RectangleEllipsis, RotateCw, ScanSearch, Scissors, ScrollText,
  Server, Shield, Snowflake, SquareStack, SquareTerminal, Terminal, TextCursorInput, Timer, User, AppWindow, Zap, List,
} from "lucide-react";
import type { Machine } from "../../proxmox/cluster.ts";
import { cardSettings } from "../../proxmox/configuration/cards.ts";
import { bootDevices, cloudInit, container, identity, settings, virtual } from "../../proxmox/configuration/settings.ts";
import { type AnyOption, option } from "../option.ts";

// Everything that can be set on the page of the options, under the words people look for it with.

export const startup = {
  start: option(settings.startsAtBoot, "Démarrer avec le serveur", Power, "onboot autostart start at boot automatique allumage"),
  order: option(settings.startupOrder, "Ordre de démarrage", ListOrdered, "startup order rang priorité arrêt"),
  pause: option(settings.startupDelay, "Pause avant la suivante", Timer, "startup delay up attente délai"),
  shutdown: option(settings.shutdownDelay, "Délai d’extinction", Hourglass, "shutdown timeout down arrêt"),
};
export const devices = option(bootDevices, "Démarrer depuis", ArrowDownUp, "boot order bootdisk ordre disque réseau pxe iso cdrom");

export const system = {
  system: option(settings.system, "Système", AppWindow, "ostype os type linux windows solaris système d’exploitation"),
  name: option(settings.name("virtualMachine"), "Nom", TextCursorInput, "name renommer rename"),
  agent: option(virtual.usesGuestAgent, "Agent invité", MessagesSquare, "qemu guest agent qga"),
  trim: option(virtual.trimsClonedDisks, "Libérer l’espace après une copie", Scissors, "agent fstrim_cloned_disks trim discard clone"),
  freeze: option(virtual.freezesForBackup, "Figer les disques à la sauvegarde", Snowflake, "agent freeze-fs-on-backup fsfreeze backup"),
  channel: option(virtual.guestAgentChannel, "Liaison avec l’agent", Plug, "agent type virtio isa série"),
};
/** Version 9.3 and later. */
export const clockOnResume = option(virtual.setsClockOnResume, "Remettre à l’heure après une pause", ClockCheck);

export const names = {
  servers: option(settings.nameserver, "Serveurs DNS", Server, "nameserver dns résolution cloud-init"),
  domain: option(settings.searchDomain, "Domaine DNS", AtSign, "searchdomain dns domain domaine de recherche cloud-init"),
};
export const account = {
  user: option(cloudInit.user, "Utilisateur", User, "cloud-init ciuser user compte"),
  password: option(cloudInit.password, "Mot de passe", RectangleEllipsis, "cloud-init cipassword password"),
  keys: option(cloudInit.keys, "Clés SSH", KeyRound, "cloud-init sshkeys clé publique ssh key"),
  upgrade: option(cloudInit.upgradesAtFirstBoot, "Mettre à jour au premier démarrage", CircleArrowDown, "cloud-init ciupgrade upgrade packages paquets"),
};
const addressWords = "cloud-init ipconfig ip dhcp fixe statique passerelle gateway";
export const addressOf = (slot: string) => option(cardSettings.address(slot, "virtualMachine"), "Adresse IPv4", Network, addressWords);
export const address6Of = (slot: string) => option(cardSettings.address6(slot, "virtualMachine"), "Adresse IPv6", Network, addressWords);
export const image = {
  format: option(cloudInit.format, "Format", Disc, "cloud-init citype nocloud configdrive2 opennebula"),
  files: option(cloudInit.files, "Fichiers personnalisés", FileText, "cloud-init cicustom snippets user network meta vendor yaml"),
};

export const inside = {
  name: option(settings.name("container"), "Nom d’hôte", TextCursorInput, "hostname nom renommer rename"),
  system: option(settings.system, "Distribution", Package, "ostype os type système debian ubuntu alpine"),
  timezone: option(container.timezone, "Fuseau horaire", Globe, "timezone heure horloge"),
  architecture: option(container.architecture, "Architecture", Cpu, "arch amd64 arm64"),
};
export const rights = {
  nesting: option(container.allowsNesting, "Conteneurs imbriqués", SquareStack, "features nesting docker lxc systemd"),
  keyctl: option(container.allowsKeyctl, "Trousseau du noyau", KeyRound, "features keyctl docker"),
  fuse: option(container.allowsFUSE, "Systèmes de fichiers FUSE", Puzzle, "features fuse sshfs rclone appimage"),
  nodes: option(container.allowsDeviceNodes, "Création de périphériques", HardDriveUpload, "features mknod device nodes"),
  mounts: option(container.mountableSystems, "Montages réseau", ChartNetwork, "features mount nfs cifs smb samba partage"),
  privilege: option(container.isUnprivileged, "Conteneur privilégié", Shield, "unprivileged privileged root sans privilège"),
};
export const consoles = {
  mode: option(container.consoleMode, "Console", SquareTerminal, "cmode tty shell console mode"),
  terminals: option(container.terminalCount, "Terminaux", Layers2, "tty terminal count nombre"),
  device: option(container.hasConsole, "Console système", Terminal, "console /dev/console"),
};

const hook = option(settings.hookScript, "Script associé", ScrollText, "hookscript hook script accroche snippets"), protection = option(settings.isProtected, "Empêcher la suppression", Lock, "protection protected supprimer delete");
export const behaviour = {
  protection,
  reboot: option(virtual.mayReboot, "Autoriser les redémarrages", RotateCw, "reboot no-reboot"),
  tablet: option(virtual.hasTablet, "Pointeur de tablette", MousePointer2, "tablet souris mouse pointer console usb"),
  keyboard: option(virtual.keyboard, "Clavier", Keyboard, "keyboard layout console vnc azerty qwerty disposition"),
  clock: option(virtual.usesLocalTime, "Horloge", Clock, "localtime rtc heure locale utc"),
  hotplug: option(virtual.hotplug, "Branchement à chaud", Zap, "hotplug disque réseau usb mémoire cpu cloudinit"),
};
export const containerBehaviour = { protection, hook, log: option(container.logsMore, "Journal détaillé au démarrage", ScanSearch, "debug log lxc") };
/** Version 9.1 and later: the search would offer them to every server. */
export const recent = {
  entryPoint: option(container.entryPoint, "Point d’entrée", ArrowRightToLine, "entrypoint init oci premier programme"),
  environment: option(container.environment, "Variables d’environnement", List, "env environment variable oci"),
};

/** What almost nobody changes on a virtual machine. */
export const advanced = {
  kvm: option(virtual.usesKVM, "Accélération KVM", Anvil, "kvm virtualisation matérielle hardware virtualization"),
  acpi: option(virtual.hasACPI, "ACPI", PlugZap, "acpi extinction"),
  start: option(virtual.clockStart, "Date de départ", Calendar, "startdate rtc horloge démarrage"),
  drift: option(virtual.fixesTimeDrift, "Rattraper le retard de l’horloge", CalendarClock, "tdf time drift fix dérive"),
  folders: option(virtual.sharesFoldersOverSpice, "Dossiers SPICE", Folder, "spice_enhancements foldersharing webdav partagés"),
  video: option(virtual.spiceVideoStreaming, "Vidéo SPICE", CirclePlay, "spice_enhancements videostreaming streaming compression"),
  state: option(virtual.stateStorage, "Stockage d’état", Moon, "vmstatestorage hibernation veille prolongée état mémoire"),
  hook,
  frozen: option(virtual.startsFrozen, "Démarrer en pause", Pause, "freeze cpu startup figé moniteur"),
  identity: option(identity, "Identité du matériel", Barcode, "smbios smbios1 uuid fabricant série dmidecode serial"),
  encryption: option(virtual.memoryEncryption, "RAM chiffrée", MemoryStick, "mémoire chiffrement encryption amd-sev sev sev-es sev-snp intel-tdx tdx confidentielle"),
  arguments: option(virtual.extraArguments, "Arguments de KVM", ChevronsLeftRightEllipsis, "args qemu kvm arguments ligne de commande"),
};
export const encryption = {
  intel: option(virtual.intelMemoryEncryption, advanced.encryption.title, advanced.encryption.icon),
  debugging: option(virtual.allowsMemoryDebugging, "Débogage par l’hôte", ScanSearch),
  sharing: option(virtual.allowsMemoryKeySharing, "Partage de la clé", KeyRound),
  threads: option(virtual.allowsSharedCores, "Hôte avec SMT", Cpu),
  kernel: option(virtual.measuresKernel, "Empreinte du noyau", Hash),
  proof: option(virtual.provesEncryption, "Attestation", IdCard),
  service: option(virtual.proofServiceID, "Service d’attestation", Server),
  port: option(virtual.proofServicePort, "Port d’attestation", Hash),
};

/** What the search finds on this page. */
export const optionEntries = (kind: Machine["kind"]): AnyOption[] =>
  kind === "virtualMachine"
    ? [startup, { devices }, system, account, { four: addressOf("net0"), six: address6Of("net0") }, names, image, behaviour, advanced].flatMap(part => Object.values(part) as AnyOption[])
    : [startup, inside, names, rights, consoles, containerBehaviour].flatMap(part => Object.values(part) as AnyOption[]);

const among = Object.fromEntries((["virtualMachine", "container"] as const).map(kind => [kind, new Set([...optionEntries(kind), ...Object.values(recent), encryption.intel].map(({ setting }) => setting.option))]));
/** The addresses of cloud-init are written apart from their cards, one option for each. */
export const isAmongOptions = (name: string, kind: Machine["kind"]): boolean => among[kind]!.has(name) || name.startsWith("ipconfig");
