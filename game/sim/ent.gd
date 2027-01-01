class_name Ent extends RefCounted
## Anything with a position that can be picked up and thrown. Positions are in tiles; z is height.
enum { HERO, FOE, THING }
var id := 0
var cls := THING
var pos := Vector2.ZERO
var z := 0.0
var vel := Vector2.ZERO
var vz := 0.0
var r := 0.4
var face := PI / 2
var held_by: Hero = null
var air := false
var thrower: Hero = null
var air_hits := {}
## Foes knocked over by the current flight.
var bowled := 0
## Extra bounces used up in the current flight.
var hops := 0
## Velocity carried along on ice.
var glide := Vector2.ZERO
## Seconds of being washed along by a wave, and which way.
var surge := 0.0
var surge_to := Vector2.ZERO
var dead := false
