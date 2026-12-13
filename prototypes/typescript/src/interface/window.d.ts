import type { Host } from "../desktop/host.ts";

declare global {
  interface Window {
    readonly host: Host;
  }
}
