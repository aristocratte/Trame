// What the page and the program behind it say to each other.
// A password only goes one way, and the secret of a token never comes back.

export type Method = "GET" | "POST" | "PUT" | "DELETE";
export type Parameters = Record<string, string>;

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

export type Answer = { ok: true; data: unknown } | { ok: false; refusal: Refusal };

export type Server = { id: string; name: string; address: string; user: string };

/** Where an account is kept: `pam`, `pve`, or a directory. */
export type Realm = { id: string; name: string };

export type SignIn = {
  address: string;
  user: string;
  realm: string;
  password: string;
  /** The fingerprint somebody has looked at and accepted. */
  accepted?: string;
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

export interface Bridge {
  system: string;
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
  call(server: string, method: Method, path: string[], parameters?: Parameters): Promise<Answer>;
}
