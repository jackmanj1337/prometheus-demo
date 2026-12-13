# Glossary

Terms marked * belong to later work. Defining them reserves a name and promises no feature. One word, one meaning: the "avoid" notes matter most.

## Content and sharing

| Term | Meaning |
| --- | --- |
| Pack | One self-contained, editable collection of content and assets. The unit of installing, versioning and sharing. One is active at a time. |
| Campaign * | An ordered or branching set of battles and story inside a pack. A pack may hold several. Avoid using it for a pack. |
| Chapter * | One step in a campaign, usually preparation, a battle and its results. |
| Map | The terrain grid alone. |
| Encounter | Units, factions, objectives and rewards placed on a map. |
| Battle | A map and an encounter, ready to play. Avoid "level" and "scenario". |
| Preset | Supplied rule data an author can use or change. |
| Template * | A starting point copied into new content, with no link back. |
| Asset | Art, audio or a font in a pack, with its source and permission recorded. |
| Skin | A replaceable set of images, colours and, later, fonts, sounds and interface styling. It contains no rules. Legacy documents say "theme". |
| Built-in content | Pieces supplied with the editor. Using one copies it into the pack. |

## Authoring

| Term | Meaning |
| --- | --- |
| Project * | An author's workspace, if one ever needs to hold more than a single working copy. Until then, say working copy. |
| Working copy | The editable version of a pack. It may be invalid. |
| Installed pack | The unchanging version a player runs. Editing it creates a working copy. |
| Pack status | The author's stated intent: Draft, Playtest, Released or Archived. It says nothing about validity. |
| Validation | Checks that report errors, which block play or export, and warnings, which do not. |
| Playtest | Launching a working copy from the editor. Never changes the authored content or a player's saves. |
| Test setup * | An authored starting state for a playtest, such as turn 8 with two units left. Legacy documents call this a "fixture". |
| Undo / Redo | Reverse or reapply an edit in the editor. Never used for play. |
| Recovery snapshot * | An automatic copy protecting a working copy after a crash or risky operation. |
| Export / Import | Write a pack to a file / check a file and install it. |
| Remix | An independent pack with its own ID and recorded ancestry. |
| Ancestry | A remix's original creator, parent ID, parent version and parent fingerprint. |
| Version | An author-chosen label. Two different builds can share one. |
| Fingerprint | A hash that distinguishes pack contents. Not proof of who made them. |

## Battle rules

| Term | Meaning |
| --- | --- |
| Simulation | The graphics-free rules engine shared by the editor and player app. |
| Unit | An individual with identity, stats, inventory and progress. |
| Class * | A unit's role: base values, limits, growth and available skills. |
| Level * | A unit's progression number only. |
| Faction | Units sharing a phase and controller. |
| Controller | Who decides for a faction: a person or the AI. Avoid for hardware, which is a gamepad. |
| Alliance | Factions that are not hostile to each other. Objectives belong to alliances. |
| Phase / Turn | One faction's chance to act / one full round of phases. |
| Activation | One unit's whole go within a phase, including movement and an action. |
| Action | A committed command such as Attack, Seize or Wait. |
| Cancel move | Take back a movement before committing. Not undo or rewind. |
| Forecast | Displayed odds and damage. Never changes the battle. |
| Exchange / Strike | The full fight between two units / one blow within it. |
| Counter / Follow-up | The defender's reply / an extra strike earned by speed. |
| Objective | An authored victory or defeat rule. |
| Seize | A deliberate action by an eligible unit on the objective tile. |
| Protected unit | A unit whose death causes an authored defeat. |
| Rout | An authored objective to defeat all opponents. Never automatic. |
| Seed | The number that makes a battle's dice repeatable. |
| Action log / Event log | What was commanded / what resulted. |
| Replay * | A battle reproduced from its starting state, seed and action log. |

## Extending the rules

| Term | Meaning |
| --- | --- |
| Primitive | A basic behaviour implemented in engine code. |
| Effect | A change the rules apply, built from primitives and described in data. |
| Requirement | A true-or-false test on the current state. Avoid "condition" alone. |
| Trigger * | The moment when the rules check for and run an effect. |
| Skill * | A named ability made from triggers, requirements and effects. |
| Status effect * | A temporary effect on a unit, such as poison. Legacy documents say "condition". |
| Modifier * | A temporary or permanent change to a number. |
| Trait * | A label such as armoured or mounted that rules can refer to. |
| Interaction rule | Pack data describing how two things affect each other. A weapon triangle is one preset. |
| AI profile | A named combination of when a unit acts, what it does and whom it targets. |
| Rule profile * | A named set of campaign rules such as difficulty or permadeath. Always say AI profile or rule profile in full. |
| Registry | The list of known types for one kind of rule, used by validation, editor and simulation. |

## Campaign play *

| Term | Meaning |
| --- | --- |
| Roster / Deployment | All units available to the player / those placed in this battle. |
| Preparation | Choosing deployment and equipment before a battle. |
| Convoy | Shared item storage. |
| Reinforcement | A unit that arrives after the battle starts. |
| Permadeath | A rule where defeated units are lost for the run. |
| Promotion / Reclass | Advance to a stronger class / change to another class. |
| Pair Up | Two units acting as a lead and a partner. |
| Support bond | A relationship between units. Avoid "support" alone, since legacy documents also use it for the paired partner. |

## Saves and synchronization *

| Term | Meaning |
| --- | --- |
| Run | One playthrough of a campaign under one rule profile. |
| Save | A recovery point within a run. |
| Suspend | Leave a battle midway and resume it later. |
| Retry / Rewind | Restart the battle / return to an earlier point within it. |
| Backup | A portable copy of the player's data. |
| Timeline | One line of save history. Offline play on two devices can create two. |
| Conflict | Two timelines that diverged from the same save. The player chooses which to continue and both are kept. |
| Storage provider | A place saves can live: this device, a cloud drive or a homelab service. |
| Sync | Exchange saves between providers when connected. |
| Schema version | The format number of a saved file or pack. Separate from its version. |
| Migration | Converting old data while preserving the original. |

## Project and evaluation

| Term | Meaning |
| --- | --- |
| Author / Player | The people who make / play a battle. One person can be both. |
| Editor / Player app | The two applications. Say "player app" so it is not confused with the person. |
| Reference battle | The battle used identically by every prototype. |
| Baseline / Challenger | The Godot 4 and GDScript prototype / an alternative measured against it. |
| Finalist | A candidate kept for device checks after scoring. |
| Session | One agent run with one goal, ending in a commit and short notes. |
| Intervention | Any human correction or decision that a session needed to continue. |
| Maintenance challenge | The change withheld until all prototypes are finished. |
| Promotion review | The owner's check of demo material before it enters the main project. Unrelated to unit promotion. |
| Acceptance | The owner confirms recorded evidence. Separate from implemented and tested. |
| Portfolio demo | A browser-playable example that needs no download. Desirable, not required. |
