class_name Pads extends RefCounted
## Who is holding what. A "device" is a controller (0..n) or one half of the keyboard (LEFT_KEYS / RIGHT_KEYS).
const LEFT_KEYS := -2
const RIGHT_KEYS := -3
const KEYS := {
	LEFT_KEYS: {left = KEY_A, right = KEY_D, up = KEY_W, down = KEY_S, attack = [KEY_F], skill = [KEY_R], dodge = [KEY_SPACE, KEY_SHIFT], grab = [KEY_G, KEY_E]},
	RIGHT_KEYS: {left = KEY_LEFT, right = KEY_RIGHT, up = KEY_UP, down = KEY_DOWN, attack = [KEY_PERIOD, KEY_KP_1], skill = [KEY_L, KEY_KP_3], dodge = [KEY_COMMA, KEY_KP_0], grab = [KEY_SLASH, KEY_KP_2]},
}

## slot -> device
var seats := {}

static func label(device: int) -> String:
	return "WASD" if device == LEFT_KEYS else "Arrows" if device == RIGHT_KEYS else "Pad %d" % (device + 1)

static func hint(device: int, act: StringName) -> String:
	if device == LEFT_KEYS: return {&"attack": "F", &"skill": "R", &"dodge": "Space", &"grab": "G"}[act]
	if device == RIGHT_KEYS: return {&"attack": ".", &"skill": "L", &"dodge": ",", &"grab": "/"}[act]
	var name := Input.get_joy_name(device).to_lower()
	if "ps" in name or "dual" in name or "sony" in name: return {&"attack": "□", &"skill": "△", &"dodge": "✕", &"grab": "○"}[act]
	if "nintendo" in name or "switch" in name or "joy-con" in name: return {&"attack": "Y", &"skill": "X", &"dodge": "B", &"grab": "A"}[act]
	return {&"attack": "X", &"skill": "Y", &"dodge": "A", &"grab": "B"}[act]

func devices() -> Array[int]:
	var l: Array[int] = [LEFT_KEYS, RIGHT_KEYS]
	l.append_array(Input.get_connected_joypads())
	return l

func slot_of(device: int) -> int:
	for s: int in seats: if seats[s] == device: return s
	return -1

static func read(device: int) -> HeroInput:
	var i := HeroInput.new()
	if KEYS.has(device):
		var k: Dictionary = KEYS[device]
		var on := func(c: Key) -> float: return 1.0 if Input.is_physical_key_pressed(c) else 0.0
		i.move = Vector2(on.call(k.right) - on.call(k.left), on.call(k.down) - on.call(k.up))
		for b: StringName in [&"attack", &"skill", &"dodge", &"grab"]: i.set(b, k[b].any(func(c: Key) -> bool: return Input.is_physical_key_pressed(c)))
		return i
	i.move = Vector2(Input.get_joy_axis(device, JOY_AXIS_LEFT_X), Input.get_joy_axis(device, JOY_AXIS_LEFT_Y))
	var pad := Vector2(float(Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_RIGHT)) - float(Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_LEFT)), float(Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_DOWN)) - float(Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_UP)))
	if pad: i.move = pad
	i.attack = Input.is_joy_button_pressed(device, JOY_BUTTON_X) or Input.get_joy_axis(device, JOY_AXIS_TRIGGER_RIGHT) > 0.4
	i.skill = Input.is_joy_button_pressed(device, JOY_BUTTON_Y) or Input.is_joy_button_pressed(device, JOY_BUTTON_RIGHT_SHOULDER)
	i.dodge = Input.is_joy_button_pressed(device, JOY_BUTTON_A) or Input.get_joy_axis(device, JOY_AXIS_TRIGGER_LEFT) > 0.4
	i.grab = Input.is_joy_button_pressed(device, JOY_BUTTON_B) or Input.is_joy_button_pressed(device, JOY_BUTTON_LEFT_SHOULDER)
	return i

func rumble(slot: int, weak: float, strong: float, secs: float) -> void:
	var d: int = seats.get(slot, -9)
	if d >= 0: Input.start_joy_vibration(d, weak, strong, secs)
