extends SceneTree
## People leaving halfway through something must not leave pieces of it behind. godot --headless --path game -s tests/party.gd
var bad := 0
func _init() -> void:
	_skull(); _village(); _stairs()
	print("party: %d problems" % bad); quit(1 if bad else 0)

func _check(ok: bool, what: String) -> void:
	if not ok: bad += 1; print(what)

func _idle() -> Array[HeroInput]:
	var l: Array[HeroInput] = []
	for i in 4: l.append(HeroInput.new())
	return l

## A boss room just cleared on the first floor, with the relics out.
func _won(players: int) -> World:
	var w := World.new(5)
	for i in players: w.add_hero(i, &"knight")
	w.start_run()
	for r in w.rooms: if r.type == &"boss": w.enter_room(r, &"n")
	w.foes.clear(); w._clear_room()
	return w

## A fallen friend leaves while their skull is being carried, and somebody else takes the seat.
func _skull() -> void:
	var w := World.new(1); w.add_hero(0, &"knight"); w.add_hero(1, &"mage"); w.start_run()
	Combat.down(w, w.hero(1))
	var skull := w.room.things.filter(func(o: Thing) -> bool: return o.kind == &"skull")[0] as Thing
	HeroLogic._lift(w, w.hero(0), skull)
	w.remove_hero(1); w.add_hero(1, &"ranger")
	_check(w.hero(0).carry == null, "still carrying the skull of somebody who left")
	var altar := w.add_thing(&"altar", Vector2(6.5, 6.5))
	w.hero(0).pos = altar.pos + Vector2(0, 1.1); w.hero(1).pos = Vector2(16, 9); w.step(_idle())
	_check(w.hero(1).pos.distance_to(Vector2(16, 9)) < 0.5 and w.hero(1).hp == w.hero(1).max_hp, "a newcomer was dragged to the altar: %s, %d of %d health" % [w.hero(1).pos, w.hero(1).hp, w.hero(1).max_hp])

## The party goes home while relics are out, and somebody joins in the village.
func _village() -> void:
	var w := _won(2)
	w.enter_town(); w.add_hero(2, &"mage")
	_check(not w.room.things.any(func(o: Thing) -> bool: return o.kind == &"pedestal"), "relics on offer in the village")

## A buddy swept out of the boss room as the doors open finds the way back to the stairs.
func _stairs() -> void:
	var w := _won(1)
	for r in w.rooms: r.visited = true; r.cleared = true; r.things = r.things.filter(func(o: Thing) -> bool: return o.kind != &"chest")
	var boss := w.room; var back: Dictionary = boss.doors[0]
	for d in w.rooms[back.to].doors: if d.to == boss.id: d.locked = false
	w.enter_room(w.rooms[back.to], back.dir)
	_check(Bot.next_door(w) == World.OPP[back.dir], "a buddy outside the boss room forgets the stairs")
