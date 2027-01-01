import assert from "node:assert/strict";
import { test } from "node:test";
import { outlookOf, proposalFor, retentionWords, whenWords } from "../src/page/host/backups/words.ts";
import { jobChange, jobFrom, jobOptions } from "../src/page/proxmox/backupJobs.ts";
import { datesBetween, nextAfter, readCalendar, readClock, rhythmOf, scheduleOf, withDay } from "../src/page/proxmox/calendar.ts";

const at = (text: string) => new Date(text).getTime() / 1000, next = (schedule: string, from: string) => { const event = readCalendar(schedule), found = event && nextAfter(event, at(from)); return found === undefined ? undefined : new Date(found * 1000).toLocaleString("sv-SE"); };

test("a schedule comes round when Proxmox says it does", () => {
  assert.equal(next("02:30", "2027-01-01T02:30:00"), "2027-01-02 02:30:00");
  assert.equal(next("mon..fri 02:30", "2027-01-01T03:00:00"), "2027-01-04 02:30:00");
  assert.equal(next("fri..mon 12:00", "2027-01-05T00:00:00"), "2027-01-08 12:00:00");
  assert.equal(next("*-*-31 01:00", "2027-01-31T02:00:00"), "2027-03-31 01:00:00");
  assert.equal(next("*-02-29", "2027-01-01T00:00:00"), "2028-02-29 00:00:00");
  assert.equal(next("2026-12-31 10:00", "2027-01-01T00:00:00"), undefined);
  assert.equal(next("*-02-30", "2027-01-01T00:00:00"), undefined);
  assert.equal(next("*/15", "2027-01-01T10:16:00"), "2027-01-01 10:30:00");
  assert.equal(next("8..18/4:05:30", "2027-01-01T12:05:30"), "2027-01-01 16:05:30");
  assert.equal(next("hourly", "2027-01-01T23:10:00"), "2027-01-02 00:00:00");
  assert.equal(next("monthly", "2027-12-02T00:00:00"), "2028-01-01 00:00:00");
  assert.equal(datesBetween(readCalendar("*:*")!, at("2027-01-01T00:00:00"), at("2027-01-01T01:00:00"), 9000).length, 60);
  for (const wrong of ["", "lundi", "25:00", "mon..", "*-13-1", "*/0", "1:2:3:4", "mon 02:30 x", "18..8:00"]) assert.equal(readCalendar(wrong), undefined, wrong);
});

test("what an alarm can say is said like one, and written back the same", () => {
  for (const schedule of ["02:30", "mon..fri 02:30", "mon,wed,sat,sun 21:05", "*-*-1 03:00", "*-*-1..3,15 03:00"]) assert.equal(scheduleOf(rhythmOf(schedule)!), schedule);
  for (const other of ["*/15", "mon *-*-13 01:00", "02:30 UTC", "*-1-1 02:00", "02:30:10"]) assert.equal(rhythmOf(other), undefined, other);
  assert.deepEqual(["02:30", "mon..fri 02:30", "sat,sun 04:00", "mon,thu 01:00", "*-*-1,15 03:00", "*/15"].map(whenWords), ["Chaque jour à 02:30", "Du lundi au vendredi à 02:30", "Le week-end à 04:00", "Chaque lundi, jeudi à 01:00", "Les 1er, 15 du mois à 03:00", "*/15"]);
  assert.deepEqual(withDay({ is: "month", days: [1], time: 0 }, 1).days, [1]);
  assert.deepEqual(["2:30", "02h30", "0230", "7", "25:00", "x"].map(readClock), [150, 150, 150, 420, undefined, undefined]);
});

test("a job is written the way Proxmox takes it, and only what differs is sent", () => {
  const job = jobFrom("backup-1", { enabled: "1", schedule: "02:30", all: "1", exclude: "108", storage: "local", compress: "zstd", "prune-backups": "keep-daily=7", "notes-template": "{{guestname}}\\nDeux", fleecing: "enabled=1", type: "vzdump" }, ["/var/cache/*"]);
  assert.equal(job.notes, "{{guestname}}\nDeux");
  assert.deepEqual(jobOptions(job), { enabled: "1", schedule: "02:30", mode: "snapshot", compress: "zstd", all: "1", exclude: "108", storage: "local", "prune-backups": "keep-daily=7", "notes-template": "{{guestname}}\\nDeux", fleecing: "enabled=1" });
  assert.deepEqual(jobChange(job, job), {});
  assert.deepEqual(jobChange(job, { ...job, isOn: false }), { enabled: "0" });
  assert.deepEqual(jobChange(job, { ...job, machines: { is: "only", machines: [109, 110] } }), { vmid: "109,110", delete: "all,exclude" });
  assert.deepEqual(jobChange(job, { ...job, machines: { is: "all", except: [] } }), { all: "1", delete: "exclude" });
  assert.deepEqual(jobChange(job, { ...job, isProtected: true, skippedPaths: [] }), { protected: "1", storage: "local", delete: "exclude-path" });
  assert.deepEqual(jobChange(job, { ...job, skippedPaths: ["/tmp/a", "/tmp/b"] }), { "exclude-path": ["/tmp/a", "/tmp/b"] });
});

test("what is kept is told before it is made", () => {
  const now = at("2027-01-01T12:00:00"), GiB = 1024 ** 3;
  assert.equal(retentionWords({ daily: 7, weekly: 4, last: 1 }), "la dernière, 7\u00A0jours, 4\u00A0semaines");
  assert.match(outlookOf({ daily: 7, weekly: 4 }, "02:30", { each: GiB, free: 100 * GiB }, now)!.text, /^Au bout d’un an\u00A0: 11 par machine, la plus ancienne de \d+ jours$/);
  assert.deepEqual(outlookOf({ last: 3 }, "02:30", { each: 50 * GiB, free: 100 * GiB }, now), { text: "Il faudrait au moins 150 Go, et il y a 100 Go libres".replace(/(\d) Go/g, "$1\u00A0Go"), isTight: true });
  assert.deepEqual([proposalFor({ each: 1, free: 1000 }), proposalFor({ each: 300, free: 1000 }), proposalFor({ each: 900, free: 1000 })], [{ daily: 7, weekly: 4, monthly: 6 }, { last: 2 }, { last: 1 }]);
});
