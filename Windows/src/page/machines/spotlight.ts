import { useEffect, useState } from "react";
import type { Subject } from "../shell/place.ts";

/** The setting somebody has just asked for, until the eye has found it. */
export function useSpotlight(subject: Subject): string | undefined {
  const asked = "setting" in subject ? subject.setting : undefined, [found, setFound] = useState(asked);
  useEffect(() => {
    setFound(asked);
    const timer = setTimeout(() => setFound(undefined), 1_800);
    return () => clearTimeout(timer);
  }, [subject]);
  return found;
}
