extends GdUnitTestSessionHook

## Gives every test suite the same map, audio buses and new-game progress, whatever ran
## before it. Autoloads live as long as the test run: suites leave one-cell maps in GGrid
## and loot in GInventory, and the audio suites delete the real buses, so a later suite
## failed or passed depending on its neighbours.
## Registered in project.godot (gdunit4/hooks/session_hooks), so the runner script, the
## editor and CI all use it.


func _init() -> void:
	super("CleanSharedState", "Resets the map, audio buses and saved systems before every test suite.")


func startup(session: GdUnitTestSession) -> GdUnitResult:
	session.test_event.connect(_on_test_event)
	return GdUnitResult.success()


func shutdown(session: GdUnitTestSession) -> GdUnitResult:
	session.test_event.disconnect(_on_test_event)
	return GdUnitResult.success()


## Fires before the suite's own before().
func _on_test_event(event: GdUnitEvent) -> void:
	if event.type() != GdUnitEvent.TESTSUITE_BEFORE:
		return
	# Looked up by path: hooks load before the autoload names exist.
	var root: Window = (Engine.get_main_loop() as SceneTree).root
	root.get_node(^"GGrid").initialize(GridConfig.new())
	root.get_node(^"GAudioSystem")._configure_buses()
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(&"Ambient"), 0.0)
	for autoload: Node in root.get_children():
		if autoload.has_method(&"reset_to_defaults"):
			autoload.call(&"reset_to_defaults")
