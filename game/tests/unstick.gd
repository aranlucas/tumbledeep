extends SceneTree
## Drops a hero into every pillar of every arena and checks they can always walk away. godot --headless --path game -s tests/unstick.gd
func _init() -> void:
	var bad := 0; var tried := 0
	for tpl: Dictionary in Rooms.FIGHTS + Rooms.PUZZLES + [Rooms.SPECIAL.slimeking, Rooms.SPECIAL.morel, Rooms.SPECIAL.hermit, Rooms.SPECIAL.countess, Rooms.SPECIAL.titan]:
		var w := World.new(1); w.add_hero(0, &"knight"); w.start_run(); var rm := w.build_room(0, Vector2i.ZERO, &"fight", tpl); w.rooms[0] = rm; w.room = rm
		for j in range(1, World.H - 1):
			for i in range(1, World.W - 1):
				if not World.solid(rm.grid[j * World.W + i]): continue
				var h := w.heroes[0]; h.pos = Vector2(i + 0.5, j + 0.5); w.move(h, Vector2.ZERO); tried += 1
				if w._bad(h.pos, minf(h.r, 0.42), false) or w.pit(w.tile(h.pos)): bad += 1; print("stuck in ", tpl.id, " at ", i, ",", j, " -> ", h.pos)
	print("unstick: %d walls tried, %d stuck" % [tried, bad]); quit(1 if bad else 0)
