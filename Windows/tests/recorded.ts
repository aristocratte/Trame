import { readFileSync } from "node:fs";

/** What a real server answered on 1 January 2027: `resources`, `host`, `interfaces`. */
export const recorded = (name: string): unknown => JSON.parse(readFileSync(new URL(`recorded/${name}.json`, import.meta.url), "utf8"));
