import { HardDrive, type LucideIcon, MemoryStick, Server } from "lucide-react";
import type { ReactNode } from "react";
import { Gauge } from "../../design/Gauge.tsx";
import styles from "./hardware.module.css";

// What the cards show: the greys of the interface, and a touch that turns orange in the one that is chosen.

const body = "var(--track)", face = "var(--block)", pane = "var(--control)", middle = "var(--muted)", strong = "var(--ink)", touch = "var(--touch)";
const Line = ({ x, y, width, ink = body }: { x: number; y: number; width: number; ink?: string }) => <rect x={x} y={y} width={width} height="3" rx="1.5" fill={ink} />;
const Drawing = ({ width, height, children }: { width: number; height: number; children: ReactNode }) => <svg width={width} height={height} viewBox={`0 0 ${width} ${height}`} aria-hidden><title>Aperçu</title>{children}</svg>;

/** A processor on its board, seen from above. The more of it is lit, out of four rows, the more of its instructions a machine is given. Without a level: many names to choose from. */
export const ProcessorPicture = ({ level }: { level?: number }) => (
  <Drawing width={130} height={66}>
    {[0, 1, 2, 3].map(pin => {
      const y = 19 + pin * 9.33, reach = [26, 15, 20, 32][pin]!, other = [22, 33, 28, 15][pin]!;
      return (
        <g key={pin} stroke={pane} strokeWidth="1.5" fill={pane}>
          <path d={`M40 ${y}H${40 - reach}M90 ${y}H${90 + other}`} />
          <circle cx={40 - reach} cy={y} r="2" />
          <circle cx={90 + other} cy={y} r="2" />
          <path d={`M${51 + pin * 9.33} 3v5M${51 + pin * 9.33} 58v5`} strokeWidth="3" />
        </g>
      );
    })}
    <rect x="40" y="8" width="50" height="50" rx="9" fill={body} />
    {level === undefined
      ? [22, 16, 25, 19].map((width, row) => <g key={width}><circle cx="51" cy={20.5 + row * 8.5} r="2" fill={row ? middle : touch} /><Line x={56} y={19 + row * 8.5} width={width} ink={row ? middle : touch} /></g>)
      : [0, 1, 2, 3].flatMap(row => [0, 1, 2, 3].map(column => <rect key={`${row}${column}`} x={48 + column * 9} y={43 - row * 9} width="7" height="7" rx="1.5" fill={row < level ? touch : face} />))}
  </Drawing>
);

/** How much of what goes by is kept in the memory of the server, and how much of what has been written is on the disk already. */
export const CachePicture = ({ inMemory, onDisk, isRisky }: { inMemory: number; onDisk: number; isRisky?: boolean }) => (
  <div className={styles.lanes}>
    <div><MemoryStick size={14} strokeWidth={1.8} /><Gauge reading={inMemory} color="var(--memory)" height={13} /></div>
    <div><HardDrive size={14} strokeWidth={1.8} /><Gauge reading={onDisk} color={isRisky ? "var(--danger)" : "var(--disk)"} height={13} /></div>
  </div>
);

/** A row of sockets: the server is on it when it has an address there, and the machine when it is chosen. */
export const BridgePicture = ({ holdsServer, icon: Icon }: { holdsServer: boolean; icon: LucideIcon | undefined }) => (
  <div style={{ position: "relative", width: 104, height: 62 }}>
    {holdsServer && <Server size={17} strokeWidth={1.8} style={{ position: "absolute", left: 14, top: 3 }} />}
    {Icon && <Icon size={17} strokeWidth={1.8} color="var(--network)" style={{ position: "absolute", left: 73, top: 3 }} />}
    <Drawing width={104} height={62}>
      {holdsServer && <rect x="21.5" y="24" width="2" height="15" fill="var(--secondary)" />}
      {Icon && <rect x="80.5" y="24" width="2" height="15" fill="var(--network)" />}
      <rect y="37" width="104" height="22" rx="6" fill={body} />
      {[0, 1, 2, 3, 4, 5, 6].map(socket => <rect key={socket} x={7.5 + socket * 13.2} y="43" width="9" height="10" rx="2" fill={socket === 1 && holdsServer ? "var(--secondary)" : socket === 5 && Icon ? "var(--network)" : face} />)}
    </Drawing>
  </div>
);

/** What shows before the system does: lines of text, or a mark that fills up. */
export const FirmwarePicture = ({ isUEFI }: { isUEFI?: boolean }) => (
  <Drawing width={104} height={62}>
    <rect width="104" height="62" rx="6" fill={body} />
    <rect x="3" y="3" width="98" height="56" rx="3" fill={face} />
    {isUEFI ? <><path d="M52 15l11 4v7c0 7-4.600 11-11 14-6.400-3-11-7-11-14v-7z" fill={touch} /><Line x={34} y={47} width={36} /><Line x={34} y={47} width={22} ink={strong} /></> : <>{[38, 52, 30].map((width, row) => <Line key={width} x={11} y={12 + row * 8} width={width} />)}<Line x={11} y={42} width={18} ink={strong} /><rect x="33" y="39" width="5" height="9" rx="1" fill={touch} /></>}
  </Drawing>
);

/** The slots of a motherboard: long ones of one length, or a lane for each need. */
export const ChipsetPicture = ({ isExpress }: { isExpress?: boolean }) => (
  <Drawing width={104} height={62}>
    <rect width="104" height="62" rx="6" fill={body} />
    <rect x="9" y="12" width="26" height="26" rx="4" fill={face} />
    <rect x="15" y="18" width="14" height="14" rx="2" fill={touch} />
    {(isExpress ? [50, 16, 50, 26] : [44, 44, 44, 44]).map((width, row) => <rect key={row} x="45" y={10 + row * 12} width={width} height="6" rx="2" fill={isExpress && row === 0 ? strong : face} />)}
    <rect x="9" y="46" width="18" height="6" rx="2" fill={face} />
  </Drawing>
);

const Screen = ({ x, y, width, height, children }: { x: number; y: number; width: number; height: number; children?: ReactNode }) => (
  <g transform={`translate(${x} ${y})`}>
    <rect width={width} height={height} rx="5" fill={body} />
    <rect x="3" y="3" width={width - 6} height={height - 6} rx="2.5" fill={face} />
    {children}
  </g>
);
const Foot = ({ at, top }: { at: number; top: number }) => <><rect x={at - 4} y={top} width="8" height="5" fill={body} /><Line x={at - 14} y={top + 5} width={28} /></>;

/** What the person in front of the console will see. */
export function DisplayPicture({ display, screens = 1 }: { display: "std" | "virtio" | "virtio-gl" | "qxl" | "serial" | "none" | "vmware" | "cirrus"; screens?: number }) {
  switch (display) {
    case "std": return <Drawing width={116} height={66}><Screen x={22} y={2} width={72} height={52}><rect x="11" y="10" width="50" height="32" rx="3" fill={pane} /><circle cx="18" cy="18" r="2" fill={touch} /><Line x={23} y={16.5} width={18} ink={strong} /><Line x={16} y={25} width={34} /><Line x={16} y={32} width={24} /></Screen><Foot at={58} top={54} /></Drawing>;
    case "virtio": return <Drawing width={116} height={66}><Screen x={4} y={2} width={108} height={52}><rect x="8" y="9" width="52" height="34" rx="3" fill={pane} /><circle cx="15" cy="17" r="2" fill={touch} /><Line x={20} y={15.5} width={18} ink={strong} /><Line x={13} y={24} width={38} /><Line x={13} y={31} width={28} /><rect x="64" y="9" width="36" height="34" rx="3" fill={pane} /><Line x={70} y={16} width={22} /><Line x={70} y={24} width={16} /><Line x={70} y={32} width={20} /></Screen><Foot at={58} top={54} /></Drawing>;
    case "virtio-gl": return <Drawing width={116} height={66}><Screen x={4} y={2} width={108} height={52}><path d="M54 8l15.600 9L54 26l-15.600-9z" fill={touch} /><path d="M38.400 17L54 26v18l-15.600-9z" fill={middle} /><path d="M69.600 17L54 26v18l15.600-9z" fill={body} /></Screen><Foot at={58} top={54} /></Drawing>;
    case "qxl": {
      const width = [80, 52, 35, 26][screens - 1] ?? 26, height = Math.round(width * 0.66), left = (116 - screens * width - (screens - 1) * 4) / 2, scale = width / 80 + 0.25;
      return (
        <Drawing width={116} height={66}>
          {Array.from({ length: screens }, (_, index) => <Screen key={index} x={left + index * (width + 4)} y={54 - height} width={width} height={height}>{index === 0 ? <path transform={`translate(${width / 2 - 5 * scale} ${height / 2 - 7 * scale}) scale(${scale})`} d="M0 0v13l3-3 2 5 2.500-1-2-5h4.500z" fill={touch} /> : <Line x={width * 0.3} y={height / 2 - 1.5} width={width * 0.4} />}</Screen>)}
          {screens === 1 && <Foot at={58} top={54} />}
        </Drawing>
      );
    }
    case "serial": return <Drawing width={116} height={66}><rect x="6" y="3" width="104" height="58" rx="7" fill={face} /><Line x={18} y={16} width={40} /><Line x={18} y={26} width={62} /><path d="M19 39l4 3.500-4 3.500" fill="none" stroke={strong} strokeWidth="1.75" strokeLinecap="round" strokeLinejoin="round" /><rect x="28" y="38" width="5" height="9" rx="1" fill={touch} /></Drawing>;
    case "none": return <Drawing width={116} height={66}><rect x="17" y="3" width="82" height="50" rx="6" fill="none" stroke={body} strokeWidth="1.500" strokeDasharray="4 4" /><Line x={44} y={59} width={28} /></Drawing>;
    case "vmware": return <Drawing width={116} height={66}><rect x="11" y="3" width="94" height="59" rx="6" fill={face} /><path d="M11 14V9a6 6 0 0 1 6-6h82a6 6 0 0 1 6 6v5z" fill={body} />{[18, 24, 30].map(x => <circle key={x} cx={x} cy="8.5" r="1.5" fill={middle} />)}<rect x="30" y="23" width="56" height="30" rx="3" fill={pane} /><circle cx="37" cy="31" r="2" fill={touch} /><Line x={42} y={29.5} width={18} ink={strong} /><Line x={35} y={39} width={40} /></Drawing>;
    case "cirrus": return <Drawing width={116} height={66}><rect x="23" y="1" width="70" height="56" rx="9" fill={body} /><rect x="29" y="7" width="58" height="40" rx="8" fill={face} /><Line x={37} y={14} width={20} ink={strong} /><Line x={37} y={22} width={30} /><Line x={37} y={30} width={24} /><circle cx="83" cy="51.5" r="1.5" fill={touch} /><Line x={36} y={60} width={44} /></Drawing>;
  }
}
