import { commit, startBattle } from "./battle.ts";
import type { Action, Battle, BattleEvent, BattleResult, Pack, Rejection, Setup } from "./types.ts";

export interface Script {
  readonly id: string;
  readonly seed: number;
  readonly setup?: Setup;
  readonly actions: readonly Action[];
}

/** The saved log form shared by every prototype. */
export interface BattleLog {
  readonly rejected: readonly { readonly action: number; readonly reason: Rejection }[];
  readonly result: BattleResult | null;
  readonly log: readonly BattleEvent[];
}

export const toBattleLog = (battle: Battle, rejected: BattleLog["rejected"] = []): BattleLog => ({
  rejected,
  result: battle.result,
  log: battle.log,
});

export function runScript(pack: Pack, script: Script): BattleLog {
  let battle = startBattle(pack, script.seed, script.setup);
  const rejected: { action: number; reason: Rejection }[] = [];
  for (const [index, action] of script.actions.entries()) {
    const outcome = commit(battle, action);
    if (outcome.rejected) rejected.push({ action: index, reason: outcome.rejected });
    battle = outcome.battle;
  }
  return toBattleLog(battle, rejected);
}
