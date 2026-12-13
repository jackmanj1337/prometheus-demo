import { openApp } from "./window.ts";

openApp({
  title: "Prometheus player",
  page: "player.html",
  width: 1280,
  height: 800,
  minWidth: 480,
  minHeight: 360,
});
