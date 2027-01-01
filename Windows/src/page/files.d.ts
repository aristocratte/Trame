declare module "*.module.css" {
  const names: Record<string, string>;
  export default names;
}
declare module "*.css";
declare module "*.svg" {
  const text: string;
  export default text;
}
interface Window {
  trame: import("../bridge.ts").Bridge;
}
