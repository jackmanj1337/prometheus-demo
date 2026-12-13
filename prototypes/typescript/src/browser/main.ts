import { startPlayer } from "../interface/startPlayer.tsx";
import { browserHost } from "./host.ts";

const store = await startPlayer(browserHost);

// Service workers need a secure address: https, or this computer's own.
if (import.meta.env.PROD && "serviceWorker" in navigator) {
  try {
    await navigator.serviceWorker.register("./worker.js");
    await navigator.serviceWorker.ready;
    // Asks the browser not to clear the kept battle when space runs low.
    await navigator.storage?.persist?.();
    store.set({ note: "Ready to play offline." });
  } catch {
    store.set({ note: "This browser could not store the app, so it needs a connection to start." });
  }
}
