import type { PlayerHost, TextFile } from "../desktop/host.ts";

/** Lets the person choose a file. Browsers allow this only just after a click, tap or key. */
function pickFile(): Promise<TextFile | null> {
  const input = document.createElement("input");
  input.type = "file";
  input.accept = ".json,application/json";
  return new Promise((resolve, reject) => {
    input.addEventListener("cancel", () => resolve(null));
    input.addEventListener("change", () => {
      const file = input.files?.[0];
      if (!file) return resolve(null);
      file.text().then((text) => resolve({ name: file.name, text }), reject);
    });
    input.click();
  });
}

const isAbort = (error: unknown) => error instanceof DOMException && error.name === "AbortError";

/** iPhones and iPads save through their share sheet. Nothing else has `standalone`. */
async function share(file: File): Promise<"shared" | "cancelled" | "unavailable"> {
  if (!("standalone" in navigator) || !navigator.canShare?.({ files: [file] })) return "unavailable";
  try {
    await navigator.share({ files: [file] });
    return "shared";
  } catch (error) {
    return isAbort(error) ? "cancelled" : "unavailable";
  }
}

function download(file: File): void {
  const link = document.createElement("a");
  link.href = URL.createObjectURL(file);
  link.download = file.name;
  link.click();
  setTimeout(() => URL.revokeObjectURL(link.href), 60_000);
}

/** What the player app needs, from a browser instead of the desktop. */
export const browserHost: PlayerHost = {
  startupPack: () => Promise.resolve(null),
  openPack: pickFile,
  openStarts: pickFile,
  async saveLog(suggestedName, text) {
    const file = new File([text], suggestedName, { type: "application/json" });
    const outcome = await share(file);
    if (outcome === "cancelled") return null;
    if (outcome === "unavailable") download(file);
    return { name: file.name };
  },
  async listSkins() {
    const response = await fetch("art/skins.json");
    if (!response.ok) throw new Error("The list of skins is missing.");
    return (await response.json()) as string[];
  },
};
