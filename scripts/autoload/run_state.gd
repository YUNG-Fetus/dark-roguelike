extends Node
## The state of the current run: the hero's HP, gear, skills, gold, and so on.
##
## This script is an "autoload" (see Project > Project Settings > Globals),
## which means Godot creates it once at startup and every other script can
## reach it by name, e.g. `Run.gold += 10`.

var stage := 0              # 0-based, so stage 0 is "Stage 1" on screen
var hp := 100.0
var gold := 0
var xp := 0
var level := 1
var xp_to_next := 8
var pending_level_ups := 0  # level-ups waiting to be picked after a fight
var kills := 0

var gear := {}              # slot name -> item Dictionary
var backpack: Array = []    # items you own but have not equipped
var new_loot: Array = []    # items found in the last fight, not yet sorted
var skills := {}            # skill id -> level, e.g. {"edge": 2}
var evolutions := {}        # evolution id -> true
var darkness := 0           # oath: >= 2 Shadowbound, <= -2 Lightbearer
var sharpen := 0            # permanent damage steps from camps and altars
var curse := 0              # permanent max HP lost to dark bargains

## Cached result of calc_stats(). Call refresh() after changing gear or skills.
var stats := {}


func new_run(weapon_type: String) -> void:
	stage = 0
	gold = 0
	xp = 0
	level = 1
	xp_to_next = 8
	pending_level_ups = 0
	kills = 0
	gear = {}
	backpack = []
	new_loot = []
	skills = {}
	evolutions = {}
	darkness = 0
	sharpen = 0
	curse = 0
	var starter := ItemFactory.make_item("weapon", 0, 0, weapon_type)
	starter.attack = 4
	gear["weapon"] = starter
	refresh()
	hp = stats.max_hp


## Recalculate stats and keep HP inside the new maximum.
func refresh() -> void:
	stats = calc_stats(gear)
	hp = min(hp, stats.max_hp)


## Work out every number the battle needs from gear + skills + level.
## We pass the gear in so the loot screen can ask "what if I equipped this?".
func calc_stats(with_gear: Dictionary) -> Dictionary:
	var s := {
		"max_hp": 100.0, "attack": 5.0, "attack_speed": 0.0, "crit": 0.05, "crit_dmg": 0.5,
		"armor": 0.0, "move": 0.0, "lifesteal": 0.0, "dmg_pct": 0.0, "powers": {},
	}
	for slot in with_gear:
		var item: Dictionary = with_gear[slot]
		s.attack += item.attack
		s.armor += item.armor
		s.max_hp += item.hp
		if item.power != "":
			s.powers[item.power] = true
		for a in item.affixes:
			var v: float = a.value
			match a.key:
				"dmg_pct": s.dmg_pct += v / 100.0
				"speed_pct": s.attack_speed += v / 100.0
				"hp": s.max_hp += v
				"armor": s.armor += v
				"crit": s.crit += v / 100.0
				"crit_dmg": s.crit_dmg += v / 100.0
				"lifesteal": s.lifesteal += v / 100.0
				"move_pct": s.move += v / 100.0

	# Skills, level and oath bonuses.
	s.dmg_pct += 0.07 * (level - 1) + 0.25 * skill("edge") + 0.08 * sharpen + 0.06 * max(0, darkness)
	s.attack_speed += 0.2 * skill("haste")
	s.targets = 1 + skill("twin")
	s.burn = max(skill("ember"), 2 if s.powers.has("burn") else 0)
	s.chill = skill("frost")
	s.max_hp += 8 * (level - 1) + 25 * skill("hide") + 10 * max(0, -darkness) - curse
	s.armor += max(0, -darkness)
	s.move += 0.15 * skill("boots")
	s.orbit_blades = skill("orbit")
	s.kill_heal_chance = 0.12 * skill("leech")
	s.crit = min(0.8, s.crit)

	# Weapon handling. Arena units are pixels in the 320x180 battle arena.
	var weapon_type: String = with_gear["weapon"].type if with_gear.has("weapon") else "sword"
	var w: Dictionary = GameData.WEAPONS[weapon_type]
	s.weapon_type = weapon_type
	s.range = w.range
	s.mult = w.mult
	s.cooldown = 1.0 / (w.speed * (1.0 + s.attack_speed))
	s.move_speed = 34.0 * (1.0 + s.move)

	# Two summary numbers for comparing items and judging fights.
	s.dps = s.attack * s.mult * (1.0 + s.dmg_pct) / s.cooldown * (1.0 + s.crit * s.crit_dmg)
	s.toughness = s.max_hp * (1.0 + s.armor / 45.0)
	return s


func skill(id: String) -> int:
	return skills.get(id, 0)


func oath_name() -> String:
	if darkness >= 2:
		return "Shadowbound"
	if darkness <= -2:
		return "Lightbearer"
	return "Wanderer"


## 0 = empty slot, 1..4 = Common..Legendary. Used to pick the hero's look.
func gear_tier(slot: String) -> int:
	return gear[slot].rarity + 1 if gear.has(slot) else 0


func add_xp(amount: int) -> bool:
	xp += amount
	var leveled := false
	while xp >= xp_to_next:
		xp -= xp_to_next
		level += 1
		xp_to_next = roundi(xp_to_next * 1.3 + 3)
		pending_level_ups += 1
		leveled = true
	return leveled


## Put an item on. Whatever was in that slot goes to the backpack.
func equip(item: Dictionary) -> void:
	var old_max: float = stats.max_hp
	new_loot.erase(item)
	backpack.erase(item)
	if gear.has(item.slot):
		backpack.append(gear[item.slot])
	gear[item.slot] = item
	refresh()
	hp = min(stats.max_hp, hp + max(0.0, stats.max_hp - old_max))


func scrap(item: Dictionary) -> void:
	gold += item.value
	new_loot.erase(item)
	backpack.erase(item)


## Percent change in damage and toughness if this item were equipped.
func compare(item: Dictionary) -> Vector2i:
	var test_gear := gear.duplicate()
	test_gear[item.slot] = item
	var after := calc_stats(test_gear)
	return Vector2i(roundi((after.dps / stats.dps - 1.0) * 100.0),
		roundi((after.toughness / stats.toughness - 1.0) * 100.0))


## Choose a skill or evolution from the level-up screen.
func learn(choice: Dictionary) -> void:
	if choice.evolution:
		evolutions[choice.id] = true
	else:
		skills[choice.id] = skill(choice.id) + 1
		if choice.id == "hide":
			hp += 25
	refresh()


## Up to 3 random choices for a level-up. An unlocked evolution is always shown.
func level_up_choices() -> Array:
	var choices := []
	for id in GameData.EVOLUTIONS:
		var evo: Dictionary = GameData.EVOLUTIONS[id]
		if not evolutions.has(id) and evo.needs.all(func(n): return skill(n) >= 2):
			choices.append({"id": id, "evolution": true})
			break
	var pool := []
	for id in GameData.SKILLS:
		if skill(id) < GameData.SKILLS[id].max:
			pool.append({"id": id, "evolution": false})
	pool.shuffle()
	choices.append_array(pool)
	return choices.slice(0, 3)


## Apply an event option's effect (see GameData.EVENTS for the keys).
func apply_effect(effect: Dictionary) -> void:
	if effect.has("hp_pct"):
		hp = clamp(hp + stats.max_hp * effect.hp_pct, 1.0, stats.max_hp)
	darkness += effect.get("dark", 0)
	gold += effect.get("gold", 0)
	sharpen += effect.get("sharpen", 0)
	curse += effect.get("curse", 0)
	pending_level_ups += effect.get("skill_pick", 0)
	if effect.has("loot"):
		new_loot.append(ItemFactory.roll_item(stage, 0.0, effect.loot[1], effect.loot[0]))
	refresh()
