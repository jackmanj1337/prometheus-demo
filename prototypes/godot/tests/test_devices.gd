## Whole battles with each kind of device: A8 and U2.
extends "res://tests/player_case.gd"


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
