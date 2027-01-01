class_name Foe extends Ent
var kind := &"slime"
var boss := false
var hp := 1.0
var max_hp := 1.0
## spawn, idle, move, windup, attack, windup2, attack2, stun, frozen, held, thrown, dead
var state := &"spawn"
var t := 0.0
var dur := 0.0
var cd := 1.0
var target := -1
var flash := 0.0
var stop := 0.0
var kick := Vector2.ZERO
var aim := 0.0
var burn := 0
var burn_t := 0.0
var fuse := 0.0
var did_hit := false
var think := 0.0
var wander := 0.0
var n := 0
var raged := false
## A golden champion: bigger, tougher, richer.
var champ := false
## Bashful ghosts stay hidden a little after the last look.
var shy := 0.0
## They can only stand so much hiding: for this long they forget to be shy.
var bold := 0.0
## Came out of a mirror in the middle of a lunge, and has to take aim again. Once per lunge.
var glass := false
## A clockwork twin that has stopped and waits to be rewound.
var down := false
var goal := Vector2.ZERO
var last_hit: Hero = null

func enter(s: StringName, d := 0.0) -> void:
	state = s; t = 0.0; dur = d; did_hit = false

func active() -> bool:
	return state != &"dead" and state != &"spawn" and not down

func busy() -> bool:
	return state == &"windup" or state == &"attack" or state == &"windup2" or state == &"attack2" or state == &"rewind"
