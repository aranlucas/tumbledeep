class_name GameData
## Every tuning number that is not part of a specific behaviour lives here.
const HEROES := {
	&"knight": {name = "Knight", blurb = "Wide combo. Leap slam.", cost = 9.0, skill = 34.0, speed = 5.5, tempo = [0.25, 0.25, 0.42]},
	&"ranger": {name = "Ranger", blurb = "Arrows. Piercing volley.", cost = 9.0, skill = 34.0, speed = 5.7, tempo = [0.3, 0.3, 0.42]},
	&"mage": {name = "Mage", blurb = "Seeking sparks. Frost burst.", cost = 9.0, skill = 38.0, speed = 5.4, tempo = [0.31, 0.31, 0.44]},
	&"reaper": {name = "Reaper", blurb = "Huge scythe. Drags foes in.", cost = 13.0, skill = 34.0, speed = 5.5, tempo = [0.42, 0.42, 0.55]},
}
const HERO_ORDER: Array[StringName] = [&"knight", &"ranger", &"mage", &"reaper"]
const PLAYER_COLORS: Array[Color] = [Color("e83b3b"), Color("4d9be6"), Color("f9c22b"), Color("1ebc73")]

const FOES := {
	&"slime": {hp = 5, r = 0.42, speed = 2.1, dmg = 1, windup = 0.5, cost = 1.0, gems = 1},
	&"skeleton": {hp = 9, r = 0.42, speed = 2.4, dmg = 1, windup = 0.55, cost = 2.0, gems = 2},
	&"archer": {hp = 6, r = 0.4, speed = 2.2, dmg = 1, windup = 0.8, cost = 2.0, gems = 2},
	&"bat": {hp = 3, r = 0.36, speed = 3.5, dmg = 1, windup = 0.45, cost = 1.0, gems = 1},
	&"spitter": {hp = 9, r = 0.45, speed = 0.0, dmg = 1, windup = 0.65, cost = 2.0, gems = 2},
	&"boar": {hp = 15, r = 0.6, speed = 2.3, dmg = 2, windup = 0.8, cost = 3.0, gems = 4},
	&"bombug": {hp = 4, r = 0.42, speed = 2.7, dmg = 1, windup = 0.6, cost = 2.0, gems = 1},
	&"penguin": {hp = 9, r = 0.42, speed = 2.3, dmg = 1, windup = 0.65, cost = 2.0, gems = 2},
	&"snowling": {hp = 9, r = 0.45, speed = 1.7, dmg = 1, windup = 0.85, cost = 2.0, gems = 2},
	&"cogling": {hp = 14, r = 0.44, speed = 2.3, dmg = 1, windup = 0.7, cost = 3.0, gems = 3},
	&"kettle": {hp = 12, r = 0.48, speed = 1.6, dmg = 1, windup = 0.9, cost = 3.0, gems = 3},
	&"slimeking": {hp = 210, r = 1.5, speed = 1.6, dmg = 2, windup = 0.85, cost = 0.0, gems = 24},
	&"morel": {hp = 280, r = 1.3, speed = 1.9, dmg = 2, windup = 0.8, cost = 0.0, gems = 32},
	&"yeti": {hp = 300, r = 1.45, speed = 1.8, dmg = 2, windup = 0.85, cost = 0.0, gems = 40},
	&"tick": {hp = 190, r = 1.05, speed = 2.3, dmg = 2, windup = 0.8, cost = 0.0, gems = 35},
	&"tock": {hp = 210, r = 1.05, speed = 1.7, dmg = 2, windup = 0.9, cost = 0.0, gems = 35},
	&"titan": {hp = 340, r = 2.0, speed = 0.0, dmg = 2, windup = 1.15, cost = 0.0, gems = 50},
}
const GRABBABLE: Array[StringName] = [&"slime", &"skeleton", &"archer", &"bat", &"bombug", &"spitter", &"penguin", &"snowling", &"cogling", &"kettle"]
const BOSSES: Array[StringName] = [&"slimeking", &"morel", &"yeti", &"titan", &"tick", &"tock"]
## The last bosses come as a pair: one rewinds the other, so both must be stopped together.
const TWIN := {&"tick": &"tock", &"tock": &"tick"}

## Multipliers by party size (index 0 = solo).
const PARTY_BUDGET := [1.0, 1.8, 2.5, 3.2]
const PARTY_BOSS_HP := [0.8, 1.9, 3.0, 4.0]
const PARTY_FOE_HP := [1.0, 1.08, 1.16, 1.24]

const FLOORS := [
	{name = "Mossy Cellar", song = "floor0", boss = &"slimeking", boss_name = "THE SLIME KING", kinds = [&"slime", &"skeleton", &"bat", &"bombug"], budget = 5.5},
	{name = "Spore Garden", song = "floor1", boss = &"morel", boss_name = "MOTHER MOREL", kinds = [&"slime", &"spitter", &"archer", &"boar", &"bombug", &"bat"], budget = 8.0},
	{name = "Frozen Larder", song = "larder", boss = &"yeti", boss_name = "BIG CHILL", kinds = [&"penguin", &"penguin", &"snowling", &"slime", &"bombug", &"skeleton"], budget = 9.0},
	{name = "Ember Vault", song = "floor2", boss = &"titan", boss_name = "THE HUNGRY TITAN", kinds = [&"skeleton", &"archer", &"boar", &"bombug", &"spitter", &"bat"], budget = 10.0},
	{name = "Clockwork Deep", song = "clockwork", boss = &"twins", cast = [&"tick", &"tock"], boss_name = "TICK AND TOCK", kinds = [&"cogling", &"cogling", &"kettle", &"bombug", &"archer", &"bat"], budget = 11.0},
]

const RELICS := {
	&"feather": {name = "Feather Boots", text = "Dodge costs half, goes farther", color = Color("bfe8ff")},
	&"bowling": {name = "Bowling Belt", text = "When thrown, you hit like a truck", color = Color("ff7a59"), coop = true},
	&"arms": {name = "Big Arms", text = "Throw farther, throw harder", color = Color("ffb35c")},
	&"fang": {name = "Bat Fang", text = "Every 6 kills heals half a heart", color = Color("d05cff")},
	&"crown": {name = "Glass Crown", text = "+45% damage, one heart less", color = Color("8ff0e0")},
	&"soup": {name = "Sharing Soup", text = "Hearts you grab heal everyone", color = Color("ff9ecb"), coop = true},
	&"echo": {name = "Echo Edge", text = "Every third attack fires a wave", color = Color("6fb4ff")},
	&"storm": {name = "Storm Charm", text = "Skills zap three foes", color = Color("ffe75c")},
	&"thorns": {name = "Thorn Cloak", text = "Dodging through foes hurts them", color = Color("7ddc6a")},
	&"magnet": {name = "Gem Magnet", text = "Gems fly to you, worth more", color = Color("ff5c7a")},
	&"bff": {name = "Friendship Band", text = "+35% damage beside a friend", color = Color("ffc3e8"), coop = true},
	&"popcorn": {name = "Popcorn Pots", text = "Pots you throw explode", color = Color("fff1b0")},
	&"spring": {name = "Spring Heels", text = "Friends you throw bounce again", color = Color("9be36a"), coop = true},
	&"ember": {name = "Hot Pepper", text = "One hit in four starts a fire", color = Color("ff6a2e")},
	&"drum": {name = "Drumstick", text = "Beating a foe restores stamina", color = Color("e8a35c")},
	&"quilt": {name = "Lucky Quilt", text = "Survive one deadly hit per floor", color = Color("8fb4ff")},
	&"ladle": {name = "Golden Ladle", text = "Friends you rescue return at full", color = Color("ffd75c"), coop = true},
	&"lungs": {name = "Second Lungs", text = "Stamina returns much faster", color = Color("a6ffcf")},
}

const BUILDINGS := {
	&"smithy": {name = "Smithy", perks = ["+20% damage", "+20% damage", "+20% damage"], costs = [40, 100, 200], npc = "smith"},
	&"clinic": {name = "Clinic", perks = ["+1 heart", "+1 heart", "+1 heart"], costs = [40, 100, 200], npc = "healer"},
	&"dojo": {name = "Dojo", perks = ["+25 stamina", "+25 stamina", "+25 stamina"], costs = [30, 80, 160], npc = "monk"},
	&"tailor": {name = "Tailor", perks = ["Unlock the Reaper", "Skills cost 25% less", "Start with a relic"], costs = [50, 120, 220], npc = "tailor"},
	&"garden": {name = "Bomb Garden", perks = ["Bigger bangs", "Bombs hit harder", "Altars revive to full"], costs = [30, 80, 160], npc = "builder"},
}
const PLOT_AT := {&"smithy": Vector2(3.2, 3.2), &"clinic": Vector2(7.0, 3.2), &"dojo": Vector2(15.0, 3.2), &"tailor": Vector2(18.8, 3.2), &"garden": Vector2(18.6, 7.8)}

static func new_meta() -> Dictionary:
	return {gems = 0, wins = 0, runs = 0, best = 0, levels = {smithy = 0, clinic = 0, dojo = 0, tailor = 0, garden = 0}, plots = {}}
