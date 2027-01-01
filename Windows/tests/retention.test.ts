import assert from "node:assert/strict";
import { test } from "node:test";
import { courseOf, keepsAll, readRetention, writeRetention } from "../src/page/proxmox/retention.ts";

const at = (day: number, hour = 2) => new Date(2026, 9, day, hour).getTime() / 1000, days = (dates: number[]) => dates.map(date => new Date(date * 1000).getDate());

test("how many backups stay is read and written the way Proxmox does", () => {
  assert.deepEqual(readRetention("keep-last=3,keep-daily=7"), { last: 3, daily: 7 });
  assert.equal(writeRetention({ weekly: 4, last: 1 }), "keep-last=1,keep-weekly=4");
  assert.ok(keepsAll(readRetention("keep-all=1")));
  assert.equal(writeRetention({}), "keep-all=1");
});

test("each rule only looks at what those before it have left", () => {
  const runs = Array.from({ length: 20 }, (_, index) => at(index + 1));
  assert.deepEqual(days(courseOf({ last: 2, daily: 3 }, [], runs).kept), [20, 19, 18, 17, 16]);
  // The 18th and the 11th end their weeks.
  assert.deepEqual(days(courseOf({ last: 1, weekly: 2 }, [], runs).kept), [20, 18, 11]);
  const { kept, deleted } = courseOf({ last: 1 }, [at(1)], [at(2)]);
  assert.deepEqual([days(kept), deleted.get(at(1))], [[2], at(2)]);
});
