class_name Hero extends Ent
var slot := 0
var kind := &"knight"
var bot := false
var hp := 10
var max_hp := 10
var stamina := 100.0
var max_stamina := 100.0
var winded := false
var regen_wait := 0.0
## normal, attack, skill, dodge, held, thrown, fall, hurt, iced, pinched, ghost
var state := &"normal"
var t := 0.0
var dur := 0.0
var did_hit := false
var combo := 0
var combo_wait := 0.0
var iframes := 1.5
var stop := 0.0
var carry: Ent = null
var grab_cd := 0.0
## While this runs nobody may pick this hero up. It never stops them grabbing things themselves.
var lift_cd := 0.0
## Seconds left inside the titan's mouth.
var gulp := 0.0
var gulper: Foe = null
## Seconds left inside a block of ice. Mash out, or have a friend break it. An iced friend is the best thing in the game to throw.
var ice := 0.0
## The crab holding this hero, how much longer, and how long until another may try.
var pincher: Foe = null
var pinch := 0.0
var pinch_cd := 0.0
## Seconds of a Bard's good cheer left: quicker feet, quicker hands, quicker breath.
var pep := 0.0
## Seconds until a Bard has tuned up for the next power chord.
var chord_cd := 0.0
var strikes := 0
var cookie_cd := 0.0
var whistle_cd := 0.0
var quilt_floor := -1
var ghost_cd := 0.0
var buf := &""
var buf_t := 0.0
var inp := HeroInput.new()
var prev := HeroInput.new()
var safe := Vector2(11, 6.5)
var relics: Array[StringName] = []
var prompt := ""
var kick := Vector2.ZERO
var kill_count := 0
var held_atk := 0.0
var pour := 0.0
var stats := new_stats()

static func new_stats() -> Dictionary:
	return {kills = 0, damage = 0.0, friends = 0, thrown = 0, pots = 0, gems = 0, deaths = 0, pits = 0, revives = 0, bowled = 0, combos = 0, boos = 0}

func has(relic: StringName) -> bool:
	return relics.has(relic)

func alive() -> bool:
	return state != &"ghost"

func targetable() -> bool:
	return state != &"ghost" and state != &"fall"
