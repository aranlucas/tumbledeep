extends SceneTree
## Grab must choose the thing over the friend. godot --headless --path game -s tests/grab.gd
func _init() -> void:
	var bad := 0; var tried := 0
	var w := World.new(1); w.add_hero(0, &"knight"); w.add_hero(1, &"mage"); w.room.things.clear()
	var a := w.heroes[0]; var b := w.heroes[1]; a.pos = Vector2(11, 7)
	for kind: StringName in [&"pot", &"bomb", &"plant", &"chicken"]:
		w.room.things.clear(); var o := w.add_thing(kind, a.pos)
		for i in 9:
			for j in 24:
				for far: float in [0.7, 0.9, 1.1, 1.25]:
					a.face = 0.0; o.pos = a.pos + Vector2.from_angle(-1.9 + i * 0.475) * far; b.pos = a.pos + Vector2.from_angle(j * TAU / 24) * 0.6
					tried += 1
					if HeroLogic.grab_target(w, a).get("ent") != o: bad += 1
	w.room.things.clear(); b.pos = a.pos + Vector2(0.7, 0)
	if HeroLogic.grab_target(w, a).get("ent") != b: bad += 1; print("cannot lift a friend at all")
	print("grab: %d tried, %d wrong" % [tried, bad]); quit(1 if bad else 0)
