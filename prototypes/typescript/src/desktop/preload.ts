import { contextBridge, ipcRenderer } from "electron";
import { HOST_CALLS } from "./host.ts";

contextBridge.exposeInMainWorld(
  "host",
  Object.fromEntries(
    HOST_CALLS.map((name) => [name, (...args: unknown[]) => ipcRenderer.invoke(name, ...args)]),
  ),
);
