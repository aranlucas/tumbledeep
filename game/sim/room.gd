class_name Room extends RefCounted
var id := 0
var cell := Vector2i.ZERO
var type := &"fight"
var tpl := &""
var grid := PackedByteArray()
var things: Array[Thing] = []
var pickups: Array[Dictionary] = []
## {dir, to, locked}
var doors: Array[Dictionary] = []
var cleared := false
var visited := false
var open := false
var waves := 1
var mix: Array = []

## The key is still in its chest here.
func owes_key() -> bool:
	return things.any(func(o: Thing) -> bool: return o.kind == &"chest" and o.data == &"key" and not o.on)
