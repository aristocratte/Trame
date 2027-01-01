import type { ReactNode } from "react";
import styles from "./window.module.css";

/** A page: its header stays, and what is under it scrolls. @param part each part of a page starts at its top @param isFilled the last thing on it takes all the height that is left, and scrolls by itself */
export const Page = ({ header, part, isFilled, children }: { header: ReactNode; part?: string; isFilled?: boolean; children: ReactNode }) => (
  <>
    {header}
    <div key={part} className={`${styles.content} ${isFilled ? styles.filled : ""}`}>{children}</div>
  </>
);
