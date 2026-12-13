import "pixi.js/unsafe-eval"; // Lets PixiJS run under a policy that forbids eval.
import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import type { PlayerHost } from "../desktop/host.ts";
import { PlayerApp } from "./PlayerApp.tsx";
import { PlayerStore } from "./playerStore.ts";
import "./style.css";
import "./battle.css";

/** Shows the player app on whatever it runs on: the desktop or a browser. */
export async function startPlayer(host: PlayerHost): Promise<PlayerStore> {
  const store = new PlayerStore(host);
  // Shown only once it is ready, so the first press on a controller finds Play.
  await store.start();
  createRoot(document.getElementById("root")!).render(
    <StrictMode>
      <PlayerApp store={store} />
    </StrictMode>,
  );
  return store;
}
