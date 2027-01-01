class_name HUD extends Control
## Everything on top of the world, drawn directly at 640x360: cards, prompts, pop-up numbers, map, banners, title, pause and end screens.
const INK := Color("2e222f")
const DUSK := Color("3e3546")
const STONE := Color("625565")
const PAPER := Color("ffffff")
const MILK := Color("c7dcd0")
const GREY := Color("9babb2")
const GOLD := Color("f9c22b")
const W := 640
const H := 360
const HEART := [".##.##.", "#######", "#######", "#######", ".#####.", "..###..", "...#..."]
const GEM := ["..###..", ".##o##.", "##oo###", "#oo####", ".#####.", "..###..", "...#..."]
const KEY := [".###...", "#...#..", "#...###", "#...#.#", ".###..."]
const SKULL := [".#####.", "#######", "#..#..#", "#######", ".##.##."]
## Button faces that no font has.
const FACES := {"□": ["#####", "#...#", "#...#", "#...#", "#####"], "△": ["..#..", ".#.#.", ".#.#.", "#...#", "#####"], "✕": ["#...#", ".#.#.", "..#..", ".#.#.", "#...#"], "○": [".###.", "#...#", "#...#", "#...#", ".###."]}
static var big_font: FontFile
static var small_font: FontFile
var w: World
var pads: Pads
var view: GameView
var title := true
var menu := -1
var menu_items: Array[String] = []
var t := 0.0
const DIGITS := [["..##.", ".###.", "..##.", "..##.", ".####"], ["####.", "...##", ".###.", "##...", "#####"], ["####.", "...##", ".###.", "...##", "####."], ["##.##", "##.##", "#####", "...##", "...##"]]
var _banner := {text = "", sub = "", t = 9.0, c = GOLD, big = true}
var _shown := {}
var _gems := 0.0
var _gem_pop := 0.0
var _hurt := {}
var _taken: Array[Rect2] = []
var _floats: Array[Dictionary] = []
## Set when a win opens up the next Trouble level, for the end screen.
var unlocked := 0

static func _load_font(path: String) -> FontFile:
	var f: FontFile = (load(path) as FontFile).duplicate()
	f.hinting = TextServer.HINTING_NONE; f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED; f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	return f

func _ready() -> void:
	size = Vector2(W, H); mouse_filter = MOUSE_FILTER_IGNORE; texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if not big_font: big_font = _load_font("res://ui/fonts/PressStart2P-Regular.ttf"); small_font = _load_font("res://ui/fonts/Silkscreen-Regular.ttf")

func banner(text: String, sub := "", c := GOLD) -> void: _banner = {text = text, sub = sub, t = 0.0, c = c, big = true}
## A small sign over the far wall, for news that arrives while people are busy fighting.
func notice(text: String, c := GOLD) -> void: _banner = {text = text, sub = "", t = 0.0, c = c, big = false}

## A word or number that pops out of the world.
func pop(text: String, at: Vector2, c: Color, size_px: int, life: float) -> void:
	if _floats.size() > 40: _floats.pop_front()
	# The latest big news replaces any it would print over.
	if size_px >= 16: _floats = _floats.filter(func(f: Dictionary) -> bool: return f.s < 16 or absf(f.at.y - at.y) > 26 or absf(f.at.x - at.x) > 110)
	_floats.append({text = text, at = at, c = c, s = size_px, t = 0.0, l = life, dx = randf_range(-3, 3)})

func _process(dt: float) -> void:
	t += dt; _banner.t += dt
	_gem_pop = maxf(0, _gem_pop - dt * 5)
	if int(w.meta.gems) > _gems: _gem_pop = 1.0
	_gems = w.meta.gems
	for f in _floats: f.t += dt
	_floats = _floats.filter(func(f: Dictionary) -> bool: return f.t < f.l)
	queue_redraw()

# --- drawing kit --------------------------------------------------------------------------------------------------
## Size 0 is the small label font; 8, 16, 24... are whole multiples of the big one. `at` is the left end of the baseline.
func _wide(s: String, px: int) -> int:
	return int((small_font if px == 0 else big_font).get_string_size(s, 0, -1, 8 if px == 0 else px).x) - (1 if px == 0 else px / 8)

func _text(s: String, at: Vector2, px: int, c := PAPER, anchor := 0.0, rim := false) -> int:
	var f := small_font if px == 0 else big_font; var n := 8 if px == 0 else px; var wide := _wide(s, px)
	var p := Vector2(roundi(at.x - wide * anchor), roundi(at.y)); var u := maxi(1, px / 8)
	if rim:
		var ink := Color(INK, c.a)
		for q: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1), Vector2i(0, 2), Vector2i(1, 2), Vector2i(-1, 2)]: draw_string(f, p + Vector2(q * u), s, 0, -1, n, ink)
	draw_string(f, p, s, 0, -1, n, c)
	return wide

func _bits(rows: Array, at: Vector2, c: Color, lit := PAPER, u := 1) -> void:
	for j in rows.size():
		for i in (rows[j] as String).length():
			var k: String = rows[j][i]
			if k != ".": draw_rect(Rect2((at + Vector2(i, j) * u).round(), Vector2(u, u)), c if k == "#" else lit)

func _bits_rim(rows: Array, at: Vector2, c: Color, lit := PAPER, u := 1) -> void:
	for q: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]: _bits(rows, at + q * u, INK, INK, u)
	_bits(rows, at, c, lit, u)

## A chunky box with cut corners, a coloured frame and a one-pixel shadow.
func _panel(r: Rect2, frame: Color, fill := INK) -> void:
	r = Rect2(r.position.round(), r.size.round())
	draw_rect(Rect2(r.position + Vector2(1, r.size.y), Vector2(r.size.x - 2, 1)), Color(INK, 0.55))
	for k: Array in [[0, INK], [1, frame], [2, fill]]:
		var q := r.grow(-k[0])
		draw_rect(Rect2(q.position + Vector2(1, 0), q.size - Vector2(2, 0)), k[1]); draw_rect(Rect2(q.position + Vector2(0, 1), q.size - Vector2(0, 2)), k[1])
	draw_rect(Rect2(r.position + Vector2(3, 2), Vector2(r.size.x - 6, 1)), Color(PAPER, 0.12))

func _bar(r: Rect2, u: float, c: Color) -> void:
	draw_rect(r.grow(1), INK); draw_rect(r, DUSK)
	var n := roundi(r.size.x * clampf(u, 0, 1))
	if n: draw_rect(Rect2(r.position, Vector2(n, r.size.y)), c); draw_rect(Rect2(r.position, Vector2(n, 1)), c.lightened(0.4))

func _cap_wide(label: String) -> int: return 11 if FACES.has(label) else maxi(11, _wide(label, 0) + 6)
## A key cap or pad button.
func _cap(at: Vector2, label: String, c: Color) -> int:
	var n := _cap_wide(label); at = at.round()
	draw_rect(Rect2(at + Vector2(1, 0), Vector2(n - 2, 12)), INK); draw_rect(Rect2(at + Vector2(0, 1), Vector2(n, 10)), INK)
	draw_rect(Rect2(at + Vector2(1, 1), Vector2(n - 2, 10)), GREY); draw_rect(Rect2(at + Vector2(1, 1), Vector2(n - 2, 8)), PAPER); draw_rect(Rect2(at + Vector2(1, 9), Vector2(n - 2, 2)), c)
	if FACES.has(label): _bits(FACES[label], at + Vector2(3, 2), INK)
	else: _text(label, at + Vector2(n / 2.0 + 0.5, 8), 0, INK, 0.5)
	return n

func screen(p: Vector2, y: float) -> Vector2: return view.cam.unproject_position(GameView.at(p, y)).round()

func _draw() -> void:
	if not w: return
	if not title:
		_pops(); _over_heads(); _cards(); _purse()
		if w.scene == &"dungeon": _map(); _boss()
	_banners()
	if title: _title()
	elif w.scene == &"over" or w.scene == &"victory": _end()
	if not w.trans.is_empty(): _wipe(1.0 - absf(w.trans.t / w.trans.dur * 2.0 - 1.0))
	if menu >= 0: _menu()

## Squares grow across the screen and shrink away again.
func _wipe(k: float) -> void:
	const N := 20
	for j in H / N:
		for i in W / N:
			var u := clampf(k * 2.6 - (i + j) / 50.0 * 1.2, 0, 1); var s := roundi(u * N)
			if s: draw_rect(Rect2(i * N + (N - s) / 2, j * N + (N - s) / 2, s, s), INK)

func _pops() -> void:
	for f in _floats:
		var u: float = f.t / f.l
		if u > 0.75 and int(t * 24) % 2: continue
		var p: Vector2 = f.at + Vector2(f.dx * u, -18.0 * ease(u, 0.35))
		p.x = clampf(p.x, _wide(f.text, f.s) / 2.0 + 4, W - _wide(f.text, f.s) / 2.0 - 4)
		_text(f.text, p, f.s, PAPER if f.t < 0.06 else f.c, 0.5, true)

func _cards() -> void:
	for s in 4:
		var h := w.hero(s); var x := 6.0 + s * 114.0; var c: Color = GameData.PLAYER_COLORS[s]
		if not h:
			if w.scene == &"over" or w.scene == &"victory": continue
			if int(t * 1.6) % 4: _text("P%d: attack to join" % (s + 1), Vector2(x + 55, 16), 0, MILK, 0.5, true)
			continue
		if _shown.get(s, h.hp) > h.hp: _hurt[s] = 1.0
		_shown[s] = h.hp; _hurt[s] = maxf(0.0, _hurt.get(s, 0.0) - 0.05)
		var o := Vector2(roundf(sin(t * 70) * 3 * _hurt[s]), 0) + Vector2(x, 4)
		_panel(Rect2(o, Vector2(110, 27)), c if h.alive() else STONE, Color("6e2727") if _hurt[s] > 0.3 else INK)
		draw_rect(Rect2(o + Vector2(3, 3), Vector2(21, 21)), c if h.alive() else STONE); draw_rect(Rect2(o + Vector2(3, 21), Vector2(21, 3)), c.darkened(0.3) if h.alive() else DUSK)
		if not h.alive():
			_bits_rim(SKULL, o + Vector2(10, 11), PAPER)
			_text("GHOST!", o + Vector2(28, 13), 0, Color("8ff8e2")); _text("haunt pots, say boo", o + Vector2(28, 21), 0, GREY) if int(t * 0.5) % 2 or w.heroes.size() < 2 else _text("skull to altar", o + Vector2(28, 21), 0, GREY)
			continue
		_text("P%d" % (s + 1), o + Vector2(14.5, 17), 8, PAPER, 0.5, true)
		var n := ceili(h.max_hp / 2.0); var gap := mini(10, 80 / n)
		for i in n:
			var q := o + Vector2(28 + i * gap, 5); var fill := clampi(h.hp - i * 2, 0, 2)
			_bits(HEART, q, STONE)
			if fill:
				var red := Color("e83b3b") if h.hp > 2 or int(t * 5) % 2 else Color("f68181")
				for j in 7: for a in (7 if fill == 2 else 4): if HEART[j][a] == "#": draw_rect(Rect2(q + Vector2(a, j), Vector2.ONE), red if j < 5 else Color("ae2334"))
				draw_rect(Rect2(q + Vector2(1, 1), Vector2(1, 2)), Color("fdcbb0"))
		_bar(Rect2(o + Vector2(29, 15), Vector2(76, 3)), h.stamina / h.max_stamina, Color("fb6b1d") if h.winded else Color("91db69"))
		# How far along a Bard is with tuning up.
		if h.chord_cd > 0.0 and h.kind == &"bard": draw_rect(Rect2(o + Vector2(29, 18), Vector2(roundf(76 * (1.0 - h.chord_cd / HeroLogic.CHORD)), 1)), Color("f04f78"))
		if h.relics.is_empty(): _text(GameData.HEROES[h.kind].name + ("  cpu" if h.bot else ""), o + Vector2(28, 24), 0, GREY)
		for i in h.relics.size(): draw_rect(Rect2(o + Vector2(28 + i * 7, 20), Vector2(5, 5)), GameData.RELICS[h.relics[i]].color); draw_rect(Rect2(o + Vector2(28 + i * 7, 20), Vector2(2, 1)), PAPER)

func _purse() -> void:
	var s := str(int(w.meta.gems)); var n := _wide(s, 8) + 22 + w.keys * 10
	_panel(Rect2(W - 6 - n, 4, n, 17), Color("0b8a8f"))
	_bits(GEM, Vector2(W - n, 9 - roundf(_gem_pop * 2)), Color("30e1b9"), Color("8ff8e2")); _text(s, Vector2(W - n + 11, 17), 8)
	for i in w.keys: _bits(KEY, Vector2(W - 17 - i * 10, 10), GOLD)

## One line of "[button] what it does" pairs, centred on `at`, nudged up until it covers no other prompt.
func _prompt(slot: int, at: Vector2, parts: Array) -> void:
	var dev: int = pads.seats.get(slot, Pads.LEFT_KEYS); var c: Color = GameData.PLAYER_COLORS[slot]
	var wide := -5
	for p: Array in parts: wide += _cap_wide(Pads.hint(dev, p[0])) + 3 + _wide(p[1], 0) + 5
	var box := Rect2((at - Vector2(wide / 2.0, 8)).round(), Vector2(wide, 12))
	box.position.x = clampf(box.position.x, 6, W - 6 - wide)
	for tries in 6:
		var hit := false
		for q: Rect2 in _taken: if q.grow(3).intersects(box): box.position.y = q.position.y - 19; hit = true
		if not hit: break
	_taken.append(box)
	_panel(box.grow_individual(4, 3, 4, 3), c)
	var x := box.position.x
	for p: Array in parts:
		x += _cap(Vector2(x, box.position.y), Pads.hint(dev, p[0]), c) + 3
		x += _text(p[1], Vector2(x, box.position.y + 8), 0) + 5

## A numbered marker over every hero. In a pile the markers shuffle apart sideways, so each one can always be read.
func _tags() -> void:
	var tags: Array[Dictionary] = []
	for h in w.heroes:
		if h.state == &"fall" or h.gulp > 0.0 or not h.alive() or w.scene == &"victory": continue
		var at := screen(h.pos, h.z + (3.1 if h.carry and not (h.carry is Hero) else 3.25 if h.carry else 2.1)).round()
		tags.append({x = at.x, at = at, slot = h.slot})
	tags.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.x < b.x if a.x != b.x else a.slot < b.slot)
	for pass_n in 6:
		for i in tags.size():
			for j in range(i + 1, tags.size()):
				var gap: float = tags[j].x - tags[i].x
				if absf(tags[i].at.y - tags[j].at.y) < 14 and gap < 13: tags[i].x -= (13 - gap) / 2.0; tags[j].x += (13 - gap) / 2.0
	for g in tags:
		var c: Color = GameData.PLAYER_COLORS[g.slot]; var o := Vector2(roundf(g.x) - 5, maxf(g.at.y - 13, 32))
		draw_rect(Rect2(o - Vector2(1, 1), Vector2(13, 11)), INK); draw_rect(Rect2(o + Vector2(2, 9), Vector2(7, 3)), INK); draw_rect(Rect2(o + Vector2(4, 12), Vector2(3, 2)), INK)
		draw_rect(Rect2(o, Vector2(11, 9)), c); draw_rect(Rect2(o + Vector2(3, 9), Vector2(5, 2)), c); draw_rect(Rect2(o + Vector2(5, 11), Vector2(1, 2)), c)
		_bits(DIGITS[g.slot], o + Vector2(3, 2), INK)

func _over_heads() -> void:
	_taken.clear(); _tags()
	for e in w.foes: if e.state == &"rewind": _text("HEAVY HIT TO STOP!", screen(e.pos, 3.6), 8, GOLD if fmod(e.t, 0.5) < 0.35 else PAPER, 0.5, true)
	# A pair shares one stack: the carrier's line above, the rider's line below, each in their own colour.
	for h in w.heroes:
		if not (h.carry is Hero) or w.scene == &"victory": continue
		var rider := h.carry as Hero; var top := screen(h.pos, h.z + 3.4)
		if not rider.bot: _prompt(rider.slot, top, [[&"attack", "Mash!" if rider.ice > 0.0 else "Fight"], [&"dodge", "Hop off"]])
		if not h.bot: _prompt(h.slot, top + Vector2(0, -19 if not rider.bot else 0), [[&"grab", "Throw P%d!" % (rider.slot + 1)]])
	for h in w.heroes:
		if h.state == &"fall" or h.state == &"held" or h.carry is Hero or h.gulp > 0.0: continue
		var at := screen(h.pos, h.z + 2.1) - Vector2(0, 6)
		if h.winded and h.alive(): _text("phew", at + Vector2(0, -9), 0, Color("fbb954"), 0.5, true)
		if h.bot or not h.prompt or w.scene == &"victory": continue
		# Once someone has got the hang of throwing people, stop offering.
		if h.prompt == "Lift friend" and w.scene != &"town" and h.stats.friends > 2: continue
		var label := h.prompt
		var info := HeroLogic.grab_target(w, h) if h.alive() and h.state == &"normal" and not h.carry else {}
		if label.begins_with("Locked") or "relic" in label or label.begins_with("Needs") or label.begins_with("Win a") or label.begins_with("Waiting") or label.begins_with("A tie") or label.begins_with("Relics"): _text(label, at + Vector2(0, -12), 0, PAPER, 0.5, true); continue
		_prompt(h.slot, at + Vector2(0, -14), [[&"grab" if h.alive() else &"attack", label]])
		if not info.is_empty() and info.ent is Thing:
			var o: Thing = info.ent
			if o.kind == &"pedestal": var r: Dictionary = GameData.RELICS[o.data]; _tip(o.pos, r.name, r.text, r.color)
			if o.kind == &"board" and info.act == &"use": var next: Dictionary = GameData.TROUBLE[w.trouble()]; _tip(o.pos, next.name, next.text, Color("fbb954"), GameData.trouble_sum(w.trouble()))
			if o.kind == &"stand" and info.act == &"use": _tip(o.pos, GameData.HEROES[o.data].name, GameData.HEROES[o.data].blurb, MILK)
	_signs()
	if w.scene == &"town":
		for o in w.room.things:
			if o.kind == &"board" and w.trouble() and not w.heroes.any(func(q: Hero) -> bool: return not q.bot and q.pos.distance_to(o.pos) < 2.2): _text("Trouble %d" % w.trouble(), screen(o.pos, 2.1), 0, Color("fbb954"), 0.5, true)
			if o.kind != &"plot": continue
			var lv := w.level(o.data); var b: Dictionary = GameData.BUILDINGS[o.data]; var p := screen(o.pos + Vector2(0, 1.35), 0)
			_text(b.name, p + Vector2(0, 3), 0, GOLD if lv else PAPER, 0.5, true)
			# Details only for someone standing there, so the village stays a village.
			if lv >= 3 or not w.heroes.any(func(q: Hero) -> bool: return not q.bot and q.pos.distance_to(o.pos) < 2.6): continue
			_text(b.perks[lv], p + Vector2(0, 11), 0, Color("fbff86"), 0.5, true)
			_bar(Rect2(p + Vector2(-22, 15), Vector2(44, 3)), float(o.n) / b.costs[lv], Color("30e1b9"))
			_text("%d/%d" % [o.n, b.costs[lv]], p + Vector2(0, 27), 0, PAPER, 0.5, true)
		_text("The Deep", screen(Vector2(11, 0.6), 1.7), 0, GOLD, 0.5, true)
	if w.door_t > 0.0 and w.living().size() > 1:
		var at2 := screen(World.DOOR_AT[w.door_dir] if w.door_dir else _way_out(), 1.9)
		_text("Leaving" + ".".repeat(1 + int(t * 4) % 3), at2.clamp(Vector2(50, 56), Vector2(590, 330)), 8, GOLD, 0.5, true)

func _way_out() -> Vector2:
	for o in w.room.things: if o.kind == &"stairs" and w.door_for == StringName("stairs%d" % o.n): return o.pos
	return Vector2(11, 2)

## Where the road forks, each way down says where it goes and what to expect.
func _signs() -> void:
	var ways := w.room.things.filter(func(o: Thing) -> bool: return o.kind == &"stairs" and o.data == &"next")
	if ways.size() < 2 or w.scene != &"dungeon": return
	for o: Thing in ways:
		var f: Dictionary = GameData.FLOORS[o.n]; var n := maxi(_wide(f.name, 8), _wide(f.hint, 0)) + 14; var p := screen(o.pos, 0) + Vector2(0, 32)
		var votes := w.voters(o)
		_panel(Rect2(p - Vector2(n / 2.0, 0), Vector2(n, 26)), GOLD if not votes.is_empty() else STONE)
		_text(f.name, p + Vector2(0, 13), 8, GOLD, 0.5); _text(f.hint, p + Vector2(0, 21), 0, MILK, 0.5)
		for i in votes.size(): draw_rect(Rect2(p + Vector2((i - votes.size() / 2.0) * 9, 28), Vector2(7, 5)), INK); draw_rect(Rect2(p + Vector2((i - votes.size() / 2.0) * 9 + 1, 29), Vector2(5, 3)), GameData.PLAYER_COLORS[votes[i].slot])

func _tip(p: Vector2, head: String, body: String, c: Color, more := "") -> void:
	var n := maxi(maxi(_wide(body, 0), _wide(more, 0)), _wide(head, 8)) + 14; var at := screen(p, 0) + Vector2(0, 14)
	at.x = clampf(at.x, n / 2.0 + 4, W - 4 - n / 2.0); at.y = minf(at.y, H - (43 if more else 34))
	_panel(Rect2(at - Vector2(n / 2.0, 0), Vector2(n, 37 if more else 28)), c)
	if more: _text(more, at + Vector2(0, 32), 0, GREY, 0.5)
	_text(head, at + Vector2(0, 14), 8, c, 0.5); _text(body, at + Vector2(0, 23), 0, MILK, 0.5)

func _map() -> void:
	var cells := {}
	for r in w.rooms:
		if r.visited: cells[r.id] = 2; for d in r.doors: if not cells.has(d.to): cells[d.to] = 1
	var lo := Vector2(99, 99); var hi := Vector2(-99, -99)
	for id: int in cells: lo = lo.min(w.rooms[id].cell); hi = hi.max(w.rooms[id].cell)
	var step := Vector2(12, 9); var dim := (hi - lo + Vector2.ONE) * step + Vector2(7, 7); var o := Vector2(W - 6 - dim.x, 25)
	_panel(Rect2(o, dim), STONE)
	for id: int in cells:
		var r := w.rooms[id]; var p := o + Vector2(4, 4) + (Vector2(r.cell) - lo) * step
		for d in r.doors: if r.visited: var m2: Vector2 = p + Vector2(5, 3) + World.DIR[d.dir] * step * 0.5; draw_rect(Rect2(m2 - Vector2(1, 1), Vector2(3, 3)), GREY)
		var here := r == w.room
		draw_rect(Rect2(p, Vector2(11, 8)), INK); draw_rect(Rect2(p + Vector2(1, 1), Vector2(9, 6)), GOLD if here else Color("905ea9") if r.cleared else Color("6b3e75") if cells[id] == 2 else DUSK)
		var m := p + Vector2(5, 4)
		if r.type == &"boss": _bits([".###.", "#.#.#", "#####", ".#.#."], m - Vector2(2, 2), Color("e83b3b"))
		elif r.type == &"treasure": _bits([".#.", "###", ".#."], m - Vector2(1, 1), Color("30e1b9"))
		elif r.type == &"puzzle" and (not r.cleared or r.owes_key()): _bits(["##.", "..#", ".#.", "...", ".#."], m - Vector2(1, 2), INK if here else GOLD)

func _boss() -> void:
	var pair := w.foes.filter(func(e: Foe) -> bool: return e.boss and e.state != &"dead")
	if pair.size() == 2:
		# Twins share the bar, half each, in their own colours. A stopped one shows how close it is to coming back.
		pair.sort_custom(func(a: Foe, b: Foe) -> bool: return a.kind < b.kind)
		for i in 2:
			var e: Foe = pair[i]; var x := 152 + i * 170; var o: Foe = pair[1 - i]; var v := e.hp / e.max_hp
			_panel(Rect2(x, 345, 166, 12), Color("8ff8e2") if e.down else Color("b33831")); draw_rect(Rect2(x + 3, 348, 160, 6), DUSK)
			if e.down: draw_rect(Rect2(x + 3, 348, roundi(160 * (o.t / o.dur if o.state == &"rewind" else 0.0)), 6), GOLD)
			else: draw_rect(Rect2(x + 3, 348, roundi(160 * v), 6), Color("ea4f36") if i == 0 else Color("0eaf9b")); draw_rect(Rect2(x + 3, 348, roundi(160 * v), 1), PAPER)
			_text(String(e.kind).to_upper() + (": STOPPED" if e.down else ""), Vector2(x, 343), 8, Color("8ff8e2") if e.down else PAPER, 0.0, true)
		return
	for e in w.foes:
		if not e.boss or e.state == &"dead": continue
		var u := e.hp / e.max_hp; _shown[&"boss"] = lerpf(_shown.get(&"boss", 1.0), u, 0.06)
		var stun := e.state == &"stun"
		_panel(Rect2(152, 345, 336, 12), GOLD if stun else Color("b33831"))
		draw_rect(Rect2(155, 348, 330, 6), DUSK); draw_rect(Rect2(155, 348, roundi(330 * _shown[&"boss"]), 6), Color("fbb954"))
		draw_rect(Rect2(155, 348, roundi(330 * u), 6), GOLD if stun else Color("e83b3b")); draw_rect(Rect2(155, 348, roundi(330 * u), 1), PAPER if stun else Color("f68181"))
		for q in range(1, 4): draw_rect(Rect2(155 + 330 * q / 4, 348, 1, 6), INK)
		_text(GameData.FLOORS[w.floor_n].boss_name, Vector2(152, 343), 8, PAPER, 0.0, true)
		return
	_shown[&"boss"] = 1.0

func _banners() -> void:
	if _banner.t > 2.2 or w.scene == &"victory" or w.scene == &"over": return
	var u: float = _banner.t; var k := ease(minf(1.0, u * 5.0), 0.3) * clampf((2.2 - u) * 5.0, 0, 1)
	if not _banner.big:
		var wide: int = _banner.text.length() * 8 + 20; var drop := roundi(-20 + 20 * k)
		_panel(Rect2(320 - wide / 2, 36 + drop, wide, 16), _banner.c); _text(_banner.text, Vector2(320, 48 + drop), 8, _banner.c, 0.5)
		return
	var hgt := roundi((46 if _banner.sub else 34) * k); var y := 168 - hgt / 2
	if hgt < 6: return
	draw_rect(Rect2(0, y, W, hgt), INK); draw_rect(Rect2(0, y + 2, W, 1), _banner.c); draw_rect(Rect2(0, y + hgt - 3, W, 1), _banner.c)
	if k < 0.9: return
	var x := 320.0 + (1.0 - ease(minf(1.0, u * 4.0), 0.2)) * -200.0
	_text(_banner.text, Vector2(x, 170 if _banner.sub else 177), 16, _banner.c, 0.5)
	if _banner.sub: _text(_banner.sub, Vector2(320, 182), 0, PAPER, 0.5)

func _title() -> void:
	draw_rect(Rect2(0, 0, W, H), Color(INK, 0.45))
	draw_rect(Rect2(0, 0, W, 14), INK); draw_rect(Rect2(0, H - 14, W, 14), INK)
	var word := "TUMBLEDEEP"; var x := 80
	for i in word.length():
		var c: Color = GameData.PLAYER_COLORS[i % 4]; var y := 118 + roundi(sin(t * 2.4 + i * 0.6) * 4)
		for q: Vector2 in [Vector2(-3, 0), Vector2(3, 0), Vector2(0, -3), Vector2(0, 3), Vector2(-3, 9), Vector2(3, 9), Vector2(0, 12), Vector2(-3, 6), Vector2(3, 6), Vector2(3, 3), Vector2(-3, 3), Vector2(-3, -3), Vector2(3, -3)]: draw_string(big_font, Vector2(x, y) + q, word[i], 0, -1, 48, INK)
		draw_string(big_font, Vector2(x, y + 6), word[i], 0, -1, 48, c.darkened(0.45)); draw_string(big_font, Vector2(x, y), word[i], 0, -1, 48, c)
		x += 48
	_text("A couch adventure where everything is throwable.", Vector2(320, 150), 8, PAPER, 0.5, true)
	_text("Even your friends.", Vector2(320, 164), 8, GOLD, 0.5, true)
	if int(t * 2.2) % 3: _text("PRESS ATTACK TO JOIN", Vector2(320, 206), 16, PAPER, 0.5, true)
	var rows := [["Left keys", ["W A S D", "F", "R", "Space", "G"]], ["Right keys", ["Arrows", ".", "L", ",", "/"]], ["Pads: %d" % Input.get_connected_joypads().size(), ["Stick", "X", "Y", "A", "B"]]]
	_panel(Rect2(100, 226, 440, 78), GOLD)
	for i in 5: _text(["Move", "Attack", "Skill", "Dodge", "Grab / throw"][i], Vector2([200, 278, 338, 398, 464][i], 239), 0, Color("cddf6c"))
	for j in 3:
		_text(rows[j][0], Vector2(112, 256 + j * 17), 0, GOLD)
		for i in 5: _cap(Vector2([200, 278, 338, 398, 464][i], 247 + j * 17), rows[j][1][i], GameData.PLAYER_COLORS[j])
	_text("Up to four players. Join or leave whenever you like.", Vector2(320, 320), 0, PAPER, 0.5, true)
	_text("Esc or Start: menu and CPU buddies", Vector2(320, 331), 0, MILK, 0.5, true)

static func awards(w: World) -> Dictionary:
	var list := [[&"friends", "Friend Launcher", "%d friends thrown"], [&"thrown", "Human Cannonball", "thrown %d times"], [&"revives", "Guardian Angel", "%d rescues"], [&"bowled", "Bowling Champion", "%d foes bowled over"], [&"boos", "Most Haunting", "%d boos"], [&"pits", "Gravity Tester", "fell %d times"],
		[&"combos", "Combo Chef", "%d combos"], [&"pots", "Enemy of Pottery", "%d pots smashed"], [&"kills", "Tidy Hero", "%d foes sent home"], [&"gems", "Magpie", "%d gems pocketed"], [&"deaths", "Dramatic Fainter", "%d swoons"]]
	var out := {}
	for a: Array in list:
		var best: Hero = null
		for h in w.heroes: if not out.has(h.slot) and h.stats[a[0]] > 1 and (not best or h.stats[a[0]] > best.stats[a[0]]): best = h
		# The award only counts if nobody, crowned or not, beat them to it.
		if best and w.heroes.all(func(h: Hero) -> bool: return h.stats[a[0]] <= best.stats[a[0]]): out[best.slot] = [a[1], a[2] % int(best.stats[a[0]])]
	for h in w.heroes: if not out.has(h.slot): out[h.slot] = ["Moral Support", "%d damage dealt" % int(h.stats.damage)]
	return out

func _end() -> void:
	var win := w.scene == &"victory"
	if win and w.scene_t < 2.0: return
	var since := w.scene_t - (2.0 if win else 0.0)
	draw_rect(Rect2(Vector2.ZERO, size), Color(INK, 0.86 * clampf(since * 3.0, 0, 1)))
	var y := 84 - roundi((1.0 - ease(minf(1.0, since * 2.5), 0.25)) * 100)
	_text("THE DEEP IS SAVED!" if win else "TUMBLED!", Vector2(320, y), 24, GOLD if win else Color("f57d4a"), 0.5, true)
	_text("%d:%02d   %d gems, all yours to keep   %s" % [int(w.run_time) / 60, int(w.run_time) % 60, w.run_gems, GameData.FLOORS[w.floor_n].name], Vector2(320, y + 20), 0, PAPER, 0.5)
	var aw := awards(w); var n := w.heroes.size()
	for i in n:
		var h := w.heroes[i]; var show := clampf((since - 0.4 - i * 0.25) * 5.0, 0, 1)
		if show <= 0.0: continue
		var r := Rect2(320 - n * 74 + i * 148 + 3, 130 + roundi((1.0 - show) * 40), 142, 104); var c: Color = GameData.PLAYER_COLORS[h.slot]
		_panel(r, c, DUSK)
		draw_rect(Rect2(r.position + Vector2(57, 8), Vector2(28, 18)), c); _text("P%d" % (h.slot + 1), r.position + Vector2(71, 21), 8, PAPER, 0.5, true)
		var words: PackedStringArray = (aw[h.slot][0] as String).split(" ")
		var half := ceili(words.size() / 2.0)
		_text(" ".join(words.slice(0, half)), r.position + Vector2(71, 43), 8, GOLD, 0.5); _text(" ".join(words.slice(half)), r.position + Vector2(71, 54), 8, GOLD, 0.5)
		_text(aw[h.slot][1], r.position + Vector2(71, 68), 0, PAPER, 0.5)
		_text("%d foes  %d damage" % [h.stats.kills, int(h.stats.damage)], r.position + Vector2(71, 83), 0, GREY, 0.5)
		_text("%d rescues  %d throws" % [h.stats.revives, h.stats.friends], r.position + Vector2(71, 93), 0, GREY, 0.5)
	if win and unlocked: _text("Trouble %d unlocked: %s. Find it on the village noticeboard." % [unlocked, GameData.TROUBLE[unlocked].name], Vector2(320, 256), 0, Color("fbb954"), 0.5)
	elif w.trouble(): _text("Trouble %d: %s" % [w.trouble(), GameData.TROUBLE[w.trouble()].name], Vector2(320, 256), 0, Color("fbb954"), 0.5)
	if w.scene_t > 3.0 and int(t * 2.2) % 3: _text("ATTACK: go home and spend it", Vector2(320, 276), 8, GOLD, 0.5)

func _menu() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(INK, 0.7))
	var hgt := 46 + menu_items.size() * 20; var y := 180 - hgt / 2
	_panel(Rect2(190, y, 260, hgt), GOLD); _text("PAUSED", Vector2(320, y + 28), 16, GOLD, 0.5)
	for i in menu_items.size():
		var r := Rect2(200, y + 38 + i * 20, 240, 18)
		if i == menu: draw_rect(r, Color("6b3e75")); _bits(["#..", "##.", "###", "##.", "#.."], r.position + Vector2(6 + int(t * 4) % 2, 6), GOLD)
		_text(menu_items[i], Vector2(320, r.position.y + 13), 0 if menu_items[i].length() > 24 else 8, PAPER if i == menu else GREY, 0.5)
