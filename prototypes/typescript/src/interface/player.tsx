import "pixi.js/unsafe-eval"; // Lets PixiJS run under a policy that forbids eval.
import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import { PlayerApp } from "./PlayerApp.tsx";
import { PlayerStore } from "./playerStore.ts";
import "./style.css";
import "./battle.css";

const store = new PlayerStore(window.host);
// Shown only once it is ready, so the first press on a controller finds Play.
await store.start();
createRoot(document.getElementById("root")!).render(
  <StrictMode>
    <PlayerApp store={store} />
  </StrictMode>,
);
