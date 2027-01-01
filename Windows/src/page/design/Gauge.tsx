import { type CSSProperties, useEffect, useLayoutEffect, useRef } from "react";
import styles from "./gauge.module.css";
import { type Reading, Strokes } from "./strokes.ts";

/** A share of a whole as a row of thin strokes, or work in progress. @param added what is about to be taken on top, as a share too */
export function Gauge({ reading, color, height = 10, added = 0 }: { reading: Reading; color?: string; height?: number; added?: number }) {
  const canvas = useRef<HTMLCanvasElement>(null), strokes = useRef<Strokes>(undefined);
  useLayoutEffect(() => {
    const own = new Strokes(canvas.current!);
    strokes.current = own;
    return () => own.close();
  }, []);
  useEffect(() => strokes.current?.show(reading, added), [reading, added, color]);
  return <canvas ref={canvas} aria-hidden className={styles.strokes} style={{ height, ...(color ? { "--color": color } : {}) } as CSSProperties} />;
}
