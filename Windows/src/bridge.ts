// What the page and the program behind it say to each other.
// A password only goes one way, and the secret of a token never comes back.

export type Method = "GET" | "POST" | "PUT" | "DELETE";
export type Parameters = Record<string, string>;
/** What a request carries. Proxmox takes some options several times, once for each value. */
export type Carried = Record<string, string | string[]>;

export type Certificate = {
  /** `AB:CD:EF:…`, 32 pairs: what Proxmox shows in its own interface. */
  fingerprint: string;
  commonName?: string;
  /** This computer trusts who signed it, and it is for this address. */
  isVouchedFor: boolean;
};

/** Why there is no answer, or not the one that was hoped for. */
export type Refusal =
  /** Nobody there: wrong address, machine off, VPN down. */
  | { kind: "unreachable"; message: string }
  /** Another certificate than the one that was accepted. Nothing was sent. */
  | { kind: "certificate"; certificate: Certificate }
  /** Something answers, and it is no Proxmox. */
  | { kind: "stranger" }
  /** Wrong password, wrong code, or a token that is gone. */
  | { kind: "signIn" }
  | { kind: "forbidden"; message: string }
  /** Only root with his password may: no token will do. Nothing has been done. */
  | { kind: "rootOnly"; message: string }
  | { kind: "rejected"; message: string };

/** @property beside what Proxmox sometimes puts next to the data, by name: what is written and not in use yet, a total */
export type Answer = { ok: true; data: unknown; beside?: Record<string, unknown> } | { ok: false; refusal: Refusal };

/** @property token what this computer enters with, by its name: `root@pam!trame-pc-de-aris-7c1e` */
export type Server = { id: string; name: string; address: string; user: string; token: string };

/** Where an account is kept: `pam`, `pve`, or a directory. */
export type Realm = { id: string; name: string };

export type SignIn = {
  address: string;
  user: string;
  realm: string;
  password: string;
  /** The fingerprint somebody has looked at and accepted. */
  accepted?: string;
  /** A server of the list that no longer lets this computer in: what comes out of this takes the place of its old way in. */
  again?: string;
};

export type SignInField = "address" | "user" | "password";

export type SignInStep =
  | { kind: "in"; server: Server }
  /** Is it really that server? The password has not been sent. */
  | { kind: "certificate"; certificate: Certificate; address: string; realms: Realm[] }
  /** The account has a second factor. */
  | { kind: "code"; attempt: string }
  | { kind: "known"; server: Server }
  | { kind: "flaw"; field: SignInField; message: string; realms?: Realm[] }
  | { kind: "refused"; refusal: Refusal };

/** What the password of root leads to. */
export type RootStep =
  /** He is in, for a quarter of an hour after the last thing he was needed for. */
  | { kind: "in" }
  | { kind: "code" }
  | { kind: "refused"; refusal: Refusal };

/** `login`: a shell. `upgrade`: installs the updates, and asks what has to be asked. */
export type HostProgram = "login" | "upgrade";
/** What a console is opened on. */
export type ConsoleTarget =
  /** The text console of a machine, or the screen of a virtual one. @property path that of the machine */
  | { is: "terminal" | "screen"; path: string[] }
  /** The server itself, as root. */
  | { is: "shell"; node: string; program: HostProgram };
/** A conversation that stays open. @property password what a screen asks for before it shows anything, good for 30 seconds */
export type ConsoleLine = { password: string; send(bytes: Uint8Array): void; /** For a terminal. */ resize(columns: number, rows: number): void; close(): void };
export type ConsoleEars = {
  /** Nothing more is taken from the machine while what it has said is still being read. */
  hear(bytes: Uint8Array): void | Promise<void>;
  /** With nothing when the machine has hung up by itself. */
  end(refusal: Refusal | undefined): void;
};
export type ConsoleAnswer = { ok: true; line: ConsoleLine } | { ok: false; refusal: Refusal };
/** The two ends of the way to a server: the address this computer comes from, and the one it goes to. */
export type Ends = { source: string; destination: string };
/** A machine among those of all servers. */
export type Place = { server: string; machine: number };

export type Appearance = "system" | "dark" | "light";

export interface Bridge {
  system: string;
  /** Of all windows, with what the system draws of them. */
  setAppearance(appearance: Appearance): Promise<void>;
  /** Through the system, unless a window of the app is in front: whoever looks at it sees it there. @returns whether somebody has clicked on it, which brings the window to the front */
  notify(title: string, detail: string, isSilent: boolean): Promise<boolean>;
  /** Asked when the window is about to close. @param losses what would be lost, a sentence each */
  beforeClosing(losses: () => string[]): void;
  servers(): Promise<Server[]>;
  signIn(form: SignIn): Promise<SignInStep>;
  confirm(attempt: string, code: string): Promise<SignInStep>;
  forget(server: string): Promise<void>;
  rename(server: string, name: string): Promise<Server[]>;
  /** Proxmox keeps a few things for root signed in with his password. It is asked when `rootOnly` comes back: the same call then goes through as him. */
  enterAsRoot(server: string, password: string): Promise<RootStep>;
  confirmRoot(server: string, code: string): Promise<RootStep>;
  leaveRoot(server: string): Promise<void>;
  /** Shows a page in the browser of this computer. Nothing else than the web, and letters. */
  openLink(address: string): Promise<void>;
  /** @param path one segment each: `["nodes", "aris", "status"]` */
  call(server: string, method: Method, path: string[], parameters?: Carried): Promise<Answer>;
  /** The same as root, for what Proxmox never takes from a token: `rootOnly` comes back until he has signed in. */
  callAsRoot(server: string, method: Method, path: string[], parameters?: Carried): Promise<Answer>;
  /** Comes in by a new connection, whatever those that are open still let through. @returns nothing when nobody answers */
  knock(server: string): Promise<Ends | undefined>;
  /** A file of this computer, in a form. @param upload a name of its own, to stop it by @param name what it will be called there @param tell how much has gone, from 0 to 1 */
  upload(server: string, upload: string, path: string[], fields: Parameters, file: File, name: string, tell: (share: number) => void): Promise<Answer>;
  stopUpload(upload: string): void;
  openConsole(server: string, target: ConsoleTarget, ears: ConsoleEars): Promise<ConsoleAnswer>;
  /** In a window of its own, or brings it to the front. */
  showConsoleWindow(place: Place): Promise<void>;
  closeConsoleWindow(place: Place): Promise<void>;
  /** Told at once, then each time one comes or goes. @returns what stops it */
  watchConsoleWindows(tell: (open: Place[]) => void): () => void;
}
