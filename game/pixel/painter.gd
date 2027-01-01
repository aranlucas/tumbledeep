class_name Painter extends RefCounted
## Paints a whole room as pixel art, 24 pixels to a tile: the ground, the tops of the walls and their brick faces.
## The images are world-aligned, so nothing visibly repeats. An alpha under one half marks liquid, which the shader animates.
const T := 24
## Tiles painted beyond the room on each side.
const MX := 3
const MY := 2
const COLS := World.W + MX * 2
const ROWS := World.H + MY * 2
const FACE := 16
## Looks are listed by floor, with the village last.
const TOWN := 7
## Alpha values that tell the shader a texel rides a moving belt, east or west.
const EAST := 0.7
const WEST := 0.6

## slab: grout, dark, base, light, glint.  face: gap, dark, base, light.  top: deep, dark, base, light, glint.  moss: dark, base, light
const LOOK := [
	{slab = ["374e4a", "547e64", "92a984", "b2ba90", "c7dcd0"], face = ["313638", "374e4a", "547e64", "92a984"], top = ["165a4c", "239063", "1ebc73", "91db69", "cddf6c"], moss = ["239063", "1ebc73", "91db69"], pit = ["313638", "323353", "2e222f"], rock = ["547e64", "374e4a", "313638"], flowers = ["f9c22b", "ffffff", "ed8099"]},
	{slab = ["45293f", "6b3e75", "905ea9", "a884f3", "eaaded"], face = ["2e222f", "45293f", "6b3e75", "905ea9"], top = ["45293f", "753c54", "a24b6f", "cf657f", "ed8099"], moss = ["0b5e65", "0b8a8f", "30e1b9"], pit = ["323353", "2e222f", "2e222f"], rock = ["6b3e75", "45293f", "323353"], flowers = ["30e1b9", "8ff8e2", "fdcbb0"]},
	{slab = ["625565", "7f708a", "9babb2", "c7dcd0", "ffffff"], face = ["323353", "484a77", "4d65b4", "4d9be6"], top = ["323353", "4d65b4", "4d9be6", "c7dcd0", "ffffff"], moss = ["8fd3ff", "c7dcd0", "ffffff"], pit = ["484a77", "323353", "2e222f"], rock = ["4d65b4", "484a77", "323353"], flowers = ["ffffff", "8ff8e2", "4d9be6"], frost = true},
	{slab = ["3e3546", "625565", "966c6c", "ab947a", "fdcbb0"], face = ["2e222f", "3e3546", "6e2727", "9e4539"], top = ["45293f", "6e2727", "7a3045", "9e4539", "cd683d"], moss = ["6e2727", "b33831", "f57d4a"], pit = ["fb6b1d", "f79617", "f9c22b"], rock = ["6e2727", "45293f", "b33831"], flowers = ["f79617", "fbb954", "ea4f36"], liquid = true},
	{slab = ["2e222f", "313638", "374e4a", "547e64", "92a984"], face = ["4c3e24", "9e4539", "cd683d", "fbb954"], top = ["2e222f", "3e3546", "625565", "966c6c", "f9c22b"], moss = ["0b5e65", "0b8a8f", "0eaf9b"], pit = ["45293f", "323353", "2e222f"], rock = ["9e4539", "4c3e24", "3e3546"], flowers = ["f9c22b", "fbb954", "0eaf9b"], works = true},
	{slab = ["625565", "966c6c", "ab947a", "fdcbb0", "ffffff"], face = ["323353", "0b5e65", "0b8a8f", "0eaf9b"], top = ["323353", "0b5e65", "0b8a8f", "0eaf9b", "30e1b9"], moss = ["0b8a8f", "30e1b9", "8ff8e2"], pit = ["4d65b4", "4d9be6", "8fd3ff"], rock = ["966c6c", "625565", "484a77"], flowers = ["f04f78", "f68181", "fbb954"], liquid = true, shore = true},
	{slab = ["2e222f", "3e3546", "625565", "7f708a", "9babb2"], face = ["2e222f", "6e2727", "831c5d", "f9c22b"], top = ["2e222f", "3e3546", "45293f", "6e2727", "9e4539"], moss = ["6b3e75", "905ea9", "a884f3"], pit = ["323353", "2e222f", "2e222f"], rock = ["45293f", "3e3546", "323353"], flowers = ["ffffff", "a884f3", "f04f78"], manor = true},
	{slab = ["9e4539", "cd683d", "e6904e", "fbb954", "fdcbb0"], face = ["165a4c", "239063", "1ebc73", "91db69"], top = ["165a4c", "1ebc73", "91db69", "cddf6c", "fbff86"], moss = ["1ebc73", "91db69", "cddf6c"], pit = ["4d65b4", "4d9be6", "8fd3ff"], rock = ["9e4539", "7a3045", "4d65b4"], flowers = ["ffffff", "f9c22b", "f04f78"], liquid = true},
]
var room: Room
var look := {}
var town := false
var rng := RandomNumberGenerator.new()
var ground: Image
var top: Image
var face: Image
var _c := {}

var _grid: PackedByteArray
var _doors := {}
var _task := -1

func _init(r: Room, theme: int, seed_value: int) -> void:
	room = r; look = LOOK[theme]; town = r.type == &"town"; rng.seed = seed_value
	# Painting happens on another thread, so take a copy of everything it reads.
	_grid.resize(World.W * World.H)
	for k in World.W * World.H: _grid[k] = r.grid[k]
	for d in r.doors: for t: Vector2i in World.DOOR_TILES[d.dir]: _doors[t] = true

## The painter for a room, already at work in the background.
static func begin(r: Room, theme: int, floor_n: int) -> Painter:
	if not r.has_meta("paint"):
		var p := Painter.new(r, theme, r.id * 77 + floor_n * 1013 + 5); r.set_meta("paint", p)
		p._task = WorkerThreadPool.add_task(p.paint)
	return r.get_meta("paint")

func finish() -> void:
	if _task >= 0: WorkerThreadPool.wait_for_task_completion(_task); _task = -1

func paint() -> void:
	ground = Image.create(COLS * T, ROWS * T, false, Image.FORMAT_RGBA8)
	top = Image.create(COLS * T, ROWS * T, false, Image.FORMAT_RGBA8)
	face = Image.create(COLS * T, ROWS * FACE, false, Image.FORMAT_RGBA8)
	_ground()
	if town: return
	_tops(); _faces(); _cracked()

## Smooth noise as bytes, made in one go because asking for it pixel by pixel is far too slow.
func _cloud(frequency: float, octaves := 1) -> PackedByteArray:
	var n := FastNoiseLite.new(); n.seed = rng.randi(); n.frequency = frequency; n.fractal_octaves = octaves
	if octaves == 1: n.fractal_type = FastNoiseLite.FRACTAL_NONE
	return n.get_image(COLS * T, ROWS * T, false, false, false).get_data()

func c(hex: String) -> Color:
	if not _c.has(hex): _c[hex] = Color(hex)
	return _c[hex]

func at(i: int, j: int) -> int:
	return World.WALL if i < 0 or j < 0 or i >= World.W or j >= World.H else _grid[j * World.W + i]

func door(i: int, j: int) -> bool:
	return _doors.has(Vector2i(i, j))

func wall(i: int, j: int) -> bool: return at(i, j) == World.WALL and not door(i, j)
func gap(i: int, j: int) -> bool: return at(i, j) == World.PIT or at(i, j) == World.BRIDGE

func dot(img: Image, x: int, y: int, col: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height(): img.set_pixel(x, y, col)
func box(img: Image, x: int, y: int, w: int, h: int, col: Color) -> void: img.fill_rect(Rect2i(x, y, w, h), col)
func any(a: Array) -> Variant: return a[rng.randi() % a.size()]

func _ground() -> void:
	var s: Array = look.slab
	if town: _meadow()
	else:
		ground.fill(c(s[0]))
		if look.has("shore"): _sand()
		elif look.has("manor"): _parlour()
		else: _slabs()
	for j in World.H:
		for i in World.W:
			if gap(i, j): _pit(i, j)
			elif at(i, j) == World.SPIKE: _grate(i, j)
			elif at(i, j) == World.ICE: _sheet(i, j)
	if town: _pond()
	else: _growth()
	for j in World.H: for i in World.W: if belt(i, j): _belt(i, j)
	# The foot of every wall sits in shade.
	for j in range(1, World.H):
		for i in World.W:
			if wall(i, j - 1) and not wall(i, j) and not gap(i, j) and not belt(i, j): _shade((i + MX) * T, (j + MY) * T, T, 5)
			if wall(i - 1, j) and not wall(i, j) and not gap(i, j) and not belt(i, j): _shade((i + MX) * T, (j + MY) * T, 3, T)

## Drop a patch one step down the slab ramp.
func _shade(x: int, y: int, w: int, h: int) -> void:
	var s: Array = look.slab
	for b in range(y, mini(y + h, ground.get_height())):
		for a in range(x, mini(x + w, ground.get_width())):
			if b == y + h - 1 and (a + b) % 2: continue
			var p := ground.get_pixel(a, b)
			for k in range(1, 5):
				if p.is_equal_approx(c(s[k])): ground.set_pixel(a, b, c(s[k - 1])); break

## Irregular paving: big flags, halves and quarters, each with a lit edge, a shaded edge and some wear.
func _slabs() -> void:
	var used := {}
	for j in range(-MY, World.H + MY):
		for i in range(-MX, World.W + MX):
			if used.has(Vector2i(i, j)): continue
			var x := (i + MX) * T; var y := (j + MY) * T; var r := rng.randf()
			if r < 0.2 and not used.has(Vector2i(i + 1, j)) and i < World.W + MX - 1:
				used[Vector2i(i + 1, j)] = true; _slab(x, y, T * 2, T)
			elif r < 0.62: _slab(x, y, T, T)
			elif r < 0.78: _slab(x, y, T, 12); _slab(x, y + 12, T, 12)
			elif r < 0.9: _slab(x, y, 12, T); _slab(x + 12, y, 12, T)
			else: _slab(x, y, 12, 12); _slab(x + 12, y, 12, 12); _slab(x, y + 12, T, 12)

func _slab(x: int, y: int, w: int, h: int) -> void:
	var s: Array = look.slab; var r := rng.randf()
	var base := c(s[2]); var lit := c(s[3] if r < 0.7 else s[2]); var low := c(s[1])
	if r < 0.13: base = c(s[1]).lerp(c(s[2]), 0.5); base = c(s[2])
	box(ground, x, y, w - 1, h - 1, base)
	box(ground, x, y, w - 1, 1, lit); box(ground, x, y, 1, h - 1, lit)
	box(ground, x + 1, y + h - 2, w - 2, 1, low); box(ground, x + w - 2, y + 1, 1, h - 2, low)
	# Rounded corners.
	for q: Vector2i in [Vector2i(x, y), Vector2i(x + w - 2, y), Vector2i(x, y + h - 2), Vector2i(x + w - 2, y + h - 2)]: dot(ground, q.x, q.y, c(s[0]))
	for k in rng.randi_range(0, 3) * w / T:
		var a := x + rng.randi_range(3, w - 6); var b := y + rng.randi_range(3, h - 5)
		dot(ground, a, b, low)
		if rng.randf() < 0.5: dot(ground, a + 1, b, low)
		if rng.randf() < 0.4: dot(ground, a, b + 1, lit)
	if r > 0.94:
		# A crack wandering in from one edge.
		var a := x + rng.randi_range(4, w - 6); var b := y + 1
		for k in rng.randi_range(5, maxi(6, h - 6)):
			dot(ground, a, b, c(s[0])); dot(ground, a + 1, b, lit)
			b += 1; a = clampi(a + rng.randi_range(-1, 1), x + 2, x + w - 4)
	elif r > 0.86:
		# A chipped corner.
		for k in 4: box(ground, x + w - 2 - k, y + h - 6 + k, k + 1, 1, c(s[0]))

## Wind-combed sand: long broken ripples, a few pebbles, a few half-buried flagstones.
func _sand() -> void:
	var s: Array = look.slab; var cloud := _cloud(0.03, 2); var wide := COLS * T
	ground.fill(c(s[2]))
	for y in ROWS * T:
		for x in wide:
			var k := posmod(y + int(sin(x * 0.045 + y * 0.013) * 5.0), 15); var v := cloud[y * wide + x]
			if k == 0 and v > 118: ground.set_pixel(x, y, c(s[1]))
			elif k == 1 and v > 142: ground.set_pixel(x, y, c(s[3]))
	for n in 300: var x := rng.randi_range(2, wide - 6); var y := rng.randi_range(2, ROWS * T - 4); dot(ground, x, y, c(s[3])); dot(ground, x + 1, y + 1, c(s[1]))
	for n in 26: _slab((rng.randi_range(0, COLS - 2)) * T + 4, rng.randi_range(0, ROWS - 2) * T + 6, rng.randi_range(12, 18), rng.randi_range(9, 13))

## A chequered ballroom floor with a crimson carpet laid across it to every door.
func _parlour() -> void:
	var s: Array = look.slab
	for j in range(-MY, World.H + MY):
		for i in range(-MX, World.W + MX):
			var x := (i + MX) * T; var y := (j + MY) * T; var odd := posmod(i + j, 2) == 1
			box(ground, x, y, T, T, c(s[2] if odd else s[1])); box(ground, x, y, T, 1, c(s[3] if odd else s[2])); box(ground, x, y, 1, T, c(s[3] if odd else s[2])); box(ground, x, y + T - 1, T, 1, c(s[0])); box(ground, x + T - 1, y, 1, T, c(s[0]))
			if rng.randf() < 0.5: var a := x + rng.randi_range(4, 15); var b := y + rng.randi_range(4, 15); for k in 4: dot(ground, a + k, b + k, c(s[3] if odd else s[2]))
	if room.type == &"boss": _carpet(Rect2i(5, 3, 12, 7))
	else: _carpet(Rect2i(1, 5, 20, 3)); _carpet(Rect2i(10, 1, 2, 11)); _carpet_fill(Rect2i(9, 5, 4, 3))

func _carpet(r: Rect2i) -> void:
	var x := (r.position.x + MX) * T; var y := (r.position.y + MY) * T; var w := r.size.x * T; var h := r.size.y * T
	box(ground, x + 1, y + 1, w - 2, h - 2, c("2e222f")); box(ground, x + 2, y + 2, w - 4, h - 4, c("f9c22b")); box(ground, x + 4, y + 4, w - 8, h - 8, c("45293f"))
	_carpet_fill(Rect2i(r.position, r.size), 6)

func _carpet_fill(r: Rect2i, inset := 0) -> void:
	var x := (r.position.x + MX) * T + inset; var y := (r.position.y + MY) * T + inset; var w := r.size.x * T - inset * 2; var h := r.size.y * T - inset * 2
	box(ground, x, y, w, h, c("6e2727"))
	for b in h:
		for a in w:
			var u := posmod(x + a, 24) - 12; var v := posmod(y + b, 24) - 12; var d := absi(u) + absi(v)
			if d == 7: dot(ground, x + a, y + b, c("9e4539"))
			elif d < 2: dot(ground, x + a, y + b, c("f9c22b"))

func belt(i: int, j: int) -> bool: return at(i, j) == World.BELT_E or at(i, j) == World.BELT_W

## A frozen puddle: glassy blue, a bright rim of frost, and long slanting glints.
func _sheet(i: int, j: int) -> void:
	var x := (i + MX) * T; var y := (j + MY) * T
	box(ground, x, y, T, T, c("8fd3ff"))
	for b in T:
		for a in T:
			# Glints run across tile borders, so a big sheet reads as one piece.
			var k := (x + a) * 2 + (y + b) * 3 + int(sin((y + b) * 0.21) * 5.0)
			var m := posmod(k, 97)
			if m < 7: dot(ground, x + a, y + b, c("ffffff"))
			elif m > 40 and m < 44: dot(ground, x + a, y + b, c("c7dcd0"))
			elif posmod(k + 31, 173) < 16: dot(ground, x + a, y + b, c("4d9be6"))
	var ice := func(a: int, b: int) -> bool: return at(a, b) == World.ICE
	for a in T:
		var n := 2 + (a * 5 + i * 3) % 3
		if not ice.call(i, j - 1): box(ground, x + a, y, 1, n, c("ffffff")); dot(ground, x + a, y + n, c("4d9be6"))
		if not ice.call(i, j + 1): box(ground, x + a, y + T - n, 1, n, c("ffffff")); dot(ground, x + a, y + T - n - 1, c("c7dcd0"))
		if not ice.call(i - 1, j): box(ground, x, y + a, n, 1, c("ffffff")); dot(ground, x + n, y + a, c("4d9be6"))
		if not ice.call(i + 1, j): box(ground, x + T - n, y + a, n, 1, c("ffffff")); dot(ground, x + T - n - 1, y + a, c("c7dcd0"))

## A conveyor tile: still rails, and a ribbed rubber belt with arrows that the shader scrolls along.
func _belt(i: int, j: int) -> void:
	var x := (i + MX) * T; var y := (j + MY) * T; var east := at(i, j) == World.BELT_E
	var top_rail := not belt(i, j - 1); var low_rail := not belt(i, j + 1); var a := EAST if east else WEST
	for b in T:
		for k in T:
			var col := c("3e3546")
			if k % 8 == 0: col = c("2e222f")
			elif k % 8 == 1: col = c("625565")
			var d := absi(b - 12); var tip := 15 - d if east else 8 + d
			if d < 6 and (k == tip or k == (tip - 1 if east else tip + 1)): col = c("f9c22b")
			ground.set_pixel(x + k, y + b, Color(col, a))
	if top_rail: box(ground, x, y, T, 1, c("2e222f")); box(ground, x, y + 1, T, 2, c("e6904e")); box(ground, x, y + 3, T, 1, c("9e4539"))
	if low_rail: box(ground, x, y + T - 4, T, 1, c("fbb954")); box(ground, x, y + T - 3, T, 2, c("cd683d")); box(ground, x, y + T - 1, T, 1, c("2e222f"))
	if belt(i - 1, j) and belt(i + 1, j): return
	for e: Array in [[i - 1, x], [i + 1, x + T - 3]]: if not belt(e[0], j): box(ground, e[1], y + 1, 3, T - 2, c("cd683d")); box(ground, e[1] + 1, y + 2, 1, T - 4, c("fbb954"))

func _rivets(x: int, y: int) -> void:
	for q: Vector2i in [Vector2i(3, 3), Vector2i(19, 3), Vector2i(3, 18), Vector2i(19, 18)]: box(ground, x + q.x, y + q.y, 2, 2, c("2e222f")); dot(ground, x + q.x, y + q.y, c("fbb954"))

func _grate(i: int, j: int) -> void:
	var x := (i + MX) * T; var y := (j + MY) * T; var s: Array = look.slab
	box(ground, x + 1, y + 1, T - 2, T - 2, c(s[1])); box(ground, x + 1, y + 1, T - 2, 1, c(s[2])); box(ground, x + 1, y + 1, 1, T - 2, c(s[2]))
	for q in 4:
		var a := x + 4 + 11 * (q % 2); var b := y + 4 + 11 * (q / 2)
		box(ground, a, b, 5, 5, c("2e222f")); box(ground, a, b + 5, 5, 1, c(s[2])); box(ground, a - 1, b, 1, 5, c(s[0]))

func _pit(i: int, j: int) -> void:
	var x := (i + MX) * T; var y := (j + MY) * T; var p: Array = look.pit; var rock: Array = look.rock; var s: Array = look.slab
	var wet: bool = look.has("liquid")
	box(ground, x, y, T, T, Color(c(p[0]), 0.2) if wet else c("2e222f"))
	var north := not gap(i, j - 1); var south := not gap(i, j + 1); var west := not gap(i - 1, j); var east := not gap(i + 1, j)
	if not wet and rng.randf() < 0.5: for k in 2: box(ground, x + rng.randi_range(3, 18), y + rng.randi_range(10, 20), rng.randi_range(2, 4), 1, c(p[1]))
	if north:
		# The near cliff: strata falling away into the dark.
		var deep := 7 if wet else 13
		for a in T:
			var n := deep + (a * 7 + i * 5) % 3 - 1
			for b in n: dot(ground, x + a, y + b, c(rock[0 if b < 3 else 1 if b < 8 else 2]))
		for k in 3: var a := x + rng.randi_range(1, T - 6); var b := y + rng.randi_range(2, 6); box(ground, a, b, rng.randi_range(3, 5), 1, c(rock[1]))
		box(ground, x, y, T, 1, c(s[1])); box(ground, x, y + 1, T, 1, c(s[0]))
		if wet: for a in T: if (a + i) % 5 < 3: dot(ground, x + a, y + deep + 2, c(p[2]))
	if west: box(ground, x, y, 2, T, c(rock[1])); box(ground, x, y, 1, T, c(s[0]))
	if east: box(ground, x + T - 2, y, 2, T, c(rock[1])); box(ground, x + T - 1, y, 1, T, c(s[0]))
	if south: box(ground, x, y + T - 1, T, 1, c(s[0]))
	if south and wet: box(ground, x + 1, y + T - 2, T - 2, 1, c(rock[1]))

## The pond: round its corners and give it reeds and lily pads.
func _pond() -> void:
	var t: Array = look.top
	for j in World.H:
		for i in World.W:
			if not gap(i, j): continue
			var x := (i + MX) * T; var y := (j + MY) * T
			for k: Array in [[-1, -1, x, y], [1, -1, x + T - 1, y], [-1, 1, x, y + T - 1], [1, 1, x + T - 1, y + T - 1]]:
				if gap(i + k[0], j) or gap(i, j + k[1]): continue
				for b in 9:
					for a in 9:
						if Vector2(9 - a, 9 - b).length() > 9.6: ground.set_pixel(k[2] - a * k[0], k[3] - b * k[1], c(t[2]))
						elif Vector2(9 - a, 9 - b).length() > 8.4: ground.set_pixel(k[2] - a * k[0], k[3] - b * k[1], c("7a3045"))
			if rng.randf() < 0.6:
				var a := x + rng.randi_range(5, 15); var b := y + rng.randi_range(12, 19)
				box(ground, a, b, 6, 3, c("239063")); box(ground, a + 1, b - 1, 4, 1, c("1ebc73")); box(ground, a + 1, b, 3, 1, c("91db69")); dot(ground, a + 3, b - 1, c("ed8099"))

## What grows on each floor, creeping in from walls, joints and ledges.
func _growth() -> void:
	var m: Array = look.moss; var lava: bool = look.has("liquid"); var spore: bool = look.moss[0] == "0b5e65"
	for n in 60:
		var i := rng.randi_range(1, World.W - 2); var j := rng.randi_range(1, World.H - 2)
		if gap(i, j) or wall(i, j) or at(i, j) in [World.SPIKE, World.ICE, World.BELT_E, World.BELT_W]: continue
		var near := wall(i - 1, j) or wall(i + 1, j) or wall(i, j - 1) or wall(i, j + 1) or gap(i, j - 1) or gap(i, j + 1)
		if not near and rng.randf() < 0.75: continue
		var x := (i + MX) * T + rng.randi_range(5, 17); var y := (j + MY) * T + rng.randi_range(6, 18)
		if look.has("shore"):
			# Rock pools left by the last wave, and whatever it dropped.
			if n % 3 == 0: for k in rng.randi_range(2, 3): _blob(ground, x + rng.randi_range(-5, 5), y + rng.randi_range(-2, 2), rng.randi_range(4, 7), rng.randi_range(2, 3), m)
			elif n % 3 == 1: box(ground, x, y, 4, 2, c("f68181")); box(ground, x + 1, y - 1, 2, 1, c("fdcbb0")); dot(ground, x, y + 2, c(look.slab[1]))
			else: _tuft(ground, x, y, c("0b5e65"), c("0eaf9b"))
		elif look.has("manor"):
			# Cobwebs in the corners and the odd fallen petal.
			if n % 2 == 0: _flower(ground, x, y)
			else: for k in 5: dot(ground, x + k, y + k / 2, c("9babb2")); dot(ground, x + k / 2, y + k, c("9babb2"))
		elif look.has("frost"):
			# Drifts of snow in the corners and along the joints.
			for k in rng.randi_range(2, 4): _blob(ground, x + rng.randi_range(-7, 7), y + rng.randi_range(-3, 3), rng.randi_range(3, 7), rng.randi_range(2, 3), ["9babb2", "ffffff", "ffffff"])
		elif look.has("works"):
			# Riveted plates, and verdigris weeping from the joints.
			if n % 2 == 0: _rivets((i + MX) * T, (j + MY) * T)
			else: for k in rng.randi_range(1, 2): _blob(ground, x + rng.randi_range(-6, 6), y + rng.randi_range(-3, 3), rng.randi_range(2, 4), rng.randi_range(1, 3), m)
		elif lava:
			if n % 3 == 0: _vein(x, y, m)
		elif spore:
			for k in rng.randi_range(1, 3): _shroom(x + k * 6 - 6, y + rng.randi_range(-3, 3), m)
		else:
			# Moss is several small clumps leaning together, with blades on top.
			for k in rng.randi_range(2, 4): _blob(ground, x + rng.randi_range(-6, 6), y + rng.randi_range(-3, 3), rng.randi_range(3, 5), rng.randi_range(2, 4), m)
			_tuft(ground, x - 2, y - 2, c(m[0]), c(m[2]))
			if rng.randf() < 0.3: _flower(ground, x + rng.randi_range(-3, 3), y - 3)

## A crack with fire under it.
func _vein(x: int, y: int, m: Array) -> void:
	for arm in rng.randi_range(2, 3):
		var a := float(x); var b := float(y); var way := rng.randf() * TAU
		for k in rng.randi_range(5, 11):
			var px := roundi(a); var py := roundi(b)
			for q: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
				if not gap(int(px / T) - MX, int(py / T) - MY): dot(ground, px + q.x, py + q.y, c(m[0]))
			if not gap(int(px / T) - MX, int(py / T) - MY): dot(ground, px, py, c(m[2]) if k < 5 else c(m[1]))
			way += rng.randf_range(-0.7, 0.7); a += cos(way); b += sin(way) * 0.8

func _shroom(x: int, y: int, m: Array) -> void:
	box(ground, x + 2, y, 2, 3, c("eaaded")); box(ground, x + 3, y, 1, 3, c("a884f3")); box(ground, x + 1, y + 3, 4, 1, c(look.slab[1]))
	box(ground, x + 1, y - 3, 4, 1, c(m[2])); box(ground, x, y - 2, 6, 2, c(m[2])); box(ground, x, y - 1, 6, 1, c(m[1])); dot(ground, x + 1, y - 2, c("8ff8e2")); dot(ground, x + 4, y - 3, c("8ff8e2"))

func _blob(img: Image, x: int, y: int, rx: int, ry: int, m: Array) -> void:
	for b in range(-ry, ry + 1):
		for a in range(-rx, rx + 1):
			var d := pow(a / float(rx), 2) + pow(b / float(ry), 2) + rng.randf_range(-0.2, 0.2)
			if d > 1.0: continue
			var px := x + a; var py := y + b
			if px < 0 or py < 0 or px >= img.get_width() or py >= img.get_height(): continue
			var was := img.get_pixel(px, py)
			if was.a < 0.9 or was.is_equal_approx(c("2e222f")): continue
			img.set_pixel(px, py, c(m[2] if b < 0 and d < 0.5 and (a + b) % 2 == 0 else m[0] if b >= ry - 1 or d > 0.82 else m[1]))

func _tuft(img: Image, x: int, y: int, dark: Color, lit: Color) -> void:
	for q: Vector2i in [Vector2i(0, 0), Vector2i(2, -1), Vector2i(4, 0)]: dot(img, x + q.x, y + q.y, lit); dot(img, x + q.x, y + q.y + 1, dark)
	dot(img, x + 1, y + 1, dark); dot(img, x + 3, y + 1, dark); dot(img, x + 2, y - 2, lit)

func _flower(img: Image, x: int, y: int) -> void:
	var col := c(any(look.flowers))
	for q: Vector2i in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1)]: dot(img, x + q.x, y + q.y, col)
	dot(img, x, y, c("f9c22b") if col != c("f9c22b") else c("ffffff"))

# --- the village --------------------------------------------------------------------------------------------------
func road(px: float, py: float) -> bool:
	var u := px / T - MX; var v := py / T - MY
	var wob := sin(px * 0.21) * 1.3 + sin(px * 0.083 + 2.0) * 1.8; var wob2 := sin(py * 0.19) * 1.2 + sin(py * 0.071) * 1.8
	var lane := Vector2(maxf(0.0, absf(u - 11.0) - 8.4), (v - 5.0) * 1.05).length() < 1.0 + wob / T
	return (absf(u - 11.0) < 1.5 + wob2 / T and v < 10.1 and v > 0.9) or lane or Vector2(u - 11.0, (v - 9.6) * 1.1).length() < 2.7 + sin(atan2(v - 9.6, u - 11.0) * 7.0) * 0.08

func _meadow() -> void:
	var t: Array = look.top; var s: Array = look.slab
	ground.fill(c(t[2]))
	# Mown patches in the next shade, with ragged edges.
	var cloud := _cloud(0.022, 3); var pale := c(t[3]); var wood_c := c(t[1]); var wide := COLS * T; var high := ROWS * T
	for y in high:
		for x in wide:
			var v := (cloud[y * wide + x] - 128) / 128.0
			# Beyond the hedge line the wood begins: darker ground with a ragged edge.
			var out := maxi(maxi(MX * T + 14 - x, x - (MX + World.W) * T + 14), maxi(MY * T + 12 - y, y - (MY + World.H) * T + 14)) + v * 40.0
			if out > 0.0:
				if out > 6.0 or (x + y) & 1 == 0: ground.set_pixel(x, y, wood_c)
			elif v > 0.21 and (v > 0.27 or (x + y) & 1 == 0): ground.set_pixel(x, y, pale)
	# Tufts grow in clumps, with bare grass between.
	for n in 90:
		var x := rng.randi_range(8, COLS * T - 30); var y := rng.randi_range(8, ROWS * T - 16)
		var wood := ground.get_pixel(x, y).is_equal_approx(c(t[1]))
		for k in rng.randi_range(1, 5): _tuft(ground, x + rng.randi_range(-10, 14), y + rng.randi_range(-5, 7), c(t[0] if wood else t[1]), c(t[2] if wood else t[3]))
	for n in 70: _flower(ground, rng.randi_range(2, COLS * T - 3), rng.randi_range(2, ROWS * T - 3))
	# Work the road out once, then dress its edges.
	var way := PackedByteArray(); way.resize(wide * high)
	for y in range(MY * T, high - MY * T):
		for x in range(MX * T, wide - MX * T): if road(x, y): way[y * wide + x] = 1
	var sand := c(s[2]); var lit := c(s[3])
	for y in range(MY * T, high - MY * T):
		for x in range(MX * T, wide - MX * T):
			var k := y * wide + x
			if not way[k]: continue
			if not way[k - wide * 2]: ground.set_pixel(x, y, wood_c if not way[k - wide] else c(s[0]))
			elif not way[k - 1] or not way[k + 1]: ground.set_pixel(x, y, c(s[1]))
			else: ground.set_pixel(x, y, sand if way[k + wide * 2] else lit)
	for n in 520:
		var x := rng.randi_range(0, COLS * T - 5); var y := rng.randi_range(0, ROWS * T - 3)
		if not (road(x - 2, y - 3) and road(x + 6, y + 3)): continue
		if n % 4 == 0: box(ground, x, y, 4, 2, c(s[3])); box(ground, x + 1, y + 2, 3, 1, c(s[1])); dot(ground, x + 1, y, c(s[4]))
		elif n % 4 == 1: box(ground, x, y, 2, 1, c(s[1]))
		else: dot(ground, x, y, c(s[3])); dot(ground, x + 1, y + 1, c(s[1]))

func _patch(img: Image, x: int, y: int, rx: int, ry: int, col: Color, keep: float) -> void:
	for b in range(-ry, ry + 1):
		for a in range(-rx, rx + 1):
			var d := pow(a / float(rx), 2) + pow(b / float(ry), 2)
			if d < keep or (d < 1.0 and (a + b) % 2 == 0): dot(img, x + a, y + b, col)

# --- walls --------------------------------------------------------------------------------------------------------
func _tops() -> void:
	var t: Array = look.top
	top.fill(c(t[1] if not town else t[2]))
	for n in 90: _patch(top, rng.randi_range(0, COLS * T), rng.randi_range(0, ROWS * T), rng.randi_range(7, 20), rng.randi_range(5, 11), c(t[2]), 0.8)
	if look.has("manor"):
		# Polished boards instead of grass.
		for y in range(0, ROWS * T, 8): box(top, 0, y, COLS * T, 1, c(t[0])); for k in 14: box(top, rng.randi_range(0, COLS * T), y, 1, 8, c(t[0]))
	else: for n in 380: _tuft(top, rng.randi_range(0, COLS * T - 6), rng.randi_range(3, ROWS * T - 3), c(t[0]), c(t[3]))
	if not look.has("manor"): for n in 44: _flower(top, rng.randi_range(2, COLS * T - 3), rng.randi_range(2, ROWS * T - 3))
	if town: return
	_murk()
	for j in range(-MY, World.H + MY):
		for i in range(-MX, World.W + MX):
			if at(i, j) != World.WALL: continue
			var x := (i + MX) * T; var y := (j + MY) * T
			# A bright, ragged lip wherever the ground falls away to the floor.
			if not wall(i, j + 1) and j < World.H - 1:
				for a in T:
					var n := 3 + (a * 5 + i * 3) % 3
					for b in n: dot(top, x + a, y + T - 1 - b, c(t[2] if b < n - 1 else t[3]))
			if not wall(i, j - 1) and j > 0: box(top, x, y, T, 1, c(t[4])); box(top, x, y + 1, T, 1, c(t[3]))
			if not wall(i + 1, j) and i < World.W - 1: box(top, x + T - 1, y, 1, T, c(t[0])); box(top, x + T - 2, y, 1, T, c(t[3]))
			if not wall(i - 1, j) and i > 0: box(top, x, y, 1, T, c(t[3])); box(top, x + 1, y, 1, T, c(t[2]))

## Loose rock that a bomb can open: top and face for each block.
func _cracked() -> void:
	var s: Array = look.slab
	for j in World.H:
		for i in World.W:
			if at(i, j) != World.CRACK: continue
			var x := (i + MX) * T
			for f: Array in [[top, (j + MY) * T, T], [face, (j + MY) * FACE, FACE]]:
				var y: int = f[1]; var h: int = f[2]; var up: bool = h == T
				box(f[0], x, y, T, h, c("4c3e24")); box(f[0], x + 1, y + 1, T - 2, h - 2, c("cd683d" if up else "9e4539"))
				box(f[0], x + 1, y + 1, T - 2, 1, c("fbb954" if up else "cd683d")); box(f[0], x + 1, y + 1, 1, h - 2, c("e6904e" if up else "cd683d"))
				for k in 3:
					var a := x + rng.randi_range(6, 17); var b := y + 2
					while b < y + h - 2: dot(f[0], a, b, c("4c3e24")); dot(f[0], a + 1, b, c("e6904e" if up else "cd683d")); b += 1; a = clampi(a + rng.randi_range(-1, 1), x + 2, x + T - 4)

static func plank() -> Image:
	var img := Image.create(T, T, false, Image.FORMAT_RGBA8); img.fill(Color("4c3e24"))
	for k in 4:
		var y := k * 6
		img.fill_rect(Rect2i(0, y, T, 5), Color("cd683d")); img.fill_rect(Rect2i(0, y, T, 1), Color("e6904e")); img.fill_rect(Rect2i(0, y + 4, T, 1), Color("9e4539"))
		img.fill_rect(Rect2i(4 + k * 3, y + 2, 7, 1), Color("9e4539"))
		for x: int in [2, 21]: img.set_pixel(x, y + 2, Color("4c3e24"))
	return img

## Everything far from the room sinks into darkness, in ragged dithered steps.
func _murk() -> void:
	var t: Array = look.top; var cloud := _cloud(0.045); var ink := c("2e222f"); var deep := c(t[0])
	var x0 := MX * T; var x1 := (MX + World.W) * T; var y0 := MY * T; var y1 := (MY + World.H) * T
	for y in ROWS * T:
		var inside := y >= y0 + 12 and y < y1 - 6; var dy := maxi(y0 - y, y - y1); var row := y * COLS * T; var x := 0
		while x < COLS * T:
			if inside and x == x0 + 12: x = x1 - 12
			var step := (maxi(maxi(x0 - x, x - x1), dy) + cloud[row + x] * 0.125 - 12.0) / 11.0 + (0.5 if (x + y) & 1 else 0.0)
			if step >= 5.0: top.set_pixel(x, y, ink)
			elif step >= 3.0: top.set_pixel(x, y, deep)
			x += 1

## Striped paper over dark panelling, with a gilt rail between.
func _wallpaper() -> void:
	for r in ROWS:
		var y := r * FACE
		for x in range(0, COLS * T, 12):
			box(face, x, y, 6, 10, c("831c5d")); box(face, x + 6, y, 6, 10, c("6b3e75")); box(face, x + 2, y + 3, 2, 3, c("c32454")); dot(face, x + 8, y + 6, c("905ea9"))
			box(face, x, y + 11, 12, 5, c("6e2727")); box(face, x + 1, y + 12, 10, 1, c("9e4539")); box(face, x + 11, y + 11, 1, 5, c("2e222f"))
		box(face, 0, y, COLS * T, 1, c("9e4539")); box(face, 0, y + 1, COLS * T, 1, c("45293f")); box(face, 0, y + 10, COLS * T, 1, c("f9c22b")); box(face, 0, y + 15, COLS * T, 1, c("2e222f"))

func _faces() -> void:
	var f: Array = look.face; var t: Array = look.top
	face.fill(c(f[0]))
	if look.has("manor"): _wallpaper(); return
	for r in ROWS:
		var y := r * FACE
		for row in 3:
			var x := -rng.randi_range(0, 8)
			while x < COLS * T:
				var w := rng.randi_range(8, 14); var b := y + 1 + row * 5
				var col := c(f[2]) if rng.randf() < 0.78 else c(f[1])
				var a := maxi(0, x)
				if x + w - 1 > a:
					box(face, a, b, x + w - 1 - a, 4, col); box(face, a, b, x + w - 1 - a, 1, c(f[3]) if col == c(f[2]) else c(f[2])); box(face, a, b + 3, x + w - 1 - a, 1, c(f[1]) if col == c(f[2]) else c(f[0]))
				x += w
		# Grass hanging over the edge, and a dark foot.
		for a in COLS * T:
			var n := 1 + (a * 7 + r * 11 + (a / 5) * 3) % 4
			for b in n: dot(face, a, y + b, c(t[1] if b == n - 1 else t[2]))
			dot(face, a, y + FACE - 1, c(f[0]))
