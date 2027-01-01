import "./design/theme.css";
import { createRoot } from "react-dom/client";
import { App } from "./App.tsx";
import { appearance } from "./settings/settings.ts";

document.documentElement.dataset.system = window.trame.system;
// The theme first: nothing shows in the other one meanwhile.
await window.trame.setAppearance(appearance.get());
createRoot(document.getElementById("root")!).render(<App />);
