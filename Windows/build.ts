import { copyFile, rm } from "node:fs/promises";
import { build, type BuildOptions } from "esbuild";

// The program, its bridge, and the page: `dist` holds all that runs.
const isRelease = process.argv.includes("--release");
const usual: BuildOptions = { bundle: true, minify: isRelease, sourcemap: isRelease ? false : "linked", logLevel: "warning", absWorkingDir: import.meta.dirname };
const inside: BuildOptions = { ...usual, platform: "node", target: "node24", external: ["electron"], format: "cjs" };

await rm(new URL("dist", import.meta.url), { recursive: true, force: true });
await Promise.all([
  // `import.meta.dirname` does not exist in the format Electron starts fastest.
  build({ ...inside, entryPoints: ["src/main/main.ts"], outfile: "dist/main.cjs", define: { "import.meta.dirname": "__dirname" } }),
  build({ ...inside, entryPoints: ["src/preload.ts"], outfile: "dist/preload.cjs" }),
  build({
    ...usual, entryPoints: ["src/page/main.tsx"], outdir: "dist/page", format: "esm", target: "chrome140", jsx: "automatic",
    loader: { ".woff2": "file", ".svg": "text" }, define: { "process.env.NODE_ENV": JSON.stringify(isRelease ? "production" : "development") },
  }),
]);
await copyFile(new URL("src/page/index.html", import.meta.url), new URL("dist/page/index.html", import.meta.url));
