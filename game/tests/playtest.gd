extends SceneTree
## Headless playtests. godot --headless --path game -s tests/playtest.gd -- players=2 runs=8 skill=0.6 upgrades=0 team=1 seed=1
func _init() -> void:
	var a := {players = "2", runs = "8", skill = "0.6", upgrades = "0", team = "1", seed = "1", stuck = "100", kinds = "", trouble = "0", fork = ""}
	for s in OS.get_cmdline_user_args(): var kv := s.split("="); a[kv[0]] = kv[1]
	var n := int(a.players); var runs := int(a.runs)
	var tot := {win = 0, stuck = 0, time = 0.0, gems = 0, deaths = 0, revives = 0, friends = 0, bowled = 0, combos = 0}
	var floors := [0, 0, 0, 0, 0]; var fight: Array[float] = []; var boss := [[], [], [], [], [], [], []]; var downs := {}; var notes: Array[String] = []; var puzzle: Array[float] = []
	for r in runs:
		var meta := GameData.new_meta()
		for k: String in meta.levels: meta.levels[k] = int(a.upgrades)
		meta.trouble = int(a.trouble)
		var w := World.new(int(a.seed) * 1000 + n * 100 + r, meta)
		var bots: Array[Bot] = []
		var inputs: Array[HeroInput] = []
		for i in 4: inputs.append(HeroInput.new())
		var kinds: Array = a.kinds.split(",") if a.kinds else GameData.HERO_ORDER
		for i in n: w.add_hero(i, StringName(kinds[(i + r) % kinds.size()]), true); bots.append(Bot.new(i, float(a.skill), a.team == "1"))
		var enter := 0.0; var last := 0.0; var rm := w.room; var end := ""
		for tick in 60 * 60 * 30:
			for b in bots: inputs[b.slot] = b.think(w, World.TICK)
			var cur := w.room; var was := cur.cleared
			if a.fork: w.fork_pick = int(a.fork)
			w.step(inputs)
			for e in w.events: if e.type == &"down": var k := "%d:%s" % [w.floor_n + 1, w.room.tpl]; downs[k] = downs.get(k, 0) + 1
			w.events.clear()
			if w.room != rm: rm = w.room; enter = w.time; last = w.time
			elif cur.cleared and not was:
				last = w.time
				if cur.type == &"fight": fight.append(w.time - enter)
				if cur.type == &"puzzle": puzzle.append(w.time - enter)
				if cur.type == &"boss": boss[w.floor_n].append(w.time - enter)
			if w.scene == &"over": end = "over"; break
			if w.scene == &"victory": end = "win"; break
			if w.scene == &"dungeon" and w.time - last > float(a.stuck):
				end = "stuck"
				notes.append("seed %d f%d %s cleared=%s keys=%d foes=%s heroes=%s" % [int(a.seed) * 1000 + n * 100 + r, w.floor_n, w.room.tpl, w.room.cleared, w.keys, w.foes.map(func(e: Foe) -> String: return "%s:%s" % [e.kind, e.state]), w.heroes.map(func(h: Hero) -> String: return "%s@%.1f,%.1f:%s carry=%s move=%s prompt=%s" % [h.kind, h.pos.x, h.pos.y, h.state, (h.carry as Thing).kind if h.carry is Thing else h.carry, inputs[h.slot].move, h.prompt])] + " near=%s" % [w.room.things.filter(func(o: Thing) -> bool: return not w.heroes.is_empty() and o.pos.distance_to(w.heroes[0].pos) < 2.0).map(func(o: Thing) -> String: return "%s@%s on=%s" % [o.kind, o.pos, o.on])])
				notes.append("rooms %s" % str(w.rooms.map(func(r: Room) -> String: return "%s v%s c%s owes%s chest%s %s" % [r.tpl, r.visited, r.cleared, r.owes_key(), r.things.filter(func(o: Thing) -> bool: return o.kind == &"chest").map(func(o: Thing) -> String: return "%s:%s" % [o.data, o.on]), r.doors.map(func(d: Dictionary) -> String: return "%s>%d%s" % [d.dir, d.to, "L" if d.locked else ""])])))
				break
		if end == "win": tot.win += 1
		elif end != "over": tot.stuck += 1
		floors[w.depth] += 1; tot.time += w.run_time; tot.gems += w.run_gems
		for h in w.heroes: for k: String in ["deaths", "revives", "friends", "bowled", "combos"]: tot[k] += h.stats[k]
	var avg := func(l: Array) -> String: return "-" if l.is_empty() else "%.0f" % (l.reduce(func(x: float, y: float) -> float: return x + y, 0.0) / l.size())
	print("%dP skill %s up %s team %s | win %d/%d stuck %d | ended by floor %s | %.1f min %d gems | fight %ss puzzle %ss boss %ss | per run: downs %.1f revives %.1f throws %.1f bowled %.1f combos %.1f" % [n, a.skill, a.upgrades, a.team, tot.win, runs, tot.stuck, floors, tot.time / runs / 60.0, tot.gems / runs, avg.call(fight), avg.call(puzzle), "/".join(boss.map(func(b: Array) -> String: return avg.call(b))), tot.deaths / float(runs), tot.revives / float(runs), tot.friends / float(runs), tot.bowled / float(runs), tot.combos / float(runs)])
	print("   downs: ", downs)
	for s in notes.slice(0, 6): print("   STUCK ", s)
	quit()
