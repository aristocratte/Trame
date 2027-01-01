import "./design/theme.css";
import { createRoot } from "react-dom/client";
import { App } from "./App.tsx";

document.documentElement.dataset.system = window.trame.system;
createRoot(document.getElementById("root")!).render(<App />);
