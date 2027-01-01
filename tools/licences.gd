extends SceneTree
## Writes the licences of Godot and everything inside it, which have to go out with each build.
## Usage: godot --headless --path . -s tools/licences.gd -- FOLDER

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("ERROR: which folder?")
		quit(1)
		return
	var ok := _write(args[0].path_join("Godot-LICENSE.txt"),
		"Detection is made with Godot Engine (https://godotengine.org), under this licence:\n\n" + Engine.get_license_text())
	var out := "Godot Engine contains the work of others. What it is, whose it is and under which licence:\n"
	for part: Dictionary in Engine.get_copyright_info():
		out += "\n" + str(part.name) + "\n"
		for piece: Dictionary in part.parts:
			for who: String in piece.copyright:
				out += "    Copyright " + who + "\n"
			out += "    Licence: " + str(piece.license) + "\n"
	out += "\n\nThe licences in full\n"
	var texts := Engine.get_license_info()
	for title: String in texts:
		out += "\n" + "-".repeat(70) + "\n" + title + "\n\n" + str(texts[title]) + "\n"
	ok = _write(args[0].path_join("Godot-third-party.txt"), out) and ok
	quit(0 if ok else 1)

func _write(path: String, text: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		printerr("ERROR: cannot write " + path)
		return false
	file.store_string(text)
	return true
