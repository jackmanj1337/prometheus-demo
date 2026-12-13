## Where the frozen shared files are. Everything that reads them asks here.
extends RefCounted


## In the repository, the folder itself. An exported program carries a copy,
## which build.py puts inside it.
static func folder() -> String:
	if OS.has_feature("template"):
		return "res://milestone-0"
	return ProjectSettings.globalize_path("res://").path_join("../../milestone-0").simplify_path()


## The supplied skins, with the default first.
static func skins() -> Array[String]:
	var art := folder().path_join("art")
	var paths: Array[String] = []
	for file: String in DirAccess.get_files_at(art):
		if file.begins_with("skin-") and file.ends_with(".json"):
			# The list is alphabetical, but the default belongs first.
			paths.insert(0 if file == "skin-default.json" else paths.size(), art.path_join(file))
	return paths


## "skin-missing-image.json" reads better as "Missing Image".
static func skin_name(path: String) -> String:
	return path.get_file().trim_suffix(".json").trim_prefix("skin-").capitalize()
