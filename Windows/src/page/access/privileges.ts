/** From the least to the most. The most of what somebody can do somewhere is what he does there. `special`: worth saying by itself. */
export const levels = ["nothing", "see", "special", "copy", "use", "configure", "administer", "everything"] as const;
export type Level = (typeof levels)[number];
export const highest = (found: Level[]): Level => found.reduce<Level>((a, b) => (levels.indexOf(a) < levels.indexOf(b) ? b : a), "nothing");

/** What a privilege of Proxmox allows, in the words of the person who will do it. @property name `VM.PowerMgmt` */
export type Privilege = { name: string; words: string; level: Level };

/** Whoever has it can give himself all the others. */
export const sharing = "Permissions.Modify";
/** Every setting of a machine. */
export const settingPrivileges = ["CPU", "Memory", "Disk", "Network", "HWType", "Options"].map(name => `VM.Config.${name}`);

/** What matters most first. */
export const privileges: Privilege[] = ([
  ["VM.Backup", "sauvegarder et restaurer"], ["VM.Snapshot", "prendre des instantanés"], ["VM.Snapshot.Rollback", "revenir à un instantané"], ["VM.PowerMgmt", "démarrer et arrêter", "use"],
  ["VM.Console", "ouvrir la console", "use"], ["VM.Clone", "cloner", "copy"], ["VM.Migrate", "migrer"], ["VM.Replicate", "répliquer"],
  // Whoever can delete a machine can do the rest.
  ["VM.Allocate", "créer et supprimer", "administer"], [sharing, "donner des accès"], ["VM.Config.CDROM", "changer le CD"], ["VM.Config.Cloudinit", "régler cloud-init"],
  ["VM.Config.CPU", "régler le processeur", "configure"], ["VM.Config.Memory", "régler la mémoire", "configure"], ["VM.Config.Disk", "régler les disques", "configure"],
  ["VM.Config.Network", "régler le réseau", "configure"], ["VM.Config.HWType", "changer le matériel émulé", "configure"], ["VM.Config.Options", "régler les options", "configure"],
  ["VM.Monitor", "utiliser le moniteur de QEMU"], ["VM.GuestAgent.Audit", "interroger l’agent invité", "see"], ["VM.GuestAgent.FileRead", "lire des fichiers par l’agent"],
  ["VM.GuestAgent.FileWrite", "écrire des fichiers par l’agent"], ["VM.GuestAgent.FileSystemMgmt", "figer les disques par l’agent"],
  ["VM.GuestAgent.Unrestricted", "lancer des commandes par l’agent"], ["VM.Audit", "voir son état et ses réglages", "see"],
  ["Datastore.AllocateSpace", "y mettre des disques et des sauvegardes", "use"], ["Datastore.AllocateTemplate", "y mettre des images et des modèles", "use"],
  ["Datastore.Allocate", "le régler et supprimer ce qu’il contient", "administer"], ["Datastore.Audit", "voir ce qu’il contient", "see"],
  ["Sys.PowerMgmt", "l’éteindre et le redémarrer", "administer"], ["Sys.Modify", "changer ses réglages", "administer"], ["Sys.Console", "ouvrir sa console", "use"],
  ["Sys.Syslog", "lire ses journaux", "use"], ["Sys.AccessNetwork", "télécharger depuis Internet"], ["Sys.Incoming", "recevoir des machines d’ailleurs"],
  ["Sys.Audit", "voir son état", "see"], ["User.Modify", "gérer les comptes", "administer"], ["Group.Allocate", "gérer les groupes", "administer"],
  ["Realm.AllocateUser", "en ajouter dans un domaine", "administer"], ["Realm.Allocate", "gérer les domaines", "administer"], ["Pool.Allocate", "gérer les pools", "administer"],
  ["Pool.Audit", "voir ce qu’ils contiennent", "see"], ["SDN.Use", "y brancher des machines", "use"], ["SDN.Allocate", "gérer les réseaux", "administer"],
  ["SDN.Audit", "voir comment ils sont faits", "see"], ["Mapping.Use", "les brancher sur une machine", "use"], ["Mapping.Modify", "gérer les périphériques", "administer"],
  ["Mapping.Audit", "voir lesquels il y a", "see"],
] as [string, string, Level?][]).map(([name, words, level = "special"]) => ({ name, words, level }));

const byName = new Map(privileges.map(privilege => [privilege.name, privilege]));
/** A server newer than this app may know others. */
export const privilegeNamed = (name: string): Privilege => byName.get(name) ?? { name, words: name, level: "special" };
