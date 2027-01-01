extends SceneTree
## The button that closes the menu must not also swing a sword. godot --headless --path game -s tests/menu.gd
func _init() -> void: _run.call_deferred()

func _key(code: Key, down: bool) -> void:
	var e := InputEventKey.new(); e.physical_keycode = code; e.keycode = code; e.pressed = down
	Input.parse_input_event(e)
	for i in 4: await physics_frame; await process_frame

func _run() -> void:
	var bad := 0
	var main: Node = load("res://main.tscn").instantiate()
	main.args = {fresh = "1", seed = "1"}; root.add_child(main)
	await process_frame
	await _key(KEY_F, true); await _key(KEY_F, false)
	var h: Hero = main.w.hero(0)
	if not h: print("could not join"); quit(1); return
	# The same button still works once it has been let go.
	await _key(KEY_F, true)
	if h.state != &"attack": bad += 1; print("attack does nothing at all")
	await _key(KEY_F, false)
	for button: Key in [KEY_F, KEY_SPACE]:
		for i in 60: await physics_frame
		await _key(KEY_ESCAPE, true); await _key(KEY_ESCAPE, false)
		if main.hud.menu < 0: bad += 1; print("menu did not open")
		await _key(button, true)
		if main.hud.menu >= 0: bad += 1; print("menu did not close")
		if h.state != &"normal": bad += 1; print("%s closed the menu and the hero went into: %s" % [OS.get_keycode_string(button), h.state])
		await _key(button, false)
	print("menu: %d problems" % bad); quit(1 if bad else 0)
