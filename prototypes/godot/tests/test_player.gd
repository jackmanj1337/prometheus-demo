## Plays battles in the real player app, with events from each kind of device.
extends "res://tests/test_case.gd"

const BattleScreen := preload("res://battle/battle_screen.gd")
const Choice := preload("res://battle/choice.gd")
const Hands := preload("res://tests/hands.gd")
const Playback := preload("res://battle/playback.gd")
const Player := preload("res://player/player.gd")
const Suspended := preload("res://player/suspended.gd")

const SIZES: Array[Vector2i] = [Vector2i(1280, 800), Vector2i(844, 390)]
const UPRIGHT := Vector2i(390, 844)
const MISSING_IMAGE := 2

var player: Player
var screen: BattleScreen
var hands: Hands
var tree: SceneTree = Engine.get_main_loop()
var _temporary := DirAccess.create_temp("prometheus")
var folder := _temporary.get_current_dir()
var _keeping := DirAccess.create_temp("prometheus")


# Before anything else, or a test could remove a battle that a person was playing.
func _init() -> void:
	Suspended.path = _keeping.get_current_dir().path_join("suspended.json")


## Open a new player app, with its battles shown at once.
func start(size := SIZES[0]) -> void:
	tidy()
	await open_app(size)


func open_app(size := SIZES[0]) -> void:
	tree.root.size = size
	player = (load("res://player/player.tscn") as PackedScene).instantiate()
	tree.root.add_child(player)
	screen = player.get_node("%Battle")
	screen.logs_folder = folder
	screen.speed = "Instant"
	hands = Hands.new(screen, self)
	hands.place = player
	await hands.settle()


func tidy() -> void:
	close_app()
	Suspended.forget()
	hands = null  # It refers back to this test, which would keep both alive.
	tree.root.size = SIZES[0]


## As if the program had been closed. What it wrote stays.
func close_app() -> void:
	if player:
		player.free()
	player = null


func node(name: String) -> Node:
	return player.get_node("%" + name)


## A part of the battle screen.
func part(name: String) -> Node:
	return screen.get_node("%" + name)


func battle() -> Battle:
	return screen.recorder.battle


func script_called(id: String) -> Dictionary:
	return read_kit("action-scripts.json").filter(func(s: Dictionary) -> bool: return s.id == id)[0]


## Pick a script's starting state on the first screen, and play.
func begin(id: String) -> void:
	for i: int in node("StartPicker").item_count:
		if node("StartPicker").get_item_text(i) == id.replace("_", " "):
			node("StartPicker").select(i)
			node("StartPicker").item_selected.emit(i)
	node("SeedPicker").text = str(script_called(id).seed)
	await hands.press("Play")


## The one log in the folder, which is then removed.
func saved_log() -> Variant:
	var files := DirAccess.get_files_at(folder)
	check(files.size(), 1, "logs saved")
	var value: Variant = JsonText.read_file(folder.path_join(files[0])).value
	DirAccess.remove_absolute(folder.path_join(files[0]))
	return value


## What every usable button says.
func titles() -> Array:
	var buttons := player.find_children("*", "Button", true, false)
	return buttons.filter(func(b: Button) -> bool: return b.is_visible_in_tree() and not b.disabled).map(func(b: Button) -> String: return b.text)


# --- A8 and U2 ---

func win_from_start() -> void:
	hands.hesitates = true
	for digit: String in ["Clear", "3", "2", "9", "Play"]:
		await hands.press(digit)
	await hands.play(script_called("FULL_win_from_start"))
	check(part("Message").text, "Victory for allies. The objective was seized.", "ending")
	await hands.press("Save log")
	check(saved_log(), read_kit("expected/FULL_win_from_start.json"), "log")


func test_win_by_mouse() -> void:
	for size in SIZES:
		await start(size)
		await win_from_start()


func test_win_by_touch() -> void:
	for size in SIZES:
		await start(size)
		hands.device = "touch"
		await win_from_start()


func test_win_by_controller() -> void:
	for size in SIZES:
		await start(size)
		hands.device = "controller"
		await win_from_start()


func test_win_by_keyboard() -> void:
	await start()
	hands.device = "keyboard"
	await win_from_start()


func test_win_while_changing_device_at_every_step() -> void:
	await start(SIZES[1])
	hands.keeps_switching = true
	await win_from_start()


func test_hints_follow_the_device() -> void:
	await start()
	await hands.press("Play")
	for device: String in Hands.DEVICES:
		hands.device = device
		await hands.choose(Vector2i(3, 6))
		check(part("Hint").text, BattleScreen.Controls.HINTS[device], device)


# --- A1 to A7 ---

## Two scripts test refusals. The app offers no way to make those moves.
func test_every_legal_script_by_hand() -> void:
	for script: Dictionary in read_kit("action-scripts.json"):
		if script.id in ["A2_ineligible_rejected", "R8_rejections"]:
			continue
		await start()
		await begin(script.id)
		await hands.play(script)
		screen.save_log(folder.path_join(script.id))
		check(saved_log(), read_kit("expected/%s.json" % script.id), script.id)


func test_only_the_captain_is_offered_seize() -> void:
	await start()
	await begin("A1_seize_wins")
	await hands.choose(Vector2i(5, 1))
	await hands.choose(Vector2i(5, 0))
	check(titles(), ["Wait here", "Cancel move", "End turn", "Menu"], "captain elsewhere")
	await hands.choose(Vector2i(6, 1))
	check(titles(), ["Seize", "Wait here", "Cancel move", "End turn", "Menu"], "captain on the objective")
	await start()
	await begin("A2_ineligible_rejected")
	await hands.choose(Vector2i(5, 1))
	await hands.choose(Vector2i(6, 1))
	check(titles(), ["Wait here", "Cancel move", "End turn", "Menu"], "blade on the objective")


func test_turn_eight_can_be_played_and_then_lost() -> void:
	await start()
	await begin("A4_turn_limit")
	check(part("Turn").text, "Turn 8 of 8", "turn")
	await hands.act(wait("captain", 0, 5))
	check(battle().result, null, "still going")
	await hands.act(end_phase())
	check(part("Message").text, "Defeat for allies. The turn limit passed.", "ending")


func test_the_battle_continues_without_enemies() -> void:
	await start()
	await begin("A5_no_automatic_rout")
	await hands.play(script_called("A5_no_automatic_rout"))
	check(battle().unit_by_id("lancer"), null, "no enemy is left")
	check(battle().result, null, "still going")
	await hands.act(wait("blade", 1, 5))
	check(battle().unit_by_id("blade").tile, Vector2i(1, 5), "and can be played")


## At normal speed, an idle player sees the Lancer walk, stop and strike.
func test_the_enemy_phase_can_be_followed() -> void:
	await start()
	await hands.press("Play")
	screen.speed = "Normal"
	await hands.act(end_phase())
	var told: Array[String] = []
	var walked := {}
	var seconds := 0.0
	while screen.is_watching() and seconds < 60:
		check(titles(), [], "nothing to press while watching")
		if told.is_empty() or told[-1] != part("Message").text:
			told.append(part("Message").text)
		if screen.playback.event.get("event") == "action" and screen.playback.event.unit == "lancer":
			walked[screen.playback.position_of("lancer")] = true
		screen._process(0.05)
		seconds += 0.05
	check(told.slice(0, 2), ["Turn 1, enemy phase", "Lancer moves and attacks Blade."] as Array[String], "told in order")
	check("Lancer" in told[2] and "Blade" in told[2], true, "then the strike")
	check(walked.size() > 5, true, "it walked rather than jumped")
	check(seconds > 4, true, "slowly enough to read")
	check(screen.playback.shown.lancer.tile, Vector2i(1, 5), "where it stopped")
	check(part("Turn").text, "Turn 2 of 8", "then it is turn 2")


func test_hurrying_skips_only_the_event_showing() -> void:
	await start()
	await hands.press("Play")
	screen.speed = "Slow"
	await hands.press("End turn")
	await hands.press("End turn now")
	for device: String in ["mouse", "touch", "controller", "keyboard"]:
		hands.device = device
		var before: Dictionary = screen.playback.event
		if device in ["mouse", "touch"]:
			hands.point(Vector2(300, 300), true)
			hands.point(Vector2(300, 300), false)
			await hands.settle()
		else:
			await hands.key(Hands.ACCEPT)
		check(is_same(screen.playback.event, before), false, device + " moves on")
		check(screen.is_watching(), true, "with more to see")
	for i in 50:
		if screen.is_watching():
			await hands.key(Hands.ACCEPT)
	check(screen.is_watching(), false, "until it has caught up")
	check(screen.choice.unit, null, "and nothing was chosen by accident")


# --- Menus ---

## For every unit and tile, the panel offers exactly what the rules accept.
func test_menus_offer_exactly_the_legal_actions() -> void:
	for id: String in ["A1_seize_wins", "A2_ineligible_rejected", "C1_follow_up", "R7_enemy_attacks_nearest", "R8_rejections"]:
		await start()
		await begin(id)
		var now := battle()
		var menus := 0
		for unit in now.units:
			for y in now.board.size.y:
				for x in now.board.size.x:
					var legal := []
					for target in now.units:
						if now.problem_with(attack(unit.id, x, y, target.id)).is_empty():
							legal.append("Attack %s…" % target.data.name)
					if now.problem_with(seize(unit.id, x, y)).is_empty():
						legal.append("Seize")
					if now.problem_with(wait(unit.id, x, y)).is_empty():
						legal.append_array(["Wait here", "Cancel move"])
					screen.choice.clear()
					part("Board").chosen.emit(unit.tile)
					if screen.choice.stage() == Choice.Stage.TILE:
						part("Board").chosen.emit(Vector2i(x, y))
					var offered := (part("Targets").get_children() + part("Actions").get_children()).map(func(b: Button) -> String: return b.text)
					menus += 1 if offered else 0
					check(offered, legal, "%s: %s at %d,%d" % [id, unit.id, x, y])
		check(menus > 20, true, "%s opened %d menus" % [id, menus])


func test_marks_and_forecast() -> void:
	await start()
	await hands.press("Play")
	await hands.choose(Vector2i(1, 6))
	var blade := battle().unit_by_id("blade")
	var tiles: Array = part("Board").tints.keys().filter(func(tile: Vector2i) -> bool: return part("Board").tints[tile] == BattleScreen.REACHABLE)
	var expected := battle().reachable(blade).keys()
	tiles.sort()
	expected.sort()
	check(tiles, expected, "reachable")
	check(part("Board").targets, [Vector2i(4, 4)] as Array[Vector2i], "could attack")
	await hands.choose(Vector2i(4, 4))
	check(screen.choice.unit, blade, "an enemy it must first walk to does not lose the choice")
	await hands.choose(Vector2i(1, 5))
	check(part("Board").targets.is_empty(), true, "nobody in range from there")
	await hands.choose(Vector2i(3, 4))
	await hands.choose(Vector2i(4, 4))
	check(part("Forecast").visible, true, "choosing a marked enemy opens its forecast")
	var shown: Array = part("Numbers").get_children().map(func(label: Label) -> String: return label.text)
	check(shown, ["", "Blade", "Lancer", "Health", "20 of 20", "18 of 18", "Damage", "4", "9", "Hit", "86%", "82%", "Critical", "7%", "0%"], "forecast")


func test_a_forecast_shows_follow_ups_and_missing_counters() -> void:
	await start()
	await begin("C1_follow_up")
	await hands.choose(Vector2i(6, 2))
	await hands.choose(Vector2i(6, 2))
	await hands.press("Attack Keep Guard…")
	check(part("Numbers").get_child(7).text, "4 × 2", "strikes twice")
	check(part("Order").text, "Order: Captain, Keep Guard, Captain.", "order")
	await start()
	await begin("C2_critical")
	await hands.choose(Vector2i(6, 3))
	await hands.choose(Vector2i(6, 3))
	await hands.press("Attack Keep Guard…")
	check(part("Order").text.ends_with("Keep Guard cannot strike back."), true, "no counter")


func test_going_back_one_step_at_a_time() -> void:
	for device: String in ["mouse", "controller", "keyboard"]:
		await start()
		hands.device = device
		await hands.press("Play")
		await hands.choose(Vector2i(1, 6))
		await hands.choose(Vector2i(3, 4))
		await hands.press("Attack Lancer…")
		for stage: int in [Choice.Stage.ACTION, Choice.Stage.TILE, Choice.Stage.UNIT, Choice.Stage.UNIT]:
			await hands.back()
			check(int(screen.choice.stage()), stage, device)
		check(battle().events.size(), 2, "nothing was logged")


func test_ending_a_turn_early_is_confirmed() -> void:
	await start()
	await hands.press("Play")
	await hands.press("End turn")
	check(part("Message").text, "Captain, Blade and Mage can still act. End the turn anyway?", "asks")
	await hands.press("Keep playing")
	check(battle().events.size(), 2, "nothing happened")
	for unit: String in ["captain", "blade", "mage"]:
		var tile := battle().unit_by_id(unit).tile
		await hands.act(wait(unit, tile.x, tile.y))
	check(battle().current_faction().id, "player", "the turn does not end by itself")
	await hands.press("End turn")
	check(battle().turn, 2, "no question when everyone has acted")


# --- L1 ---

func test_changing_skin_in_the_middle_of_a_battle() -> void:
	await start()
	node("SeedPicker").text = "329"
	await hands.press("Play")
	var actions: Array = script_called("FULL_win_from_start").actions
	var names: Array[String] = ["Skin: Default", "Skin: Alternate", "Skin: Missing Image"]
	var parts := [actions.slice(0, 6), actions.slice(6, 12), actions.slice(12)]
	for i in 3:
		check(part("Notice").visible, i == MISSING_IMAGE, names[i] + " warning")
		await hands.play({"actions": parts[i]})
		if i < 2:
			await hands.press("Menu")
			await hands.press(names[i])
			check(hands.find(names[i + 1]) != null, true, "now " + names[i + 1])
			await hands.press("Continue")
	check("does_not_exist.png" in part("Notice").text, true, "names the missing image")
	await hands.press("Save log")
	check(saved_log(), read_kit("expected/FULL_win_from_start.json"), "log")


# --- The first screen and the menu ---

func test_refused_and_blocked_packs() -> void:
	await start()
	var expected: Dictionary = read_kit("broken-packs/expected.json")
	for name: String in expected:
		var opens: bool = expected[name].opens_for_editing
		player.open_pack(kit.path_join("reference-battle.json"))
		player.open_pack(kit.path_join("broken-packs/" + name))
		var problem: Dictionary = expected[name].problems[0]
		check("%s at %s" % [problem.code, problem.at] in node("Message").text, true, name + " says why")
		check(player.pack == reference_pack(), not opens, name + " replaces the open pack only if it opens")
		check(node("Play").disabled, opens, name + " blocks play")
		player.play()
		check(screen.visible, not opens, name + " cannot be played another way")
		screen.closed.emit()


func test_bad_seeds_are_refused() -> void:
	await start()
	for bad: String in ["", "1.5", "x", "99999999999999999999"]:
		node("SeedPicker").text = bad
		await hands.press("Play")
		check(screen.visible, false, "refuses \"%s\"" % bad)
	node("SeedPicker").text = "7"
	for title: String in ["Play", "Menu", "Restart…", "Clear"]:
		await hands.press(title)
	var before: Object = screen.recorder
	await hands.press("Start again")
	check(screen.recorder == before, true, "the battle is kept")
	await hands.press("8")
	await hands.press("Start again")
	check(battle().events[0].seed, 8, "new seed")


func test_saving_never_replaces_a_log() -> void:
	await start()
	for title: String in ["Play", "Menu", "Save log", "Save log"]:
		await hands.press(title)
	check(DirAccess.get_files_at(folder).size(), 2, "files")
	check(part("Status").text.ends_with("reference_battle-seed-1-2.json"), true, "says where")


func test_leaving_a_battle_is_confirmed() -> void:
	await start()
	for title: String in ["Play", "Menu", "Leave battle", "Back"]:
		await hands.press(title)
	check(screen.visible, true, "stays")
	await hands.press("Leave battle")
	await hands.press("Leave battle")
	check(node("Setup").visible, true, "leaves")
	await hands.press("Play")
	check(screen.visible, true, "and can play again")


# --- Continuing a battle later ---

## Close the app after every action. The finished log must not show it.
func test_closing_the_app_never_loses_the_battle() -> void:
	await start()
	node("SeedPicker").text = "329"
	await hands.press("Play")
	for entry: Dictionary in script_called("FULL_win_from_start").actions:
		await hands.play({"actions": [entry]})
		if battle().result == null:
			var before: Array = battle().events.duplicate(true)
			close_app()
			await open_app()
			check(screen.visible, false, "the first screen comes first")
			await hands.press("Continue battle")
			check(battle().events, before, "the same events")
			check(screen.story.size() > 0, true, "and its story")
	await hands.press("Save log")
	check(saved_log(), read_kit("expected/FULL_win_from_start.json"), "log")
	close_app()
	await open_app()
	check(node("Continue").visible, false, "a finished battle is not offered")


func test_a_starting_state_is_kept_too() -> void:
	await start()
	await begin("A4_turn_limit")
	close_app()
	await open_app()
	await hands.press("Continue battle")
	check(battle().turn, 8, "turn")
	await hands.press("Menu")
	await hands.press("Leave battle")
	await hands.press("Leave battle")
	check(node("Continue").visible, true, "leaving keeps it")


func test_a_damaged_battle_is_not_offered() -> void:
	await start()
	await hands.press("Play")
	await hands.act(wait("captain", 0, 5))
	var good: Dictionary = JsonText.read_file(Suspended.path).value
	var bad := {
		"cut short": JsonText.write(good).left(200),
		"another version": JsonText.write(good.merged({"format_version": 2}, true)),
		"no seed": JsonText.write(good.merged({"seed": null}, true)),
		"an illegal action": JsonText.write(good.merged({"actions": good.actions + good.actions}, true)),
		"a broken pack": JsonText.write(good.merged({"pack": {"format_version": 1}}, true)),
		"not a pack": JsonText.write(good.merged({"pack": []}, true)),
		"setup": JsonText.write(good.merged({"setup": {"remove": ["nobody"]}}, true)),
	}
	for why: String in bad:
		FileAccess.open(Suspended.path, FileAccess.WRITE).store_string(bad[why])
		close_app()
		await open_app()
		check(node("Continue").visible, false, why)
		check(node("Play").disabled, false, why + " does not stop a new battle")


# --- U1 ---

## In every state, at both sizes and on a phone held upright, everything fits and
## buttons suit a fingertip.
func test_nothing_is_cut_off() -> void:
	for size: Vector2i in SIZES + [UPRIGHT]:
		await start(size)
		check_fit("first screen at %s" % size)
		await hands.press("Play")
		close_app()
		await open_app(size)
		check_fit("first screen with a battle to continue at %s" % size)
		await hands.press("Play")
		screen.use_skin(MISSING_IMAGE)
		screen.refresh()
		await hands.settle()
		check_fit("missing image at %s" % size)
		await hands.choose(Vector2i(1, 6))
		check_fit("tiles at %s" % size)
		await hands.choose(Vector2i(3, 4))
		check_fit("actions at %s" % size)
		await hands.press("Attack Lancer…")
		check_fit("forecast at %s" % size)
		await hands.press("Attack!")
		await hands.press("Menu")
		check_fit("menu at %s" % size)
		for page: String in ["What happened", "Controls", "Restart…", "Leave battle"]:
			await hands.press(page)
			check_fit("%s at %s" % [page, size])
			await hands.press("Back")
		await hands.press("Save log")
		check_fit("saved at %s" % size)
		await hands.press("Continue")
		await hands.press("End turn")
		check_fit("question at %s" % size)
		await hands.press("End turn now")
		check_fit("next turn at %s" % size)


func check_fit(label: String) -> void:
	var window := Rect2(Vector2.ZERO, tree.root.size).grow(0.5)
	for control: Control in player.find_children("*", "Control", true, false):
		if not control.is_visible_in_tree() or not (control is Label or control is Button) or not control.text:
			continue
		var area := control.get_global_rect()
		var what := "%s: \"%s\"" % [label, control.text]
		check(window.encloses(area), true, "%s is inside the window, %s" % [what, area])
		check(control.get_theme_font_size("font_size") >= 15, true, what + " is large enough to read")
		if control is Button:
			check(area.size.y >= 43 and area.size.x >= 43, true, what + " is easy to hit, %s" % area.size)


# --- Playback, routes and the cursor ---

## Playing the events back ends where the simulation is, whatever happened.
func test_playback_catches_up() -> void:
	for id: String in ["FULL_win_from_start", "A3_protected_unit_falls", "R7_enemy_attacks_nearest"]:
		var script := script_called(id)
		var fought := Battle.new(reference_pack(), script.seed, script.get("setup", {}))
		var playback := Playback.new(fought)
		for entry: Dictionary in script.actions:
			var action := entry.duplicate()
			if action.has("to"):
				action.to = Vector2i(action.to[0], action.to[1])
			fought.act(action)
		var seen := []
		playback.began.connect(seen.append)
		while playback.is_playing():
			playback.advance(0.21)
		check(seen, Array(fought.events), id + " showed every event once")
		for unit in fought.units:
			check([playback.shown[unit.id].tile, playback.shown[unit.id].hp], [unit.tile, unit.hp], "%s %s" % [id, unit.id])


func test_routes_go_around_walls_and_enemies() -> void:
	var board := battle_with({"captain": [0, 6]}).board
	var from := Vector2i(2, 2)
	var to := Vector2i(2, 4)
	var route := board.route(from, to)
	check([route[0], route[-1], route.size()], [from, to, 5], "ends and length")
	for i in range(1, route.size()):
		check(Battle.Board.distance(route[i - 1], route[i]), 1, "one step at a time")
		check(board.terrain_at(route[i]).cost != null, true, "not through a wall")
	var blocked := {Vector2i(1, 3): true, Vector2i(0, 3): true}
	check(board.route(from, to, blocked).any(func(tile: Vector2i) -> bool: return blocked.has(tile)), false, "not through an enemy")


func test_one_push_of_the_stick_is_one_step() -> void:
	await start()
	hands.device = "controller"
	await hands.press("Play")
	var board := part("Board")
	board.put_cursor(Vector2i.ZERO)
	for strength: float in [0.6, 0.8, 1.0, 0.9, 0.0]:
		if strength == 0.0:
			check(board.cursor, Vector2i(1, 0), "one step")
			board._process(0.5)
			check(board.cursor, Vector2i(2, 0), "then it repeats")
		var push := InputEventJoypadMotion.new()
		push.axis = JOY_AXIS_LEFT_X
		push.axis_value = strength
		Input.parse_input_event(push)
		await tree.process_frame
	board._process(0.5)
	check(board.cursor, Vector2i(2, 0), "until let go")


func test_shoulder_buttons_visit_units_that_can_act() -> void:
	await start()
	hands.device = "controller"
	await hands.press("Play")
	var visited := []
	for i in 4:
		visited.append(part("Board").cursor)
		await hands.key([JOY_BUTTON_RIGHT_SHOULDER, KEY_TAB])
	check(visited, [Vector2i(0, 6), Vector2i(1, 6), Vector2i(0, 7), Vector2i(0, 6)], "in order")
	hands.device = "keyboard"
	await hands.key([JOY_BUTTON_RIGHT_SHOULDER, KEY_TAB])
	check(part("Board").cursor, Vector2i(0, 7), "Tab does the same")


func test_sliding_off_a_tile_chooses_nothing() -> void:
	await start()
	await hands.press("Play")
	hands.device = "touch"
	var board := part("Board")
	for row: int in [3, 6]:  # Let go over Blade, who must not be chosen.
		hands.point(board.global_position + board.rect_of(Vector2i(1, row)).get_center(), row == 3)
		await hands.settle()
	check(screen.choice.unit, null, "nothing chosen")
