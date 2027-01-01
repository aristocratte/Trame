import * as v from "valibot";

// Proxmox writes the same thing as 1, "1" or true, from one version and one page to the next.

export const number = v.pipe(v.union([v.number(), v.string()]), v.transform(Number), v.finite());
export const text = v.pipe(v.union([v.string(), v.number()]), v.transform(String));
export const flag = v.pipe(v.union([v.boolean(), v.number(), v.string()]), v.transform(value => value === true || Number(value) === 1));
/** 0 to 1. A busy processor is sometimes said to be a little over. */
export const share = v.pipe(number, v.transform(value => Math.min(1, Math.max(0, value))));
