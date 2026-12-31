class_name HeroInput extends RefCounted
## One tick of a player's stick and four buttons.
var move := Vector2.ZERO
var attack := false
var skill := false
var dodge := false
var grab := false

func copy_from(o: HeroInput) -> void:
	move = o.move; attack = o.attack; skill = o.skill; dodge = o.dodge; grab = o.grab
