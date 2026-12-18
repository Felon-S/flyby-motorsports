extends SceneTree
## Asks Godot's headless editor to (re)import changed res:// assets.
## Run through godot_run_headless (unconfined subprocess, safe user:// writes):
##   godot --headless --path <project> --script res://tools/trellis/trigger_import.gd
## The import itself runs as a detached child process; poll `.godot/imported` mtimes.

func _initialize() -> void:
	var project := ProjectSettings.globalize_path("res://")
	var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--path", project, "--import"])
	print("IMPORT_PID ", pid, " project=", project)
	quit()
