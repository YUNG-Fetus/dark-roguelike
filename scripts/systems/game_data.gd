class_name GameData
extends RefCounted
## All of the game's content and tuning numbers live in this one file.
##
## If you want to make a sword hit harder, add a new skill, or write a new
## event, this is the place to do it. Nothing here runs on its own: other
## scripts read these tables. Use it like `GameData.WEAPONS["sword"]`.

## How many stages a run has. The last one is always the boss.
const STAGE_COUNT := 20
## Stages (0-based) where a guardian blocks the way, a mid-run boss fight.
const GUARDIAN_STAGES := [4, 9, 14]

## One dial for "how hard is the game": every foe's health and damage is multiplied by these.
const HARDNESS_HP := 1.3
const HARDNESS_DMG := 1.3

## How much tougher foes are at a stage (0-based). Grows faster the deeper you go.
static func stage_hp(st: int) -> float:
	var x := st * 0.8
	return (1.0 + 0.12 * x + 0.07 * x * x + 0.006 * x * x * x) * HARDNESS_HP

static func stage_dmg(st: int) -> float:
	return (1.0 + 0.09 * st) * HARDNESS_DMG

# ---------------------------------------------------------------------------
# LOOT
# ---------------------------------------------------------------------------

## Item rarities, from worst to best. "weight" is how often it drops
## (bigger = more common) and "affixes" is how many random bonuses it rolls.
const RARITIES := [
	{"name": "Common", "color": Color("b8b0a0"), "weight": 55, "affixes": 0, "value": 5},
	{"name": "Magic", "color": Color("5aa0ff"), "weight": 30, "affixes": 2, "value": 12},
	{"name": "Rare", "color": Color("c870ff"), "weight": 12, "affixes": 3, "value": 30},
	{"name": "Legendary", "color": Color("ff9a30"), "weight": 3, "affixes": 3, "value": 85},
]

## Weapon types. "range" is in arena pixels (the arena is 320x180), "mult" multiplies damage,
## "speed" is attacks per second before bonuses.
const WEAPONS := {
	"sword": {"name": "Sword", "range": 16.0, "mult": 1.0, "speed": 1.25,
		"desc": "Fast and steady. Fights up close."},
	"axe": {"name": "Axe", "range": 18.0, "mult": 1.9, "speed": 0.62,
		"desc": "Slow, brutal swings that hit everything nearby."},
	"bow": {"name": "Bow", "range": 90.0, "mult": 0.9, "speed": 1.0,
		"desc": "Shoots from a distance and backs away from danger."},
	"staff": {"name": "Staff", "range": 70.0, "mult": 1.2, "speed": 0.75,
		"desc": "Magic bolts that burst on impact."},
	"dagger": {"name": "Twin Daggers", "range": 14.0, "mult": 0.55, "speed": 2.4,
		"desc": "Very fast, light stabs. Made for the first strike."},
	"mace": {"name": "Mace", "range": 16.0, "mult": 1.5, "speed": 0.85,
		"desc": "Heavy, steady blows. A knight's weapon."},
}

## Weapons that fight up close (the others shoot).
const MELEE := ["sword", "axe", "dagger", "mace"]

## Random bonuses ("affixes") an item can roll. %d is replaced by the number.
## "lo"/"hi" is the roll range. "scales" means the number grows with the stage.
## "cap" is a soft cap (GUESS): the total of that affix across ALL your gear counts
## in full up to the cap and at half value beyond it, so 40 worn items cannot snowball.
const AFFIXES := {
	"dmg_pct": {"text": "+%d%% Damage", "lo": 6, "hi": 14, "cap": 60},
	"speed_pct": {"text": "+%d%% Attack Speed", "lo": 6, "hi": 14, "cap": 60},
	"hp": {"text": "+%d Max HP", "lo": 10, "hi": 24, "scales": true},
	"armor": {"text": "+%d Armor", "lo": 2, "hi": 5, "scales": true},
	"crit": {"text": "+%d%% Crit Chance", "lo": 4, "hi": 9, "cap": 40},
	"crit_dmg": {"text": "+%d%% Crit Damage", "lo": 15, "hi": 35, "cap": 150},
	"lifesteal": {"text": "+%d%% Lifesteal", "lo": 2, "hi": 5, "cap": 12},
	"move_pct": {"text": "+%d%% Move Speed", "lo": 6, "hi": 12, "cap": 40},
	"dodge": {"text": "+%d%% Dodge", "lo": 3, "hi": 6, "cap": 25},
	"regen": {"text": "+%d HP per 10 seconds", "lo": 3, "hi": 8},
	"thorns": {"text": "+%d Thorns", "lo": 1, "hi": 3},
}

## Unique legendary items. "power" is a special effect the battle code checks for.
const LEGENDARIES := {
	"weapon": [
		{"name": "Emberbrand", "type": "sword", "power": "burn", "text": "Every hit sets the target ablaze."},
		{"name": "Wraithbow", "type": "bow", "power": "pierce", "text": "Arrows pierce through every enemy."},
		{"name": "Stormcaller", "type": "staff", "power": "chain", "text": "Bolts chain lightning to 2 nearby foes."},
		{"name": "Gravecleaver", "type": "axe", "power": "burn", "text": "Every hit sets the target ablaze."},
	],
	"helm": [
		{"name": "Crown of the Hollow King", "power": "kill_heal", "text": "Heal 3 HP on every kill."},
	],
	"offhand": [
		{"name": "Aegis of Cinders", "type": "shield", "power": "thorns", "text": "Attackers take damage when they hit you."},
	],
	"cloak": [
		{"name": "Shroud of the Ninth Dimming", "power": "kill_heal", "text": "Heal 3 HP on every kill."},
	],
	"amulet": [
		{"name": "Sigil of the Sleeping God", "power": "crit_burst", "text": "Crits deal a fiery burst."},
	],
	"chest": [
		{"name": "Warden's Bulwark", "power": "thorns", "text": "Attackers take damage when they hit you."},
	],
	"charm": [
		{"name": "Eye of the Gravewarden", "power": "crit_burst", "text": "Crits deal a fiery burst."},
	],
}

## Words used to build item names, e.g. "Iron Helm" or "Keen Sword".
const MATERIALS := ["Rusty", "Iron", "Steel", "Dark"]
const MAGIC_WORDS := ["Keen", "Sturdy", "Swift", "Vital", "Cruel", "Warded"]
const RARE_WORDS := ["Grave-bite", "Ash-song", "Night-cleaver", "Wolf-fang", "Bone-weaver", "Dusk-edge"]

# ---------------------------------------------------------------------------
# SKILLS, EVOLUTIONS AND META TREE (loaded from data/*.json)
# ---------------------------------------------------------------------------
## These are kept in plain JSON files so you can add a skill by copying one
## entry and editing it, with no code changes. Open data/skills.json to see.
## Each file is loaded once and remembered.

static var _cache := {}


static func _load(file: String) -> Dictionary:
	if not _cache.has(file):
		var text := FileAccess.get_file_as_string("res://data/%s.json" % file)
		var parsed = JSON.parse_string(text)
		if parsed == null:
			push_error("Could not read data/%s.json (is the JSON valid?)" % file)
			parsed = {}
		_cache[file] = parsed
	return _cache[file]


## id -> {name, tags, max, desc, effects, per_tag, requires_evolution, weapons}
static func skills() -> Dictionary:
	return _load("skills").skills


## tag id -> display name (Fire, Frost, ...)
static func tags() -> Dictionary:
	return _load("skills").tags


## id -> {name, tier, desc, effects, tags, requires, boost_tags, suppress_tags, fallback}
static func evolutions() -> Dictionary:
	return _load("evolutions").evolutions


## [{tier, level}]: the character level at which each evolution tier is offered.
static func milestones() -> Array:
	return _load("evolutions").milestones


## id -> {name, branch, row, max, cost, desc, effects, requires}
static func meta_nodes() -> Dictionary:
	return _load("meta").nodes


## Which build is running. The web build stamps this file at publish time;
## when you run from the Godot editor it just says "dev".
static func build_id() -> String:
	if FileAccess.file_exists("res://data/build.json"):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/build.json"))
		if parsed is Dictionary:
			return str(parsed.get("build", "dev"))
	return "dev"


## Gear kinds and where they sit on the paper doll (data/slots.json).
static func slots() -> Dictionary:
	return _load("slots")


## How each kind of gear is generated (data/items.json).
static func items() -> Dictionary:
	return _load("items")


## The nine classes and the seep meter numbers (data/classes.json).
static func classes() -> Dictionary:
	return _load("classes").classes


static func seep_rules() -> Dictionary:
	return _load("classes").seep


## Grindable skills (data/grind.json) and the hub (data/hub.json).
static func grind() -> Dictionary:
	return _load("grind")


static func hub() -> Dictionary:
	return _load("hub")


## Total xp needed to REACH a level (level 1 = 0). RuneScape-style rising curve.
static func xp_for_level(level: int) -> int:
	var g := grind()
	return roundi(g.xp_base * pow(level - 1, g.xp_power))


const TAG_COLORS := {
	"fire": Color("ff8a3a"), "frost": Color("8fd8ff"), "blade": Color("d8d2bc"),
	"volley": Color("b6e06a"), "blood": Color("e0322a"), "ward": Color("6aa0ff"), "swift": Color("c890ff"),
	"poison": Color("8ae04a"), "shadow": Color("8a6ac0"), "holy": Color("ffe27a"),
	"lightning": Color("ffd23a"), "beast": Color("c08a4a"), "curse": Color("d04ab0"),
}


static func tag_color(tag: String) -> Color:
	return TAG_COLORS.get(tag, Color.WHITE)


## Turn an effects dictionary into readable lines, e.g. {"dmg_pct": 0.15} -> "+15% damage".
## "times" multiplies each value (used for "per level" vs total).
static func describe_effects(effects: Dictionary, times := 1.0) -> PackedStringArray:
	var out := PackedStringArray()
	for key in effects:
		var v: float = effects[key] * times
		match key:
			"dmg_pct": out.append("+%d%% damage" % roundi(v * 100))
			"attack_speed": out.append("+%d%% attack speed" % roundi(v * 100))
			"targets": out.append("+%d extra target%s per attack" % [roundi(v), "" if roundi(v) == 1 else "s"])
			"burn": out.append("Hits burn (burn power +%d)" % roundi(v))
			"chill": out.append("Hits chill and slow (+%d)" % roundi(v))
			"max_hp": out.append("+%d max HP" % roundi(v))
			"armor": out.append("+%d armor" % roundi(v))
			"move": out.append("+%d%% move speed" % roundi(v * 100))
			"crit": out.append("+%d%% crit chance" % roundi(v * 100))
			"crit_dmg": out.append("+%d%% crit damage" % roundi(v * 100))
			"lifesteal": out.append("+%.1f%% lifesteal" % (v * 100))
			"kill_heal_chance": out.append("+%d%% chance to heal on kill" % roundi(v * 100))
			"kill_heal": out.append("Heal %d HP on kill" % roundi(v))
			"orbit_blades": out.append("+%d orbiting blade%s" % [roundi(v), "" if roundi(v) == 1 else "s"])
			"orbit_heal": out.append("Orbiting blades heal you")
			"hit_burst": out.append("Hits explode for %d%% damage" % roundi(v * 100))
			"spread": out.append("Burning foes explode on death")
			"nova": out.append("Frost nova every 4s (power +%d)" % roundi(v))
			"shatter": out.append("Chilled foes take +%d%% damage" % roundi(v * 100))
			"execute": out.append("+%d%% damage to foes under 30%% HP" % roundi(v * 100))
			"thorns": out.append("Attackers take damage (+%d)" % roundi(v))
			"regen": out.append("Regenerate %.1f HP per second" % v)
			"dodge": out.append("+%d%% dodge chance" % roundi(v * 100))
			"poison": out.append("Hits poison foes (poison +%d)" % roundi(v))
			"contagion": out.append("Poisoned foes spread poison on death")
			"opener": out.append("+%d%% damage to unhurt foes" % roundi(v * 100))
			"bane": out.append("+%d%% damage to champions and bosses" % roundi(v * 100))
			"crit_heal": out.append("Heal %d HP on crit" % roundi(v))
			"arc": out.append("%d%% chance to arc lightning on hit" % roundi(v * 100))
			"berserk": out.append("Up to +%d%% damage as your HP drops" % roundi(v * 100))
			"hex": out.append("Hits curse foes: +%d%% damage taken" % roundi(v * 100))
			"gold_pct": out.append("+%d%% gold" % roundi(v * 100))
			"loot_luck": out.append("+%d%% better loot odds" % roundi(v * 100))
			"forge_discount": out.append("-%d%% Forge cost" % roundi(v * 100))
			"pierce": out.append("Projectiles pierce foes")
			"chain": out.append("Projectiles arc lightning")
			_: out.append("%s %s" % [key, str(v)])
	return out


# ---------------------------------------------------------------------------
# MAP NODES (the choices you pick between each stage)
# ---------------------------------------------------------------------------

const NODES := {
	"battle": {"name": "Skirmish", "desc": "A pack of the dead. Steady loot.", "color": Color("c0392b")},
	"elite": {"name": "Elite Hunt", "desc": "Tougher foes led by a champion. Much better loot.", "color": Color("e0a43a")},
	"event": {"name": "Strange Encounter", "desc": "Something waits in the dark. Your choice leaves a mark.", "color": Color("8a60c0")},
	"camp": {"name": "Campfire", "desc": "Rest, sharpen your gear or meditate.", "color": Color("d9732b")},
	"merchant": {"name": "Wandering Merchant", "desc": "Spend your gold on gear.", "color": Color("4aa66a")},
	"cache": {"name": "Forgotten Cache", "desc": "Two items, better than usual.", "color": Color("5aa0ff")},
	"guardian": {"name": "Guardian", "desc": "A warden of the deep bars the way. A hard fight, great loot.", "color": Color("e05a3a")},
	"boss": {"name": "The Hollow Knight", "desc": "The crypt lord awaits.", "color": Color("ff3a3a")},
}

# ---------------------------------------------------------------------------
# ENEMIES
# ---------------------------------------------------------------------------

## hp, move speed, contact damage, body radius, xp given.
## "shoot_range" means the enemy keeps its distance and fires bolts.
const ENEMIES := {
	"skeleton": {"name": "Skeleton", "hp": 10.0, "speed": 18.0, "damage": 5.0, "radius": 5.0, "xp": 2, "w": 10.0, "from": 0},
	"bat": {"name": "Cave Bat", "hp": 5.0, "speed": 36.0, "damage": 4.0, "radius": 5.0, "xp": 2, "w": 4.0, "from": 1, "ai": "flutter"},
	"rat": {"name": "Plague Rat", "hp": 4.0, "speed": 31.0, "damage": 3.0, "radius": 4.0, "xp": 1, "w": 3.0, "from": 0, "group": 4},
	"cultist": {"name": "Cultist", "hp": 8.0, "speed": 17.0, "damage": 6.0, "radius": 5.0, "xp": 3, "shoot_range": 60.0, "w": 3.0, "from": 2},
	"archer": {"name": "Bone Archer", "hp": 9.0, "speed": 17.0, "damage": 5.0, "radius": 5.0, "xp": 3, "shoot_range": 100.0, "shot_speed": 120.0, "shot_cd": 1.5, "ai": "archer", "w": 3.0, "from": 2},
	"ghoul": {"name": "Ghoul", "hp": 20.0, "speed": 21.0, "damage": 8.0, "radius": 6.0, "xp": 4, "ai": "charger", "w": 3.0, "from": 3},
	"brute": {"name": "Grave Brute", "hp": 45.0, "speed": 14.0, "damage": 11.0, "radius": 8.0, "xp": 6, "w": 1.0, "wg": 0.33, "from": 3},
	"imp": {"name": "Cinder Imp", "hp": 6.0, "speed": 42.0, "damage": 14.0, "radius": 5.0, "xp": 3, "ai": "bomber", "w": 2.0, "from": 4},
	"spider": {"name": "Crypt Spider", "hp": 14.0, "speed": 24.0, "damage": 6.0, "radius": 5.0, "xp": 4, "shoot_range": 70.0, "ai": "web", "w": 2.0, "from": 5},
	"revenant": {"name": "Revenant", "hp": 30.0, "speed": 20.0, "damage": 9.0, "radius": 6.0, "xp": 5, "sprite": "skeleton", "tint": Color(0.55, 0.65, 1.0), "w": 2.0, "wg": 0.25, "from": 5},
	"wraith": {"name": "Wraith", "hp": 18.0, "speed": 20.0, "damage": 9.0, "radius": 6.0, "xp": 6, "ai": "blink", "w": 2.0, "from": 6},
	"warlock": {"name": "Warlock", "hp": 22.0, "speed": 17.0, "damage": 10.0, "radius": 5.0, "xp": 6, "shoot_range": 85.0, "sprite": "cultist", "tint": Color(1.0, 0.5, 0.5), "w": 1.0, "wg": 0.2, "from": 7},
	"banshee": {"name": "Banshee", "hp": 16.0, "speed": 18.0, "damage": 7.0, "radius": 5.0, "xp": 5, "ai": "wail", "w": 1.5, "from": 7},
	"necromancer": {"name": "Necromancer", "hp": 26.0, "speed": 14.0, "damage": 0.0, "radius": 6.0, "xp": 8, "ai": "summoner", "w": 1.2, "from": 8},
	"knight": {"name": "Cairn Guard", "hp": 70.0, "speed": 12.0, "damage": 14.0, "radius": 8.0, "xp": 9, "armor": 0.45, "w": 1.5, "from": 9},
	# Outdoor foes (the overworld): they appear on the roads, in the woods and on the moor.
	"crow": {"name": "Carrion Crow", "hp": 4.0, "speed": 34.0, "damage": 3.0, "radius": 4.0, "xp": 1, "sprite": "bat", "tint": Color(0.45, 0.45, 0.55), "ai": "flutter", "w": 0.0, "from": 99},
	"bandit": {"name": "Road Bandit", "hp": 14.0, "speed": 20.0, "damage": 7.0, "radius": 5.0, "xp": 3, "w": 0.0, "from": 99},
	"wolf": {"name": "Grey Wolf", "hp": 12.0, "speed": 30.0, "damage": 6.0, "radius": 5.0, "xp": 3, "ai": "charger", "sprite": "hound", "w": 0.0, "from": 99},
	"drowned": {"name": "The Drowned", "hp": 38.0, "speed": 11.0, "damage": 10.0, "radius": 7.0, "xp": 5, "sprite": "brute", "tint": Color(0.55, 0.9, 0.95), "w": 0.0, "from": 99},
	"boss": {"name": "The Hollow Knight", "hp": 380.0, "speed": 16.0, "damage": 16.0, "radius": 13.0, "xp": 40},
}

## The foes a deep fight can pick from at a stage, with their weights.
static func enemy_pool(st: int) -> Dictionary:
	var pool := {}
	for id in ENEMIES:
		var d: Dictionary = ENEMIES[id]
		if d.get("from", 99) <= st and d.get("w", 0.0) > 0.0:
			pool[id] = d.w + d.get("wg", 0.0) * (st - d.from)
	return pool

# ---------------------------------------------------------------------------
# EVENTS
# ---------------------------------------------------------------------------
## Each option has an "effect" dictionary. Run.apply_effect() reads it.
## Keys it understands:
##   hp_pct    lose/gain this fraction of max HP (-0.15 = lose 15%)
##   dark      +1 = darker oath, -1 = lighter oath
##   gold      gold gained
##   loot      [slot or "any", rarity]  (rarity 0..3)
##   sharpen   permanent damage steps (+8% each)
##   curse     permanent max HP lost
##   skill_pick  free level-up choices
const EVENTS := [
	{"title": "The Wounded Knight",
	 "text": "A knight in tattered armor slumps against the wall, clutching a wound. He eyes your pack.",
	 "options": [
		{"label": "Bind his wounds", "desc": "Lose 15% HP. +1 light. He gives you his armor.",
		 "effect": {"hp_pct": -0.15, "dark": -1, "loot": ["chest", 1]}, "result": "He presses his own armor into your hands."},
		{"label": "Rob him", "desc": "Gain 45 gold and a weapon. +1 dark.",
		 "effect": {"gold": 45, "dark": 1, "loot": ["weapon", 1]}, "result": "He does not resist. That is somehow worse."},
		{"label": "Walk past", "desc": "Nothing happens.", "effect": {}, "result": "You leave him to his fate."},
	]},
	{"title": "The Cursed Altar",
	 "text": "A black altar hums with hunger. Old stains mark the stone.",
	 "options": [
		{"label": "Offer your blood", "desc": "Lose 15 max HP for good. +16% damage. +1 dark.",
		 "effect": {"curse": 15, "sharpen": 2, "dark": 1}, "result": "The altar drinks. Power floods your arm."},
		{"label": "Smash it", "desc": "Gain 30 gold. +1 light.",
		 "effect": {"gold": 30, "dark": -1}, "result": "The altar cracks and the hum dies."},
	]},
	{"title": "The Forgotten Shrine",
	 "text": "A tiny shrine, still lit by one stubborn candle.",
	 "options": [
		{"label": "Light another candle", "desc": "Heal 30%. +1 light.",
		 "effect": {"hp_pct": 0.3, "dark": -1}, "result": "Warmth settles over you."},
		{"label": "Take the offerings", "desc": "Gain 55 gold. +1 dark.",
		 "effect": {"gold": 55, "dark": 1}, "result": "The candle gutters out."},
	]},
	{"title": "The Witch's Bargain",
	 "text": "A hunched figure grins. \"Pay in blood, and I will pay in steel.\"",
	 "options": [
		{"label": "Accept", "desc": "Lose 25% HP. Get a guaranteed Rare item. +1 dark.",
		 "effect": {"hp_pct": -0.25, "dark": 1, "loot": ["any", 2]}, "result": "The witch hands over her prize."},
		{"label": "Refuse", "desc": "Nothing happens.", "effect": {}, "result": "The witch cackles as you leave."},
	]},
	{"title": "The Dusty Library",
	 "text": "Shelves of rotting tomes. One glows faintly.",
	 "options": [
		{"label": "Study the glowing tome", "desc": "Gain a free skill pick.",
		 "effect": {"skill_pick": 1}, "result": "The words burn themselves into your mind."},
		{"label": "Burn it all", "desc": "Gain 40 gold. +1 dark.",
		 "effect": {"gold": 40, "dark": 1}, "result": "Knowledge turns to ash and coin."},
	]},
]
