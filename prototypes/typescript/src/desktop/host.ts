/** What the interface may ask of the desktop. The preload script exposes exactly this. */
export interface Host {
  /** The file named on the command line, if any. */
  startupPack(): Promise<OpenedFile | null>;
  /** Null when the person cancels. */
  openPack(): Promise<OpenedFile | null>;
  /** Asks where to save when `path` is null. */
  savePack(path: string | null, suggestedName: string, text: string): Promise<SavedFile | null>;
  saveLog(suggestedName: string, text: string): Promise<SavedFile | null>;
  /** A file of action scripts, for its starting states. Null when the person cancels. */
  openStarts(): Promise<OpenedFile | null>;
  confirmDiscard(): Promise<boolean>;
  /** File names of the skins in the art folder. */
  listSkins(): Promise<readonly string[]>;
}

export interface SavedFile {
  readonly path: string;
  readonly name: string;
}

export interface OpenedFile extends SavedFile {
  readonly text: string;
}

export const HOST_CALLS = [
  "startupPack",
  "openPack",
  "savePack",
  "saveLog",
  "openStarts",
  "confirmDiscard",
  "listSkins",
] as const satisfies readonly (keyof Host)[];
