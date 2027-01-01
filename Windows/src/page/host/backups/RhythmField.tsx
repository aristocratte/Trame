import { useState } from "react";
import { Segments } from "../../design/buttons.tsx";
import { CheckedField, Steps, TextField } from "../../design/controls.tsx";
import { clockOf, readClock, rhythmOf, scheduleOf, withDay } from "../../proxmox/calendar.ts";
import styles from "./backups.module.css";
import { dayAndTime, weekdayNames } from "./words.ts";

const everyDay = [1, 2, 3, 4, 5, 6, 7];
/** When something comes round, chosen like an alarm. What an alarm cannot say is written as Proxmox writes it. @param dates the next times, as the server reckons them */
export function RhythmField({ schedule, set, dates, flaw }: { schedule: string; set: (schedule: string) => void; dates: number[]; flaw: string | undefined }) {
  const [isFree, setFree] = useState(false), rhythm = isFree ? undefined : rhythmOf(schedule), shape = rhythm?.is ?? "free";
  const go = (shape: "week" | "month" | "free") => {
    setFree(shape === "free");
    if (shape !== "free") set(scheduleOf({ is: shape, days: shape === "week" ? everyDay : [1], time: rhythmOf(schedule)?.time ?? 150 }));
  };
  return (
    <div className={styles.rhythm}>
      <div>
        <Segments label="Quand" choices={[{ value: "week", title: "Semaine" }, { value: "month", title: "Mois" }, { value: "free", title: "Autre" }]} value={shape} choose={go} />
        {rhythm && <ClockField time={rhythm.time} set={time => set(scheduleOf({ ...rhythm, time }))} />}
      </div>
      {rhythm ? (
        <div className={rhythm.is === "week" ? styles.week : styles.month} role="group" aria-label="Jours">
          {Array.from({ length: rhythm.is === "week" ? 7 : 31 }, (_, index) => index + 1).map(day => (
            <button key={day} type="button" aria-pressed={rhythm.days.includes(day)} onClick={() => set(scheduleOf(withDay(rhythm, day)))}>{rhythm.is === "week" ? weekdayNames[day - 1]!.slice(0, 3) : day}</button>
          ))}
        </div>
      ) : <CheckedField label="Horaire" value={schedule} set={set} placeholder="mon..fri 02:30" flaw={flaw} />}
      {dates.length > 0 && <p>{`Prochaines\u00A0: ${dates.map(dayAndTime).join(", ")}`}</p>}
    </div>
  );
}

/** `02:30`, typed or stepped by a quarter of an hour. */
function ClockField({ time, set }: { time: number; set: (time: number) => void }) {
  const [typed, setTyped] = useState<string>();
  return (
    <div className={styles.clock}>
      <span>à</span>
      <TextField label="Heure" value={typed ?? clockOf(time)} set={text => { const read = readClock(text); setTyped(text); if (read !== undefined) set(read); }} isRefused={typed !== undefined && readClock(typed) === undefined} onBlur={() => setTyped(undefined)} style={{ width: 72 }} />
      {/* It goes round the clock. */}
      <Steps label="Heure" value={time} set={minutes => { setTyped(undefined); set((minutes + 1440) % 1440); }} step={15} min={-15} max={1455} />
    </div>
  );
}
