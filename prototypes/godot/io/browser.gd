## What the player app does differently in a browser: no command line, no file
## windows, and pixels that may be smaller than the page's. web/shell.html is the
## page around it.
extends RefCounted

# Godot lets go of these when nothing refers to them, and the browser still needs them.
static var _kept := []


static func is_here() -> bool:
	return OS.has_feature("web")


## The page's address instead of a command line: ?seed=329&start=A1_seize_wins.
static func arguments() -> Array[String]:
	var found: Array[String] = []
	var query: String = JavaScriptBridge.eval("location.search.slice(1)")
	for pair in query.split("&", false):
		found.append("--" + pair.uri_decode())
	return found


## Hand the player a file, as a download.
static func offer(name: String, text: String) -> void:
	JavaScriptBridge.download_buffer(text.to_utf8_buffer(), name, "application/json")


## Let the player pick a JSON file. `done` gets the path of a copy.
static func ask_for_file(done: Callable) -> void:
	var page := JavaScriptBridge.get_interface("document")
	var input: JavaScriptObject = page.createElement("input")
	input.type = "file"
	input.accept = ".json,application/json"
	var read := JavaScriptBridge.create_callback(func(_event: Array) -> void:
		if input.files.length == 0:
			return
		var chosen: JavaScriptObject = input.files[0]
		var path := "/tmp/" + str(chosen.name).validate_filename()
		var loaded := JavaScriptBridge.create_callback(func(text: Array) -> void:
			var file := FileAccess.open(path, FileAccess.WRITE)
			file.store_string(text[0])
			file.close()
			done.call(path))
		_kept.append(loaded)
		chosen.text().then(loaded))
	_kept = [input, read]
	input.onchange = read
	input.click()


## True once every file is on the device.
static func works_offline() -> bool:
	return JavaScriptBridge.eval("window.prometheusOffline === true")


## Leave something for a test that drives the browser.
static func publish(name: String, text: String) -> void:
	JavaScriptBridge.get_interface("window")[name] = text
