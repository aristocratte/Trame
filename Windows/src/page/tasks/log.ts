import { useEffect, useState } from "react";
import { type Reading, reading } from "../machines/file.ts";
import { logOf } from "../proxmox/calls.ts";
import type { Link } from "../servers/link.ts";

/** All that a task has written, and what it goes on writing. @param task nothing until the server has it in its list */
export function useLog(link: Link, task: string | undefined, isRunning: boolean): Reading<string[]> {
  const [log, setLog] = useState<{ task: string; lines: Reading<string[]> }>();
  useEffect(() => {
    if (!task) return;
    let isOver = false, timer: ReturnType<typeof setTimeout>;
    const read = async () => {
      const lines = await reading(() => logOf(link, task));
      if (isOver) return;
      setLog({ task, lines });
      if (isRunning) timer = setTimeout(read, 1_000);
    };
    void read();
    return () => {
      isOver = true;
      clearTimeout(timer);
    };
  }, [link, task, isRunning]);
  return log?.task === task ? log?.lines : undefined;
}
