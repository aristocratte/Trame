import { ArrowDownAZ, Cable, CaseSensitive, Gauge, GitFork, Hash, Heart, Keyboard, Languages, Layers, Lock, Mail, Network, Plus, Scale, SlidersHorizontal, Split, SquareTerminal, Tag, Trash2, User } from "lucide-react";
import { useState } from "react";
import { Button } from "../../design/buttons.tsx";
import { Advanced, AnswerRow, CheckedField, ChoiceCards, FieldGrid, IconButton, NumberField, Paragraph, Picker, Switch, TextField, Titled } from "../../design/controls.tsx";
import { Sheet } from "../../design/overlays.tsx";
import { Explanation, Fact } from "../../design/parts.tsx";
import { keyboards } from "../../machines/options/BehaviourBlock.tsx";
import {
  areSameOptions, changeServerOptions, fieldIn, greetingOf, isTag, limitedWorks, limitOf, numbersOf, readingServerOptions, type ServerOptions, shutdownPolicies, type TagColor, tagColorsOf, tagFreedoms, tagShapes, wayOf, withField, withGreeting, withNumbers, withOption, withTagColors, withWay,
} from "../../proxmox/serverOptions.ts";
import { useHost } from "../host.ts";
import { DeskBlock, useBlock } from "./block.tsx";
import styles from "./system.module.css";
import { cardPrefixFlaw, freedomWords, inkOf, languages, limitWords, mailFlaw, networkFlaw, numberWords, policyWords, proxyFlaw, securityKeyParts, shapeWords, webConsoles, workWords } from "./words.ts";

/** What holds for the whole server: its consoles, its mails, the numbers and the addresses it gives, how tags look. */
export function OptionsBlock() {
  const { node } = useHost(), desk = useBlock(readingServerOptions), /** Each opens on what was read, or on what was typed and refused. */ [sheet, open] = useState<{ is: "options" | "tags"; options: ServerOptions; known: ServerOptions }>(), titled = (choices: readonly { value: string; title: string }[], value: string | undefined) => choices.find(choice => choice.value === (value ?? ""))?.title ?? value;
  const save = (is: "options" | "tags", options: ServerOptions, known: ServerOptions) => void desk.send(link => changeServerOptions(link, known, options), { correct: () => open({ is, options, known }) }), props = sheet && { options: sheet.options, close: () => open(undefined), save: (options: ServerOptions) => save(sheet.is, options, sheet.known) };
  return (
    <>
      <DeskBlock title="Options de Proxmox" desk={desk} actions={options => <><Button onClick={() => open({ is: "tags", options, known: options })}>Étiquettes</Button><Button onClick={() => open({ is: "options", options, known: options })}>Modifier</Button></>}>
        {options => {
          const limits = limitWords(options), colors = tagColorsOf(options);
          return (
            <>
              <dl className={styles.facts}>
                <Fact icon={Keyboard} title="Clavier" help="Des consoles de l’interface web">{titled(keyboards, options.keyboard)}</Fact>
                <Fact icon={Languages} title="Langue" help="De l’interface web">{titled(languages, options.language)}</Fact>
                <Fact icon={Mail} title="Courriels" help="Leur expéditeur">{options.email_from ?? `root@${node}`}</Fact>
                <Fact icon={Split} title="Proxy">{options.http_proxy ?? "Aucun"}</Fact>
                <Fact icon={Hash} title="Numéros" help="Ceux des nouvelles machines">{numberWords(options)}</Fact>
                <Fact icon={Cable} title="Cartes" help="Le début de leur adresse MAC">{`${options.mac_prefix ?? "BC:24:11"}…`}</Fact>
                {limits.length > 0 && <Fact icon={Gauge} title="Débits">{limits.join(", ")}</Fact>}
              </dl>
              {colors.length > 0 && <div className={styles.chips}>{colors.map(color => <TagChip key={color.tag} color={color} />)}</div>}
            </>
          );
        }}
      </DeskBlock>
      {props && (sheet.is === "tags" ? <TagsSheet {...props} /> : <OptionsSheet {...props} />)}
    </>
  );
}
type SheetProps = { options: ServerOptions; close: () => void; save: (options: ServerOptions) => void };

/** The options of the whole server, those that are often wanted first. */
function OptionsSheet({ options: first, close, save }: SheetProps) {
  const { node, cluster } = useHost(), isAlone = cluster.nodes.length === 1, [options, set] = useState(first), edit = (name: string) => (value: string) => set(withOption(options, name, value)), numbers = numbersOf(options), way = wayOf(options), areNumbersWrong = (numbers.first ?? 100) > (numbers.last ?? 999_999_999);
  const entry = (title: string, name: string, placeholder: string, flawOf: (text: string) => string | undefined) => <Titled title={title}><CheckedField label={title} value={options[name] ?? ""} set={text => edit(name)(text.trim())} placeholder={placeholder} flaw={flawOf(options[name] ?? "")} /></Titled>;
  return (
    <Sheet icon={SlidersHorizontal} title="Options de Proxmox" confirmation="Enregistrer" isReady={!areNumbersWrong && !areSameOptions(options, first)} width={600} close={close} confirm={() => save(options)}>
      <FieldGrid>
        <Titled title="Clavier des consoles"><Picker label="Clavier des consoles" value={options.keyboard ?? ""} set={edit("keyboard")} choices={keyboards} width="100%" /></Titled>
        <Titled title="Langue de l’interface web"><Picker label="Langue de l’interface web" value={options.language ?? ""} set={edit("language")} choices={languages} width="100%" /></Titled>
        {entry("Expéditeur des courriels", "email_from", `root@${node}`, mailFlaw)}
        {entry("Proxy pour les téléchargements", "http_proxy", "Aucun", proxyFlaw)}
        <Titled title="Numéros des nouvelles machines">
          <div className={styles.range}>
            <NumberField label="Premier numéro" value={numbers.first} set={first => set(withNumbers(options, { ...numbers, first }))} min={100} max={999_999_998} placeholder="100" width="100%" />
            à
            <NumberField label="Dernier numéro" value={numbers.last} set={last => set(withNumbers(options, { ...numbers, last }))} min={100} max={999_999_998} placeholder="999999" width="100%" />
          </div>
        </Titled>
        {entry("Début des adresses MAC", "mac_prefix", "BC:24:11", cardPrefixFlaw)}
      </FieldGrid>
      {areNumbersWrong && <Explanation>Le dernier numéro doit être plus grand que le premier</Explanation>}
      <Advanced>
        <Titled title="Débit le plus élevé">
          <div>
            {/* With one host, nothing ever moves from one to the other. Proxmox counts in KiB, people in megabytes. */}
            {limitedWorks.filter(work => !isAlone || work !== "migration").map(work => { const limit = limitOf(options, work); return <AnswerRow key={work} icon={Gauge} title={workWords[work]}><NumberField label={workWords[work]} value={limit === null ? null : limit / 1024} set={rate => set(withField(options, "bwlimit", work, rate === null ? "" : String(Math.max(1, Math.round(rate * 1024)))))} isWhole={false} min={0.1} max={1e6} unit="Mo/s" placeholder="Sans limite" width={140} /></AnswerRow>; })}
          </div>
        </Titled>
        <div>
          <AnswerRow icon={Layers} title="Machines traitées en même temps"><NumberField label="Machines traitées en même temps" value={options.max_workers ? Number(options.max_workers) : null} set={count => edit("max_workers")(count === null ? "" : String(count))} min={1} max={64} placeholder="4" /></AnswerRow>
          <AnswerRow icon={SquareTerminal} title="Console de l’interface web"><Picker label="Console de l’interface web" value={options.console ?? ""} set={edit("console")} choices={webConsoles} width={168} /></AnswerRow>
          {!isAlone && (
            <>
              <AnswerRow icon={Lock} title="Chiffrer les machines qui changent de serveur"><Switch label="Chiffrer les machines qui changent de serveur" isOn={way.isSafe} set={isSafe => set(withWay(options, { ...way, isSafe }))} /></AnswerRow>
              <AnswerRow icon={Network} title="Réseau qu’elles prennent"><div style={{ width: 200, marginLeft: "auto" }}><CheckedField label="Réseau qu’elles prennent" value={way.network} set={text => set(withWay(options, { ...way, network: text.trim() }))} placeholder="Celui du groupe" flaw={networkFlaw(way.network)} /></div></AnswerRow>
              <AnswerRow icon={Heart} title="Quand un serveur s’éteint, ses machines à garder allumées"><Picker label="Quand un serveur s’éteint" value={fieldIn(options, "ha", "shutdown_policy") || "conditional"} set={policy => set(withField(options, "ha", "shutdown_policy", policy === "conditional" ? "" : policy))} choices={shutdownPolicies.map(value => ({ value, title: policyWords[value] }))} width={200} /></AnswerRow>
              <AnswerRow icon={Scale} title="Les répartir selon leur mémoire et leur processeur"><Switch label="Les répartir selon leur mémoire et leur processeur" isOn={fieldIn(options, "crs", "ha") === "static"} set={isOn => set(withField(options, "crs", "ha", isOn ? "static" : ""))} /></AnswerRow>
              <AnswerRow icon={GitFork} title="Les répartir à chaque démarrage"><Switch label="Les répartir à chaque démarrage" isOn={fieldIn(options, "crs", "ha-rebalance-on-start") === "1"} set={isOn => set(withField(options, "crs", "ha-rebalance-on-start", isOn ? "1" : ""))} /></AnswerRow>
            </>
          )}
        </div>
        <Titled title="Message avant la connexion à l’interface web"><Paragraph label="Message avant la connexion" rows={2} value={greetingOf(options)} set={text => set(withGreeting(options, text))} placeholder="Aucun" /></Titled>
        {/* WebAuthn: how security keys know this server, in a browser. */}
        <FieldGrid>{securityKeyParts.map(([part, title, example]) => <Titled key={part} title={title}><TextField label={title} value={fieldIn(options, "webauthn", part)} set={text => set(withField(options, "webauthn", part, text.trim()))} placeholder={example} /></Titled>)}</FieldGrid>
      </Advanced>
    </Sheet>
  );
}

/** A tag as the web interface draws it. */
const TagChip = ({ color }: { color: TagColor }) => <span className={styles.chip} style={{ color: inkOf(color), background: `#${color.ground}` }}>{color.tag || "étiquette"}</span>;
const wordsIn = (text: string) => text.split(/[,;\s]+/).filter(Boolean);
/** Several tags, typed one after the other. */
function TagsField({ title, value, set }: { title: string; value: string; set: (value: string) => void }) {
  const [text, setText] = useState(wordsIn(value).join(" "));
  return <Titled title={title}><CheckedField label={title} value={text} set={text => { setText(text); set(wordsIn(text).join(";")); }} placeholder="web base" flaw={wordsIn(text).every(isTag) ? undefined : "Des lettres sans accent, des chiffres, et _ - + ."} /></Titled>;
}
/** How the web interface draws the tags of machines, and who may put them. */
function TagsSheet({ options: first, close, save }: SheetProps) {
  const { cluster } = useHost(), [options, set] = useState(first), /** Apart from the options, which have no place for a tag whose name is being typed. */ [colors, setColors] = useState(() => tagColorsOf(first)), field = (name: string) => fieldIn(options, "tag-style", name), freedom = fieldIn(options, "user-tag-access", "user-allow") || "free";
  const known = [...new Set(cluster.machines.flatMap(({ tags }) => tags))].sort(), bare = known.filter(name => !colors.some(({ tag }) => tag === name)), next = withTagColors(options, colors), edit = (index: number, news: Partial<TagColor>) => setColors(colors.with(index, { ...colors[index]!, ...news }));
  const add = (tag: string) => setColors([...colors, { tag, ground: "f2682a", ink: undefined }]), isReady = colors.every(({ tag }) => isTag(tag)) && new Set(colors.map(({ tag }) => tag)).size === colors.length && !areSameOptions(next, first);
  return (
    <Sheet icon={Tag} title="Étiquettes" confirmation="Enregistrer" isReady={isReady} width={600} close={close} confirm={() => save(next)}>
      <Titled title="Dans la liste des machines"><ChoiceCards label="Dans la liste des machines" narrowest={124} value={tagShapes.find(shape => shape === field("shape")) ?? "circle"} set={shape => set(withField(options, "tag-style", "shape", shape === "circle" ? "" : shape))} cards={tagShapes.map(shape => ({ value: shape, title: shapeWords[shape], picture: <span className={styles.shape} data-shape={shape}><i /><b style={{ background: "var(--processor)" }} /><b style={{ background: "var(--memory)" }} /></span> }))} /></Titled>
      <Titled title="Couleurs">
        {colors.map((color, index) => (
          <div key={index} className={styles.color}>
            <CheckedField label="Étiquette" value={color.tag} set={tag => edit(index, { tag })} placeholder="web" flaw={color.tag && !isTag(color.tag) ? "Des lettres sans accent, des chiffres, et _ - + ." : undefined} />
            <input type="color" aria-label={`Couleur de ${color.tag}`} value={`#${color.ground}`} onChange={event => edit(index, { ground: event.target.value.slice(1) })} />
            <span><TagChip color={color} /></span>
            <IconButton icon={Trash2} label="Retirer cette couleur" isFilled={false} onClick={() => setColors(colors.toSpliced(index, 1))} />
          </div>
        ))}
        <div className={styles.chips} style={{ marginTop: 0 }}>{bare.slice(0, 8).map(name => <Button key={name} icon={Plus} onClick={() => add(name)}>{name}</Button>)}<Button icon={Plus} onClick={() => add("")}>Une autre</Button></div>
      </Titled>
      <Advanced>
        <div>
          <AnswerRow icon={ArrowDownAZ} title="Ranger par ordre alphabétique"><Switch label="Ranger par ordre alphabétique" isOn={field("ordering") !== "config"} set={isOn => set(withField(options, "tag-style", "ordering", isOn ? "" : "config"))} /></AnswerRow>
          <AnswerRow icon={CaseSensitive} title="Distinguer majuscules et minuscules"><Switch label="Distinguer majuscules et minuscules" isOn={field("case-sensitive") === "1"} set={isOn => set(withField(options, "tag-style", "case-sensitive", isOn ? "1" : ""))} /></AnswerRow>
          <AnswerRow icon={User} title="Permises à qui n’administre pas le serveur"><Picker label="Permises à qui n’administre pas le serveur" value={freedom} set={value => set(withField(options, "user-tag-access", "user-allow", value === "free" ? "" : value))} choices={tagFreedoms.map(value => ({ value, title: freedomWords[value] }))} width={176} /></AnswerRow>
        </div>
        {(freedom === "list" || freedom === "existing") && <TagsField title="La liste" value={fieldIn(options, "user-tag-access", "user-allow-list")} set={list => set(withField(options, "user-tag-access", "user-allow-list", list))} />}
        <TagsField title="Réservées à qui administre le serveur" value={options["registered-tags"] ?? ""} set={list => set(withOption(options, "registered-tags", list))} />
      </Advanced>
    </Sheet>
  );
}
