# Milestone 0 shared prototype specification

Draft for owner review, 2026-12-12. Planning material only. The `checker/` folder verifies this document and must not be given to prototype agents.

## Scope
Each prototype supplies an editor, a playable battle and a headless runner over one simulation. Both apps may be development builds. Installers, progression, networking, sync, advanced AI and extensive customization are excluded.

Also left out: no skills, Pair Up, items, healing, experience, weapon wear or per-class movement costs. Terrain is plain, forest and wall. Movement is four-directional. Units pass through allies, not enemies, and cannot stop on an occupied tile.

## Battle
`(0,0)` is top left. `F` is forest, `#` is wall, `O` marks the objective on plain terrain.

```
    01234567
0   ........
1   .F....O.
2   ...F.#..
3   ..##.F..
4   .F......
5   ....F...
6   ..F.....
7   ........
```

| Unit | Tile | HP | STR | MAG | DEF | RES | SKL | SPD | LUK | MOV | Weapon |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Captain (ally, protected, can seize) | 0,6 | 20 | 6 | 0 | 5 | 2 | 6 | 7 | 5 | 4 | Lance |
| Blade (ally) | 1,6 | 20 | 6 | 0 | 4 | 1 | 7 | 8 | 3 | 4 | Sword |
| Mage (ally) | 0,7 | 16 | 1 | 6 | 2 | 5 | 6 | 6 | 4 | 4 | Tome |
| Lancer (enemy) | 4,4 | 18 | 6 | 0 | 4 | 1 | 5 | 5 | 1 | 4 | Lance |
| Archer (enemy) | 6,3 | 16 | 5 | 0 | 3 | 2 | 6 | 5 | 1 | 4 | Bow |
| Keep Guard (enemy) | 6,1 | 22 | 7 | 0 | 7 | 1 | 4 | 2 | 0 | 3 | Lance |

| Weapon | Might | Hit | Crit | Weight | Range | Uses |
| --- | --- | --- | --- | --- | --- | --- |
| Lance | 5 | 80 | 0 | 3 | 1 | STR against DEF |
| Sword | 4 | 90 | 5 | 2 | 1 | STR against DEF |
| Tome | 4 | 85 | 0 | 2 | 1 to 2 | MAG against RES |
| Bow | 5 | 85 | 0 | 2 | 2 | STR against DEF |

These numbers are new and exist only for comparison. The Captain's shortest route to the objective costs 11, so turn 3 is the earliest possible capture if the tile is free.

## Rules to preserve
- Battle Speed = SPD − max(0, weight − STR). Accuracy = 2 × SKL + LUK + hit. Dodge = 2 × Battle Speed + LUK. Hit and crit chances clamp to 0 to 100.
- Crit chance = floor(SKL / 2) + weapon crit − target LUK.
- Damage = max(0, attacking stat + might + weapon relationship bonus − defending stat − terrain defence). A critical triples this result. A hit can deal 0.
- Forest costs 2 to enter. For each strike, the unit being struck gains its tile's +15 Dodge and +1 defence. This includes an attacker being countered, and it applies against magic too. The striking unit's own tile never helps its strike.
- Lance beats sword: +10 hit and +2 damage, and the reverse penalty for the sword. This relationship is pack data.
- Order: attack, counter if in range, then one follow-up for a Battle Speed lead of at least 5. Either side can earn the follow-up, if its weapon reaches. Fix the list first. Stop when a unit falls.
- A strike draws two values from 0 to 99 and hits when floor((a + b) / 2) is below the hit chance. Draw a crit value only after a hit. It is critical when that value is below the crit chance.
- Each unit commits at most one action per phase. Every unit is ready again when any phase starts.
- The turn number rises after the last faction's phase ends. Objectives are then checked before the next phase starts, so a turn-limit defeat logs turn 9 and no `phase_start`.
- Check objectives after a whole exchange, after Seize and after each phase ends. Check defeat before victory. Defeat when the turn number exceeds 8. Killing every enemy does not win.

## Deterministic choices the legacy documents leave open
- Units act in the order the pack lists them. Each living enemy commits exactly one action, `attack` or `wait`, even when it stays put. The enemy then ends its own phase.
- **Target:** the hostile with the lowest movement cost from the enemy, ignoring all units in the way. Cost includes entering the hostile's tile and excludes the enemy's own tile. Ignore a hostile that walls cut off unless all are cut off. Then use grid distance. Ties go to the first listed.
- **Destination:** among reachable tiles that allow an attack on any hostile, the one nearest the target by grid distance. If there are none, the reachable tile nearest the target. Ties go to the lowest row, then the lowest column. Staying put counts as reachable.
- **Attack:** the hostile in range that is nearest by grid distance, even if it is not the target above. Ties go to the first listed.
- Grid distance is columns plus rows. Reachable tiles do respect units in the way.

## Dice

SHA-256 replaces Godot's generator. Every candidate can compute it, and it avoids differences in how languages handle large integers. Text is UTF-8 and hashes are lowercase hexadecimal.

| Step | Definition |
| --- | --- |
| Start | `history = sha256("prometheus-m0\|" + seed)` |
| Draw number n, from 0 | Take the first 8 hex digits of `sha256("draw\|" + history + "\|" + record + "\|" + n)` as a whole number. The result is `floor(number × 100 / 2^32)`. |
| After a committed action | `history = sha256("next\|" + history + "\|" + record)` |

A record is `unit|from|to|action|target`, where the action is `attack`, `wait` or `seize`, for example `lancer|4,4|1,5|attack|blade`. Use `-` when there is no target. Ending any phase, including the enemy's, commits `end_phase|faction`. The draw number keeps counting through one exchange.

Repeating the same decision from the same point gives the same result. Choosing differently may not. This preserves the legacy behaviour. The dice values themselves are new.

## Pack format

One JSON file, shown in full in [reference-battle.json](reference-battle.json). Its art sits in a separate folder. Milestone 0 needs no archive or manifest. Those belong to Milestone 1.

- Tiles are `[column, row]` from the top left. All rule values are whole numbers.
- List order is meaningful for units and factions.
- Objectives belong to alliances. All victory rules must be met. Any defeat rule is enough.
- Every field in the reference battle is required, and no others are allowed. `seize` is the only victory rule. `protect` and `turn_limit` are the only defeat rules.
- `attack` is `str` or `mag`. `defense` is `def` or `res`. `controller` is `person` or `ai`. A `null` terrain cost means impassable.
- Keep `status` and `pack_version` unchanged. They have no effect in Milestone 0.
- Saving and reopening must preserve meaning. Spacing and key order may change. Numbers must stay whole, so `6` must not become `6.0`.

### Broken packs

[broken-packs/](broken-packs/) has one sample for each code, with the answers in [expected.json](broken-packs/expected.json). Locations are paths such as `/units/3/tile`, counting from 0.

**Cannot open.** Report the first problem found and keep any pack already open.

| Code | Meaning |
| --- | --- |
| `unknown_version` | `format_version` is not 1. Check this first. |
| `unknown_field`, `missing_field`, `wrong_type` | A field does not match the format. |
| `uneven_grid` | Rows are empty or differ in length. |
| `unknown_reference` | A name or grid symbol has no definition, or a fixed choice is not one listed above. |
| `duplicate_id` | Two units or two factions share an ID. |

A file that is not valid JSON is also refused, with any clear message.

**Opens for editing, but blocks play.** Report every problem, in any order.

| Code | Meaning and location |
| --- | --- |
| `missing_objective` | The person's alliance has no victory rule. Other alliances do not need one. Points to the empty list. |
| `no_eligible_unit` | No unit in that alliance can seize. Points to the seize rule. |
| `invalid_objective_tile` | A seize tile is a wall or off the map. Points to the tile. |
| `missing_protected_unit` | A protected unit is not in the pack. Points to the unit name in the rule. |
| `unit_outside_map`, `unit_on_wall` | Points to that unit's tile. |
| `overlapping_units` | Points to the tile of each later unit in the overlap. |

## Looks and reskinning

![The reference battle in the default skin](preview.png)

Designers should be able to change most of how the game looks. Milestone 0 proves the first step: rules never depend on art.

- The pack names a sprite for each unit and a type for each terrain. A skin file maps those names to images and team colours.
- The image above is an illustration and lacks the objective border asked for below.
- Two skins are supplied: [default](art/skin-default.json) and [alternate](art/skin-alternate.json). Changing skin needs no code change and never changes an event log.
- A missing image shows an obvious placeholder and a message. The battle stays playable. [skin-missing-image.json](art/skin-missing-image.json) tests this.
- Unit frames are 32 by 32 pixels on a 16-pixel tile grid. Draw both at the same scale, centre the unit on its tile, and put frame line 26 at the bottom of the tile. Let sprites overlap the tile above.
- Each row of a unit image is one direction. Column 0 is enough. If you animate, skip empty frames, because some units have fewer.
- Show a team ring under every unit. The swordsman's front view is identical for every team without one.
- Keep the objective visible when a unit stands on it, for example with a border.

Art sources and permissions are in [art/SOURCES.md](art/SOURCES.md).

## Action scripts and event log

[action-scripts.json](action-scripts.json) holds the test inputs. Each names a seed, an optional `setup` and the player's actions.

- `setup` can set the starting `turn`, `remove` units, and change a unit's `tile`, current `hp` or `mov`. It skips the play-blocking checks.
- Moving and acting form one committed action. The simulation runs enemy phases itself.
- A phase ends only with `end_phase`. An app may send it automatically in normal play, but never while running a script.
- Scripts may stop before the battle ends. Nothing extra is logged.

**Headless runner:** `<runner> <pack.json> <scripts.json> <output folder>` writes one `<script id>.json` per script in the same form as `expected/`. It exits with 0 when every script ran. The editor preview and both player builds must also let a tester choose the seed and save the log in that form.

The log is an ordered list of these events. Compare parsed values and order, not file bytes.

| `event` | Other fields |
| --- | --- |
| `battle_start` | `seed`, `turn` |
| `phase_start`, `phase_end` | `turn`, `faction` |
| `action` | `unit`, `from`, `to`, `do` (`attack`, `wait` or `seize`), `target` (or `null`) |
| `strike` | `attacker`, `defender`, `hit_chance`, `hit_rolls` (two values), `hit`, `crit_chance`, `crit_roll`, `crit`, `damage`, `hp_left` |
| `defeated` | `unit` |
| `seized` | `unit`, `tile` |
| `battle_end` | `turn`, `alliance`, `outcome` (`victory` or `defeat`), `reason` (`seize`, `protect` or `turn_limit`) |

- In `strike`, `attacker` is the unit striking, even on a counter. `damage` is the final amount after a critical, before limiting it to the health left. A miss has `damage` 0, `crit` false and a `null` `crit_roll`.
- `defeated` follows the fatal strike. Nothing follows `battle_end`, not even `phase_end`.

Each output file is an object with three fields:

| Field | Contents |
| --- | --- |
| `rejected` | A list of `{"action": index, "reason": code}`, counting script actions from 0 |
| `result` | `alliance`, `outcome` and `reason`, or `null` if the battle has not ended |
| `log` | The event list |

An illegal action changes nothing and adds no event. Check reasons in this order: `battle_over`, `not_your_unit`, `already_acted`, `cannot_reach`, then `invalid_target` or `cannot_seize`.

Files in `expected/` give the correct log for each script. A second program, written from this document alone, agrees with them. If two prototypes still disagree with an expected log, pause and review the written rule before changing either.

## Worked combat checks (plain terrain unless stated)

| Exchange | Expected |
| --- | --- |
| Captain attacks Lancer | Hit 86, damage 7, crit 2. Counter: hit 72, damage 6, crit 0. No follow-up. |
| Captain attacks Keep Guard | Hit 93, damage 4, crit 3. Counter: hit 69, damage 7. Captain follows up at a lead of exactly 5. |
| Same, Keep Guard in forest | Captain's hit 78, damage 3 |
| Mage attacks Keep Guard at range 2 | Hit 97, damage 9, crit 3. No counter. Rolls 0, 0, 2 deal 27. |
| Lancer attacks Blade | Hit 82, damage 9. Counter: hit 86, damage 4, crit 7. |
| Hit chance 72 | Rolls 71 and 72 hit. Rolls 71 and 73 miss. |

Worked by hand, then confirmed by the checker.

Scripts `R1` to `R8` each cover a rule that is easy to misread, such as terrain on counters, zero damage and rolls that exactly equal the chance.

## Acceptance

| ID | Check |
| --- | --- |
| A1 | Captain selects Seize on the free objective tile and wins. |
| A2 | Captain standing there does not win. With Blade on the objective, the player app's menu has no Seize option. |
| A3 | Captain's death loses immediately. |
| A4 | From a start state on turn 8, play continues, then ending the turn loses. |
| A5 | With every enemy gone, the battle continues until Seize or defeat. |
| A6 | On turn 1 an idle player sees the Lancer move to (1,5) and attack Blade. |
| A7 | Every script matches its file in `expected/`. Same start, actions and seed produce the same event log in repeated runs, in editor preview and play, and across stacks. |
| A8 | Play `FULL_win_from_start` by hand in the player app. Open a forecast and undo a move before each attack. The saved log still matches. |
| E1 | Paint terrain, place and move units, edit a property and move the objective. Undo and redo each. |
| E2 | Make an edit, launch, fight, reset and return. Saving then gives the same pack as saving before launch. |
| E3 | Save, close and reopen with the same meaning. |
| E4 | Every file in `broken-packs/` gives its expected code and location. Those that open show the problem at the place to fix it, can be saved, and block play until fixed. |
| U1 | At 1280 by 800 and at 844 by 390, a tester can read without zooming: unit health and team, reachable tiles, attackable targets, the forecast, hit, miss and damage feedback, the turn, and every menu. Nothing needed is cut off. |
| U2 | Finish a whole battle using touch alone, then again with a controller alone and with a mouse alone. Switch between them during a battle. Record missing hardware as untested. |
| U3 | Run natively on Windows and Linux. Record exceptions. |
| U4 | Produce a browser version of the player app that opens the reference battle and matches the expected logs. Record why if a stack cannot. |
| U5 | Finalists only: install from the iPhone home screen, finish a battle by touch while offline, and keep a save after closing and reopening. Test a gamepad. |
| L1 | Switch to the alternate skin, then the missing-image skin. Looks change, `FULL_win_from_start` still gives the same log, and play continues. |

Shared inputs: one JSON pack, action scripts with starting states, expected logs, and placeholder art with recorded permission. Prototypes may convert internally but must read and write the shared pack.

## Balance check

A simple automatic player tried 1,000 seeds: 427 wins, 505 losses to the Captain falling and 68 to the turn limit. The battle can be won and lost in both ways. This is not a difficulty target.

## Before the freeze

- **Done:** a fresh reader built a simulator from this document alone. Its seven serious findings are fixed above.
- **Done:** the planted bug and maintenance challenge are prepared privately.
- The owner approves this version. After that, changes apply to every prototype and are logged.
