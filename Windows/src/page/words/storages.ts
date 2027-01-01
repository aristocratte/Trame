import type { Cluster, Storage } from "../proxmox/cluster.ts";

/** Each host of a cluster has its own `local`: « local sur bis ». */
export const storageTitle = ({ name, node, isShared }: Storage, { nodes }: Cluster): string => (nodes.length > 1 && !isShared ? `${name} sur ${node}` : name);
