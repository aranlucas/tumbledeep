extends Node
## Glue: seats players, runs the 60 Hz simulation, saves progress. Command-line options are for playtesting, e.g.
##   godot --path game -- bots=4 floor=1 room=boss shots=/tmp/shots every=0.5 secs=30
const SAVE := "user://save.json"
var w: World
var view: GameView
var hud := HUD.new()
var pads := Pads.new()
var sound := Sound.new()
var bots := {}
var inputs: Array[HeroInput] = []
var args := {}
var _held := {}
var _slow := 0.0
var _saved := 0.0
var _shot_t := 0.0
var _shot_n := 0
var _key_t := 0.0
var _keys_down := {}

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	for s in OS.get_cmdline_user_args(): var kv := s.split("="); args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	for i in 4: inputs.append(HeroInput.new())
	w = World.new(int(args.seed) if args.has("seed") else int(Time.get_unix_time_from_system()), _load())
	add_child(sound)
	view = GameView.new(w, pads, sound); add_child(view)
	var post := CanvasLayer.new(); post.layer = 0; add_child(post)
	var screen := ColorRect.new(); screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pm := ShaderMaterial.new(); pm.shader = preload("res://pixel/quantise.gdshader"); pm.set_shader_parameter("table", preload("res://pixel/table.png")); screen.material = pm; post.add_child(screen)
	var layer := CanvasLayer.new(); layer.layer = 1; add_child(layer)
	view.hud = hud; hud.w = w; hud.pads = pads; hud.view = view; layer.add_child(hud)
	_test_setup()

func _load() -> Dictionary:
	var fresh := GameData.new_meta()
	if args.has("bots") or args.has("fresh") or not FileAccess.file_exists(SAVE):
		if args.has("gems"): fresh.gems = int(args.gems)
		if args.has("levels"): for k: String in fresh.levels: fresh.levels[k] = int(args.levels)
		if args.has("trouble"): fresh.trouble = int(args.trouble); fresh.peak = fresh.trouble
		return fresh
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	if d is Dictionary:
		for k: String in fresh: if d.has(k) and typeof(d[k]) in [TYPE_FLOAT, TYPE_INT] and typeof(fresh[k]) == TYPE_INT: fresh[k] = int(d[k])
		for k: String in fresh.levels: fresh.levels[k] = clampi(int(d.get("levels", {}).get(k, 0)), 0, 3)
		for k: String in d.get("plots", {}): fresh.plots[k] = int(d.plots[k])
	return fresh

func _save() -> void:
	if args.has("bots") or args.has("fresh"): return
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(w.meta))

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and w: _save()

func _free_slot() -> int:
	for s in 4: if not w.hero(s): return s
	return -1

func join(device: int) -> void:
	var s := _free_slot()
	if s < 0:
		# A person always outranks a CPU buddy.
		for b: int in bots: s = b
		if s < 0: return
		remove_bot(s)
	pads.seats[s] = device
	w.add_hero(s, GameData.HERO_ORDER[s % 3])
	inputs[s] = Pads.read(device); w.hero(s).inp.copy_from(inputs[s])
	hud.title = false

func add_bot(skill := 0.55) -> void:
	var s := _free_slot()
	if s < 0: return
	w.add_hero(s, [&"knight", &"ranger", &"mage", &"reaper" if w.level(&"tailor") else &"bard" if w.level(&"tavern") else &"knight"][s], true); bots[s] = Bot.new(s, skill)

func remove_bot(s: int) -> void: bots.erase(s); w.remove_hero(s)

func _pressed(device: int) -> Dictionary:
	var now := {}
	var i := Pads.read(device)
	for b: StringName in [&"attack", &"grab", &"dodge"]: now[b] = i.get(b)
	now.up = i.move.y < -0.6; now.down = i.move.y > 0.6
	now.start = Input.is_joy_button_pressed(device, JOY_BUTTON_START) if device >= 0 else (Input.is_physical_key_pressed(KEY_ESCAPE) and device == Pads.LEFT_KEYS)
	var was: Dictionary = _held.get(device, {}); var edge := {}
	for k: Variant in now: edge[k] = now[k] and not was.get(k, true)
	_held[device] = now
	return edge

func _process(dt: float) -> void:
	for d in pads.devices():
		var e := _pressed(d)
		if hud.menu >= 0:
			_menu_input(d, e)
			if hud.menu < 0: _settle()
			continue
		if e.start and not hud.title: _open_menu(); continue
		if e.attack and pads.slot_of(d) < 0 and w.trans.is_empty() and w.scene != &"over" and w.scene != &"victory": join(d)
	_tests(dt)
	_saved += dt
	if _saved > 10.0: _saved = 0.0; _save()

func _open_menu(at := 0) -> void:
	hud.menu_items = ["Resume", "Add a CPU buddy", "Remove a CPU buddy", "Leave the game (this player)", "Back to the village", "Music: %s" % _vol("Music"), "Sound: %s" % _vol("Sfx"), "Full screen", "Save and quit"]
	hud.menu = at

func _vol(bus: String) -> String:
	var i := AudioServer.get_bus_index(bus)
	return "off" if AudioServer.is_bus_mute(i) else "%d%%" % roundi(db_to_linear(AudioServer.get_bus_volume_db(i)) * 100)

func _cycle(bus: String) -> void:
	var i := AudioServer.get_bus_index(bus); var v := db_to_linear(AudioServer.get_bus_volume_db(i))
	if AudioServer.is_bus_mute(i): AudioServer.set_bus_mute(i, false); AudioServer.set_bus_volume_db(i, 0.0)
	elif v < 0.4: AudioServer.set_bus_mute(i, true)
	else: AudioServer.set_bus_volume_db(i, linear_to_db(v - 0.35))

## Whatever closed the menu is still held down. It must not count as a fresh press for the heroes.
func _settle() -> void:
	for s: int in pads.seats: w.hero(s).inp.copy_from(Pads.read(pads.seats[s])); w.hero(s).prev.copy_from(w.hero(s).inp)

func _menu_input(d: int, e: Dictionary) -> void:
	var n := hud.menu_items.size()
	if e.up: hud.menu = (hud.menu + n - 1) % n; sound.play(&"lift")
	if e.down: hud.menu = (hud.menu + 1) % n; sound.play(&"lift")
	if e.start or e.dodge: hud.menu = -1; return
	if not (e.attack or e.grab): return
	var at := hud.menu; hud.menu = -1; sound.play(&"latch")
	match at:
		1: add_bot(); _open_menu(1)
		2:
			if not bots.is_empty(): remove_bot(bots.keys().back())
			_open_menu(2)
		3:
			var s := pads.slot_of(d)
			if s >= 0: w.remove_hero(s); pads.seats.erase(s)
			if pads.seats.is_empty():
				for b: int in bots.keys(): remove_bot(b)
				w.enter_town(); hud.title = true
		4: if w.scene == &"dungeon": w.trans = {t = 0.0, dur = 0.9, dir = &"", to = 0, done = false, scene = &"town"}
		5: _cycle("Music"); _open_menu(5)
		6: _cycle("Sfx"); _open_menu(6)
		7: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)
		8: _save(); get_tree().quit()

func _physics_process(dt: float) -> void:
	if hud.title: sound.music("town")
	if hud.menu >= 0 or hud.title: return
	# A breath of slow motion when a boss falls.
	if _slow > 0.0:
		_slow -= dt
		if Engine.get_physics_frames() % 3: return
	for s: int in pads.seats: inputs[s] = Pads.read(pads.seats[s])
	for s: int in bots: inputs[s] = bots[s].think(w, World.TICK)
	var from := w.events.size()
	w.step(inputs)
	for e: Dictionary in w.events.slice(from): _notice(e)
	sound.music("town" if w.scene == &"town" else "boss" if w.room.type == &"boss" and not w.room.cleared else GameData.FLOORS[w.floor_n].song)

func _notice(e: Dictionary) -> void:
	match e.type:
		&"floor": hud.unlocked = 0; hud.banner("Floor %d" % (e.n + 1), e.s + ("  -  Trouble %d" % w.trouble() if w.trouble() else ""))
		&"boss": hud.banner(e.s, "", Color("ff6a6a"))
		&"clear": 
			if w.room.type != &"boss": hud.notice("Room clear!", Color("a8f59a"))
			else: hud.banner("Victory!", "Take one relic each" if not w.last_floor() else "", Color("a8f59a"))
		&"bossdead": _slow = 1.1; if w.last_floor(): sound.play(&"win")
		&"built": _save(); hud.banner(GameData.BUILDINGS[e.s].name + (" is open!" if e.n == 1 else " grew!"), GameData.BUILDINGS[e.s].perks[e.n - 1])
		&"over", &"scene": _save()
		&"enter": if e.first and w.room.type == &"puzzle": hud.notice({&"plates": "Light every plate at once", &"island": "Get someone to the chest", &"vault": "Something needs exploding", &"gongs": "Ring every gong", &"coop": "Throw every chicken home", &"drydock": "Line barrels up, let the waves take them", &"sender": "Ring every gong, the mirrors lead in"}[w.room.tpl], Color("a9d4ff"))
		&"peak": hud.unlocked = e.n
		&"wave": hud.notice("Here come more!", Color("ffb06a"))
		&"key": hud.notice("Got the key! Find the boss door")

# --- playtesting ---------------------------------------------------------------------------------------------------
func _test_setup() -> void:
	if not args.has("bots"): return
	hud.title = false
	for i in int(args.bots): add_bot(float(args.get("skill", "0.6")))
	if args.has("kinds"): var ks: PackedStringArray = args.kinds.split(","); for i in ks.size(): w.heroes[i].kind = StringName(ks[i])
	if args.has("floor") or args.has("room"):
		w.start_run(); w.floor_n = int(args.get("floor", "0"))
		for d in GameData.PATHS.size(): if GameData.PATHS[d].has(w.floor_n): w.depth = d
		w.start_floor()
		if args.has("room"):
			for f: Dictionary in Rooms.FIGHTS + Rooms.PUZZLES:
				if String(f.id) == args.room: var rm := w.build_room(0, Vector2i.ZERO, &"puzzle" if f in Rooms.PUZZLES else &"fight", f); rm.waves = 2; rm.doors = w.rooms[0].doors; w.rooms[0] = rm; w.enter_room(rm, &"n")
			for r in w.rooms: if String(r.type) == args.room: w.enter_room(r, &"n")

func _tests(dt: float) -> void:
	# keys=F@0.5-0.7,D@1-2 holds real keyboard keys, to test seating, menus and hands-on play.
	if args.has("keys"):
		_key_t += dt
		for k: String in String(args.keys).split(","):
			var span := k.get_slice("@", 1); var down: bool = _key_t >= float(span.get_slice("-", 0)) and _key_t < float(span.get_slice("-", 1))
			if _keys_down.get(k, false) == down: continue
			_keys_down[k] = down
			var e := InputEventKey.new(); e.physical_keycode = OS.find_keycode_from_string(k.get_slice("@", 0)); e.keycode = e.physical_keycode; e.pressed = down; Input.parse_input_event(e)
	if args.has("end") and _key_t < 1e6:
		# end=victory or end=over jumps to an end screen with made-up numbers.
		_key_t += dt
		if _key_t > 1.5:
			_key_t = 1e6; w.run_gems = 214; w.run_time = 487.0
			for h in w.heroes: h.stats.merge({kills = 11 + h.slot * 4, deaths = 3 - h.slot, revives = h.slot, friends = [9, 2, 0, 4][h.slot], bowled = [6, 14, 3, 5][h.slot], combos = [1, 2, 12, 3][h.slot]}, true)
			w.scene = StringName(args.end); w.scene_t = 0.0
	if not args.has("shots"): return
	_shot_t += dt
	if _shot_t >= float(args.get("every", "1")) * (_shot_n + 1):
		_shot_n += 1; DirAccess.make_dir_recursive_absolute(args.shots)
		var shot := get_viewport().get_texture().get_image(); shot.resize(shot.get_width() * 3, shot.get_height() * 3, Image.INTERPOLATE_NEAREST); shot.save_png("%s/%03d.png" % [args.shots, _shot_n])
	if _shot_t > float(args.get("secs", "10")): print("fps ", Engine.get_frames_per_second()); get_tree().quit()
