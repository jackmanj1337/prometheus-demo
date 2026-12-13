/** Desktop shell: one window, file dialogs and the art folder. It holds no game rules. */
import { app, BrowserWindow, dialog, ipcMain, Menu, protocol } from "electron";
import { readdir, readFile } from "node:fs/promises";
import { basename, join, resolve } from "node:path";
import { parseArgs } from "node:util";
import { serveFrom, writeSafely } from "./files.ts";
import { HOST_CALLS, type Host, type OpenedFile } from "./host.ts";

const { values: options } = parseArgs({
  args: process.argv.slice(1),
  options: { pack: { type: "string" }, art: { type: "string" } },
  allowPositionals: true,
  strict: false, // Electron adds arguments of its own.
});
const pathOption = (value: unknown) => (typeof value === "string" ? resolve(value) : null);

const pages = join(import.meta.dirname, "interface");
const art = pathOption(options.art) ?? join(import.meta.dirname, "art");
const JSON_FILES = [{ name: "JSON files", extensions: ["json"] }];
const DISCARD_QUESTION = {
  type: "warning" as const,
  message: "Discard unsaved changes?",
  detail: "Changes made since the last save will be lost.",
  buttons: ["Discard changes", "Keep editing"],
  defaultId: 1,
  cancelId: 1,
};

function hostFor(window: BrowserWindow): Host {
  /** Only files the person picked may be written without asking again. */
  const chosen = new Set<string>();

  async function read(path: string): Promise<OpenedFile> {
    const text = await readFile(path, "utf8");
    chosen.add(path);
    return { path, name: basename(path), text };
  }
  async function save(path: string | null, suggestedName: string, text: string) {
    let target = path !== null && chosen.has(path) ? path : null;
    if (target === null) {
      const answer = await dialog.showSaveDialog(window, {
        defaultPath: suggestedName,
        filters: JSON_FILES,
      });
      if (answer.canceled || !answer.filePath) return null;
      target = answer.filePath;
    }
    await writeSafely(target, text);
    return { path: target, name: basename(target) };
  }

  return {
    async startupPack() {
      const path = pathOption(options.pack);
      return path === null ? null : read(path);
    },
    async openPack() {
      const { canceled, filePaths } = await dialog.showOpenDialog(window, {
        properties: ["openFile"],
        filters: JSON_FILES,
      });
      const [path] = filePaths;
      return canceled || path === undefined ? null : read(path);
    },
    async savePack(path, suggestedName, text) {
      const saved = await save(path, suggestedName, text);
      if (saved) chosen.add(saved.path);
      return saved;
    },
    saveLog: (suggestedName, text) => save(null, suggestedName, text),
    async confirmDiscard() {
      const { response } = await dialog.showMessageBox(window, DISCARD_QUESTION);
      return response === 0;
    },
    async listSkins() {
      return (await readdir(art)).filter((name) => /^skin-.+\.json$/.test(name)).sort();
    },
  };
}

protocol.registerSchemesAsPrivileged([
  { scheme: "app", privileges: { standard: true, secure: true, supportFetchAPI: true } },
]);

app.on("window-all-closed", () => app.quit());

void app.whenReady().then(async () => {
  protocol.handle("app", (request) => {
    const path = decodeURIComponent(new URL(request.url).pathname);
    return path.startsWith("/art/") ? serveFrom(art, path.slice(5)) : serveFrom(pages, path);
  });
  // The page has its own buttons and shortcuts. The default menu would take Ctrl+Z first.
  Menu.setApplicationMenu(null);
  const window = new BrowserWindow({
    width: 1280,
    height: 800,
    useContentSize: true,
    minWidth: 1000,
    minHeight: 640,
    title: "Prometheus editor",
    backgroundColor: "#14171c",
    webPreferences: { preload: join(import.meta.dirname, "preload.cjs") },
  });
  window.webContents.setWindowOpenHandler(() => ({ action: "deny" }));
  window.webContents.on("will-navigate", (event) => event.preventDefault());
  // The page refuses to close while it has unsaved changes.
  window.webContents.on("will-prevent-unload", (event) => {
    if (dialog.showMessageBoxSync(window, DISCARD_QUESTION) === 0) event.preventDefault();
  });

  const host = hostFor(window);
  for (const name of HOST_CALLS)
    ipcMain.handle(name, (_event, ...args) =>
      (host[name] as (...args: unknown[]) => unknown)(...args),
    );
  await window.loadURL("app://editor/index.html");
});
