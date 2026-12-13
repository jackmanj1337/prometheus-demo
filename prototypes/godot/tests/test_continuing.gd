## Closing the player app and continuing the battle later.
extends "res://tests/player_case.gd"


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
