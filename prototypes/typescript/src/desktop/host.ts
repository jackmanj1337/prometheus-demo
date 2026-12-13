/** What both apps may ask of whatever they run on. */
export interface AppHost {
  saveLog(suggestedName: string, text: string): Promise<{ readonly name: string } | null>;
  /** File names of the skins in the art folder. */
  listSkins(): Promise<readonly string[]>;
}

/** What the player app needs. The desktop and the browser each supply it. */
export interface PlayerHost extends AppHost {
  /** The file named on the command line, if any. */
  startupPack(): Promise<TextFile | null>;
  /** Null when the person cancels. */
  openPack(): Promise<TextFile | null>;
  /** A file of action scripts, for its starting states. Null when the person cancels. */
  openStarts(): Promise<TextFile | null>;
}

/** Everything the desktop offers. The preload script exposes exactly this. */
export interface Host extends PlayerHost {
  startupPack(): Promise<OpenedFile | null>;
  openPack(): Promise<OpenedFile | null>;
  /** Asks where to save when `path` is null. */
  savePack(path: string | null, suggestedName: string, text: string): Promise<SavedFile | null>;
  confirmDiscard(): Promise<boolean>;
}

export interface TextFile {
  readonly name: string;
  readonly text: string;
}

export interface SavedFile {
  readonly path: string;
  readonly name: string;
}

export interface OpenedFile extends SavedFile, TextFile {}

export const HOST_CALLS = [
  "startupPack",
  "openPack",
  "savePack",
  "saveLog",
  "openStarts",
  "confirmDiscard",
  "listSkins",
] as const satisfies readonly (keyof Host)[];
