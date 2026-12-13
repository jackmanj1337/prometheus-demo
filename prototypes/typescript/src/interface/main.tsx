import "pixi.js/unsafe-eval"; // Lets PixiJS run under a policy that forbids eval.
import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import type { Host } from "../desktop/host.ts";
import { App } from "./App.tsx";
import { EditorStore } from "./store.ts";
import "./style.css";

declare global {
  interface Window {
    readonly host: Host;
  }
}

const store = new EditorStore(window.host);
createRoot(document.getElementById("root")!).render(
  <StrictMode>
    <App store={store} />
  </StrictMode>,
);
void store.start();
