import { Settings } from "lucide-react";
import { useEffect } from "react";
import type { Appearance } from "../../bridge.ts";
import { AnswerRow, ChoiceCards, Switch, Titled } from "../design/controls.tsx";
import { Sheet } from "../design/overlays.tsx";
import { type NewsKind, newsKinds } from "../news/news.ts";
import { useStore } from "../store.ts";
import { appearance, isSetting, newsWords, told } from "./settings.ts";
import styles from "./settings.module.css";

const titles: Record<Appearance, string> = { system: "Auto", dark: "Sombre", light: "Clair" };

/** Ctrl ,: what is about the app rather than about a server. */
export function SettingsSheet() {
  const isOpen = useStore(isSetting), chosen = useStore(appearance);
  useEffect(() => {
    const press = (event: KeyboardEvent) => {
      if (event.key !== "," || !(event.ctrlKey || event.metaKey) || event.altKey || event.shiftKey || document.querySelector("dialog[open]")) return;
      event.preventDefault();
      isSetting.set(true);
    };
    window.addEventListener("keydown", press);
    return () => window.removeEventListener("keydown", press);
  }, []);
  if (!isOpen) return null;
  return (
    <Sheet icon={Settings} title="Réglages" width={560} close={() => isSetting.set(false)}>
      <Titled title="Apparence"><ChoiceCards label="Apparence" value={chosen} set={appearance.set} cards={(Object.keys(titles) as Appearance[]).map(value => ({ value, title: titles[value], picture: <Picture of={value} /> }))} /></Titled>
      <Titled title="Prévenir quand l’app n’est pas devant"><div>{newsKinds.map(kind => <NewsSwitch key={kind} kind={kind} />)}</div></Titled>
    </Sheet>
  );
}
function NewsSwitch({ kind }: { kind: NewsKind }) {
  const isOn = useStore(told[kind]) === "on", { title, icon } = newsWords[kind];
  return <AnswerRow icon={icon} title={title}><Switch label={title} isOn={isOn} set={isOn => told[kind].set(isOn ? "on" : "off")} /></AnswerRow>;
}
/** A window of the app in each of them. */
const Picture = ({ of }: { of: Appearance }) => <span className={styles.picture}>{(of === "system" ? ["dark", "light"] : [of]).map(scheme => <span key={scheme} style={{ colorScheme: scheme }}><i /><span><b /><u /><u /></span></span>)}</span>;
