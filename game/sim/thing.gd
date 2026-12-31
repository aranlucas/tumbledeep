class_name Thing extends Ent
## Pots, bombs, plants, skulls, chests, altars, plates, gongs, braziers, pedestals, plots, stands, dummies, chickens, stairs.
var kind := &"pot"
var t := 0.0
var on := false
var solid := true
## Depends on kind: chest contents, relic, building, hero class.
var data := &""
## Depends on kind: gems poured into a plot, or the slot a skull belongs to.
var n := 0
