class_name Palette
## The 64 colours every finished pixel lands on: Resurrect 64 by Kerrie Lake.
const HEX := "2e222f 3e3546 625565 966c6c ab947a 694f62 7f708a 9babb2 c7dcd0 ffffff 6e2727 b33831 ea4f36 f57d4a ae2334 e83b3b fb6b1d f79617 f9c22b 7a3045 9e4539 cd683d e6904e fbb954 4c3e24 676633 a2a947 d5e04b fbff86 165a4c 239063 1ebc73 91db69 cddf6c 313638 374e4a 547e64 92a984 b2ba90 0b5e65 0b8a8f 0eaf9b 30e1b9 8ff8e2 323353 484a77 4d65b4 4d9be6 8fd3ff 45293f 6b3e75 905ea9 a884f3 eaaded 753c54 a24b6f cf657f ed8099 831c5d c32454 f04f78 f68181 fca790 fdcbb0"
const INK := Color("2e222f")

static func colors() -> PackedColorArray:
	var out := PackedColorArray()
	for h in HEX.split(" "): out.append(Color(h))
	return out

static var _near := {}
static func near(c: Color) -> Color:
	if _near.has(c): return _near[c]
	var a := oklab(c); var best := c; var bd := 1e9
	for q in colors():
		var d := oklab(q).distance_squared_to(a)
		if d < bd: bd = d; best = q
	_near[c] = best
	return best

## 32x32x32 nearest-colour table laid out as a 1024x32 strip: red across, green down, blue by block.
static func table() -> ImageTexture:
	var cs := colors(); var lab: Array[Vector3] = []
	for c in cs: lab.append(oklab(c))
	var img := Image.create(1024, 32, false, Image.FORMAT_RGB8)
	for b in 32:
		for g in 32:
			for r in 32:
				var p := oklab(Color(r / 31.0, g / 31.0, b / 31.0)); var best := 0; var bd := 1e9
				for i in 64:
					var d := (lab[i] - p) * Vector3(1.0, 1.7, 1.7)
					var l := d.length_squared()
					if l < bd: bd = l; best = i
				img.set_pixel(b * 32 + r, g, cs[best])
	return ImageTexture.create_from_image(img)

static func oklab(c: Color) -> Vector3:
	var s := c.srgb_to_linear()
	var l := pow(0.4122 * s.r + 0.5363 * s.g + 0.0515 * s.b, 1 / 3.0)
	var m := pow(0.2119 * s.r + 0.6807 * s.g + 0.1074 * s.b, 1 / 3.0)
	var t := pow(0.0883 * s.r + 0.2817 * s.g + 0.6300 * s.b, 1 / 3.0)
	return Vector3(0.2105 * l + 0.7936 * m - 0.0041 * t, 1.978 * l - 2.4286 * m + 0.4506 * t, 0.0259 * l + 0.7828 * m - 0.8087 * t)
