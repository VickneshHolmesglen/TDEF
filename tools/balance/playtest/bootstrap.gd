extends SceneTree

## Start after Godot has bound the project Autoloads.
func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	if not OS.has_environment("TDEF_PLAYTEST_QUEUE") or DisplayServer.get_name() != "headless":
		printerr("Start this runner through playtest.py in a disposable project.")
		quit(2)
		return
	var driver: GDScript = load("res://tools/balance/playtest/driver.gd") as GDScript
	if driver == null or not driver.can_instantiate():
		quit(2)
		return
	root.add_child(driver.new())
