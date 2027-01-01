import { Minus, Plus } from "lucide-react";
import type { ReactNode } from "react";
import { Button } from "../../design/buttons.tsx";
import { IconButton, Titled } from "../../design/controls.tsx";
import styles from "./notifications.module.css";

/** Names and their values, as many as it takes. */
export const Pairs = <Item,>({ title, addition, items, add, remove, row }: { title: string; addition: string; items: Item[]; add: () => void; remove: (index: number) => void; row: (item: Item, index: number) => ReactNode }) => (
  <Titled title={title}>
    {items.map((item, index) => <div key={index} className={styles.pair}>{row(item, index)}<IconButton icon={Minus} label="Retirer" onClick={() => remove(index)} /></div>)}
    <div><Button icon={Plus} onClick={add}>{addition}</Button></div>
  </Titled>
);
