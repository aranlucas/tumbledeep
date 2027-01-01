extends SceneTree
## People joining and leaving while relics are being chosen must never block the stairs. godot --headless --path game -s tests/relics.gd
var bad := 0
func _init() -> void:
	for fl in 2:
		for c: Array in [[2, 4, 0], [2, 4, 2], [2, 4, 3], [4, 2, 0], [4, 2, 2], [4, 1, 1], [1, 4, 1], [1, 2, 0], [3, 3, 1]]: _try(fl, c[0], c[1], c[2])
	print("relics: %d problems" % bad); quit(1 if bad else 0)

func _take(w: World, h: Hero) -> void:
	var free := w.room.things.filter(func(o: Thing) -> bool: return o.kind == &"pedestal" and not o.on)
	if free.is_empty(): bad += 1; print("no relic for P", h.slot + 1); return
	HeroLogic._use(w, h, free[0])

func _try(fl: int, from: int, to: int, before: int) -> void:
	var w := World.new(5 + fl)
	for i in from: w.add_hero(i, &"knight")
	w.start_run(); w.floor_n = fl; w.depth = fl; w.start_floor()
	for r in w.rooms: if r.type == &"boss": w.enter_room(r, &"n")
	w.foes.clear(); w.room.cleared = true; w._clear_room()
	for i in mini(before, from): _take(w, w.heroes[i])
	for i in range(from, to): w.add_hero(i, &"mage", true)
	for i in range(to, from): w.remove_hero(i)
	for h in w.heroes: if h.stats.get("relic_floor", -1) != fl: _take(w, h)
	var inputs: Array[HeroInput] = []
	for i in 4: inputs.append(HeroInput.new())
	for tick in 900:
		if w.floor_n != fl: return
		for h in w.heroes: if w.trans.is_empty(): h.pos = w.room.things.filter(func(o: Thing) -> bool: return o.kind == &"stairs")[0].pos + Vector2(0.3 * h.slot - 0.4, 0)
		w.step(inputs); w.events.clear()
	bad += 1; print("blocked: floor %d, %d to %d players, %d chosen first" % [fl + 1, from, to, before])
