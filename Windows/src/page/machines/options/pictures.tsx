import type { ReactNode } from "react";

// What the cards show: the greys of the interface, one strong line, and a touch that turns orange in the one that is chosen.

const body = "var(--track)", middle = "var(--muted)", strong = "var(--ink)", touch = "var(--touch)";
const Line = ({ x, y, width, ink = body, height = 3 }: { x: number; y: number; width: number; ink?: string; height?: number }) => <rect x={x} y={y} width={width} height={height} rx={height / 2} fill={ink} />;
const Cursor = ({ x, y }: { x: number; y: number }) => <rect x={x} y={y} width="5" height="9" rx="1" fill={touch} />;

const Screen = ({ children }: { children: ReactNode }) => (
  <svg width="110" height="64" viewBox="0 0 110 64" aria-hidden>
    <title>Écran</title>
    <rect width="110" height="64" rx="6" fill={body} />
    <rect x="3" y="3" width="104" height="58" rx="3" fill="var(--block)" />
    {children}
  </svg>
);

export type SystemFamily = "linux" | "windows" | "solaris" | "other";

/** The desktop of each kind of system, on the same screen. */
export function SystemPicture({ family }: { family: SystemFamily }) {
  switch (family) {
    case "linux": return (
      <Screen>
        <Line x={49} y={7} width={12} height={2} ink={middle} />
        {[16, 26, 36, 46].map(y => <rect key={y} x="9" y={y} width="6" height="6" rx="1.5" fill={body} />)}
        <rect x="21" y="15" width="78" height="38" rx="3" fill="var(--control)" />
        <Line x={28} y={23} width={34} />
        <Line x={28} y={31} width={48} />
        <path d="M29 39l4 3.5-4 3.5" fill="none" stroke={strong} strokeWidth="1.75" strokeLinecap="round" strokeLinejoin="round" />
        <Cursor x={38} y={38} />
      </Screen>
    );
    case "windows": return (
      <Screen>
        <rect x="21" y="11" width="68" height="32" rx="3" fill="var(--control)" />
        <circle cx="29" cy="19" r="2" fill={middle} />
        <Line x={35} y={17.5} width={18} ink={strong} />
        <Line x={27} y={26} width={44} />
        <Line x={27} y={33} width={32} />
        <rect x="3" y="50" width="104" height="11" fill={body} />
        {[0, 1].flatMap(row => [0, 1].map(column => <rect key={`${row}${column}`} x={36 + column * 3.5} y={52.5 + row * 3.5} width="2.5" height="2.5" fill={touch} />))}
        {[46, 56, 66].map(x => <rect key={x} x={x} y="52.5" width="6" height="6" rx="1.5" fill={middle} />)}
      </Screen>
    );
    case "solaris": return (
      <Screen>
        <clipPath id="horizon"><rect x="3" y="3" width="104" height="58" rx="3" /></clipPath>
        <g clipPath="url(#horizon)">
          {[44, 31].map(radius => <circle key={radius} cx="55" cy="61" r={radius} fill="none" stroke={body} strokeWidth="3" />)}
          <circle cx="55" cy="61" r="18" fill={touch} />
        </g>
      </Screen>
    );
    case "other": return <Screen>{[41, 55, 69].map(x => <circle key={x} cx={x} cy="32" r="3.5" fill={x === 55 ? touch : body} />)}</Screen>;
  }
}

/** Where one lands when the console of a container opens. */
export function ConsolePicture({ mode }: { mode: "tty" | "console" | "shell" }) {
  return (
    <svg width="110" height="64" viewBox="0 0 110 64" aria-hidden>
      <title>Terminal</title>
      <rect width="110" height="64" rx="7" fill="var(--block)" />
      {/* Somebody has to sign in. */}
      {mode === "tty" && <><Line x={12} y={20} width={52} /><Line x={12} y={35} width={24} ink={strong} /><Cursor x={41} y={32} /></>}
      {/* Everything the system says while it starts. */}
      {mode === "console" && [46, 60, 38, 30].map((width, row) => <g key={width}><circle cx="14" cy={15 + row * 11} r="2" fill={row === 3 ? touch : middle} /><Line x={21} y={13.5 + row * 11} width={width} ink={row === 3 ? strong : body} /></g>)}
      {/* Already inside, as root. */}
      {mode === "shell" && <><path d="M12 29h6M12 32h6M14.3 26.8l-1.3 7.5M17 26.8l-1.3 7.5" stroke={strong} strokeWidth="1.25" strokeLinecap="round" /><Cursor x={24} y={26} /></>}
    </svg>
  );
}
