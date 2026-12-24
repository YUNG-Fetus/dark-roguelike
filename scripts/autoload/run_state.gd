extends Node
## The state of the current run: the hero's HP, gear, skills, gold, and so on.
##
## This script is an "autoload" (see Project > Project Settings > Globals),
## which means Godot creates it once at startup and every other script can
## reach it by name, e.g. `Run.gold += 10`.

## Experience from enemies is multiplied by this. GUESS: tuned so a full run is about 20 level-ups.
const XP_SCALE := 1.6

var stage := 0              # 0-based, so stage 0 is "Stage 1" on screen
var hp := 100.0
var gold := 0
var xp := 0
var level := 1
var xp_to_next := 6
var pending_level_ups := 0  # level-ups waiting to be picked after a fight
var pending_evolutions: Array = []  # evolution tiers (1, 2, 3) waiting to be picked
var rerolls := 0            # card rerolls left this run
var danger_index := 0       # which danger level this expedition is on
var grind_xp := {}          # xp earned this expedition for grindable skills, banked at home afterwards
var kills := 0

var class_id := "sellsword" # the hero's class (see data/classes.json)
var seep := 10.0            # the dream seeping into the crypt, 0 to 100 (see seep_mode)
var gear := {}              # position ("helm", "ring_3") -> item Dictionary
var backpack: Array = []    # items you own but have not equipped
var new_loot: Array = []    # items found in the last fight, not yet sorted
var skills := {}            # skill id -> level, e.g. {"edge": 2}
var evolutions := {}        # evolution id -> true (the ones you picked)
var darkness := 0           # oath: >= 2 Shadowbound, <= -2 Lightbearer
var sharpen := 0            # permanent damage steps from camps and altars
var curse := 0              # permanent max HP lost to dark bargains

## Cached result of calc_stats(). Call refresh() after changing gear or skills.
var stats := {}


## Start an expedition from the hub: you take the gear you wear at home.
func begin_expedition(danger: int) -> void:
	danger_index = danger
	stage = 0
	gold = 0
	xp = 0
	level = 1
	xp_to_next = 6
	pending_level_ups = 0
	pending_evolutions = []
	rerolls = int(Meta.bonus("rerolls"))
	kills = 0
	class_id = Home.class_id
	seep = float(GameData.seep_rules().start)
	gear = Home.gear.duplicate()
	backpack = []
	new_loot = []
	skills = {}
	evolutions = {}
	grind_xp = {}
	darkness = 0
	sharpen = 0
	curse = 0
	if Meta.bonus("start_item") > 0.0 and not gear.has("helm"):   # meta perk: begin with a Magic helm
		gear["helm"] = ItemFactory.make_item("helm", 1, 0)
	refresh()
	hp = stats.max_hp


## Forget the last expedition, so the hub shows your plain home stats.
func clear_run() -> void:
	class_id = Home.class_id
	seep = float(GameData.seep_rules().start)
	skills = Home.world_skills.duplicate()       # picks from world level-ups carry over
	evolutions = Home.world_evos.duplicate()
	level = 1
	darkness = 0
	sharpen = 0
	curse = 0
	gear = Home.gear.duplicate()
	refresh()
	hp = stats.max_hp


## Remember xp for a grindable skill. It is banked at home when the expedition ends.
func train(skill_id: String, amount: float) -> void:
	grind_xp[skill_id] = grind_xp.get(skill_id, 0.0) + amount


## The item "level" used when rolling loot: deeper stage and higher danger = better.
func item_stage() -> int:
	return stage + int(Home.danger(danger_index).loot_stage)


func loot_luck() -> float:
	return Home.grind_effects().get("loot_luck", 0.0) + GameData.seep_rules().loot_luck * seep / 100.0


# --- class and seep ---------------------------------------------------------------

func class_def() -> Dictionary:
	return GameData.classes()[class_id]


## "low" (under 33), "mid" or "high" (over 67). The class Dream Gift changes with it.
func seep_mode() -> String:
	var rules := GameData.seep_rules()
	if seep < float(rules.low_below):
		return "low"
	if seep > float(rules.high_above):
		return "high"
	return "mid"


## Move the seep meter. Stats are recalculated because the Dream Gift may change.
func change_seep(amount: float) -> void:
	seep = clamp(seep + amount, 0.0, 100.0)
	refresh()


## Enemies get tougher as the dream seeps in (the price), and you earn more xp and loot (the reward).
func seep_enemy_hp() -> float:
	return 1.0 + GameData.seep_rules().enemy_hp * seep / 100.0


## The class numbers that apply right now: signature + Dream Gift for the current seep.
func class_effects() -> Dictionary:
	var def := class_def()
	var merged: Dictionary = def.signature.duplicate()
	var mode := seep_mode()
	if mode != "mid":
		for key in def[mode]:
			merged[key] = merged.get(key, 0.0) + def[mode][key]
	return merged


## Recalculate stats and keep HP inside the new maximum.
func refresh() -> void:
	stats = calc_stats(gear)
	hp = min(hp, stats.max_hp)


## Work out every number the battle needs from gear + skills + evolutions + level.
## We pass the gear in so the loot screen can ask "what if I equipped this?".
##
## How bonuses combine: every skill and evolution has an "effects" dictionary
## (see data/skills.json). We add them all up into "fx", multiplying skill
## effects by the skill's level. Skills can also have "per_tag" effects: a bonus
## for every point you own in a TAG. That is where synergies come from.
func calc_stats(with_gear: Dictionary) -> Dictionary:
	var fx := {}                      # effect key -> total
	var gear_attack := 0.0
	var gear_armor := 0.0
	var gear_hp := 0.0
	var burn_floor := 0.0
	var raw := {}                     # affix key -> total across all gear, before soft caps
	var chest_worn := with_gear.has("chest")
	# "active_entries" skips blocked positions and applies pair and bracelet-stack multipliers.
	for entry in Gear.active_entries(with_gear):
		var item: Dictionary = entry.item
		var m: float = entry.mult
		gear_attack += item.attack * m
		gear_armor += item.armor * m
		gear_hp += item.hp * m
		if not (item.get("robe", false) and chest_worn):      # a robe only works with no chest armor
			for key in item.get("bonus", {}):
				_add(fx, key, item.bonus[key] * m)
		for a in item.affixes:
			raw[a.key] = raw.get(a.key, 0.0) + a.value * m
		# Legendary powers are the same kind of effects.
		match item.power:
			"burn": burn_floor = 2.0
			"pierce", "chain", "crit_burst": _add(fx, item.power, 1.0)
			"thorns": _add(fx, "thorns", 1.0)
			"kill_heal": _add(fx, "kill_heal", 3.0)
	# Same affix on many items: full value up to its "cap", half value beyond (see GameData.AFFIXES).
	for key in raw:
		var v: float = raw[key]
		var cap: float = GameData.AFFIXES[key].get("cap", INF)
		if v > cap:
			v = cap + (v - cap) * 0.5
		match key:
			"dmg_pct": _add(fx, "dmg_pct", v / 100.0)
			"speed_pct": _add(fx, "attack_speed", v / 100.0)
			"hp": gear_hp += v
			"armor": gear_armor += v
			"crit": _add(fx, "crit", v / 100.0)
			"crit_dmg": _add(fx, "crit_dmg", v / 100.0)
			"lifesteal": _add(fx, "lifesteal", v / 100.0)
			"move_pct": _add(fx, "move", v / 100.0)
			"dodge": _add(fx, "dodge", v / 100.0)
			"regen": _add(fx, "regen", v / 10.0)
			"thorns": _add(fx, "thorns", v * 0.5)

	# Class: signature plus the Dream Gift for the current seep.
	var cfx := class_effects()
	for key in cfx:
		_add(fx, key, cfx[key])
	# Armor weight. Wearing armor heavier than your class is trained in costs 15% attack speed per step.
	var wclass := Gear.weight_class(with_gear)
	var untrained := maxi(0, wclass - int(class_def().trained)) if wclass >= 0 else 0
	_add(fx, "attack_speed", -0.15 * untrained)
	if wclass == 2:
		_add(fx, "move", -0.10)                      # heavy armor: slower
	if not with_gear.has("gloves") and not with_gear.has("gauntlets"):
		_add(fx, "crit", 0.05)                       # bare hands: +5% crit

	# Skills: base effects x level, plus synergy bonuses per tag point.
	var skill_defs := GameData.skills()
	for id in skills:
		var def: Dictionary = skill_defs[id]
		var lvl: int = skills[id]
		for key in def.effects:
			_add(fx, key, def.effects[key] * lvl)
		for tag in def.get("per_tag", {}):
			var points := tag_points(tag, id)   # points from OTHER skills and evolutions
			for key in def.per_tag[tag]:
				_add(fx, key, def.per_tag[tag][key] * lvl * points)
	# Evolutions: one-time effects.
	var evo_defs := GameData.evolutions()
	for id in evolutions:
		for key in evo_defs[id].effects:
			_add(fx, key, evo_defs[id].effects[key])
	# Permanent meta-tree bonuses.
	for key in ["dmg_pct", "max_hp", "armor", "crit"]:
		_add(fx, key, Meta.bonus(key))
	# Grindable skill levels and the meal you ate at the tavern.
	for source in [Home.grind_effects(), Home.meal_effects()]:
		for key in source:
			_add(fx, key, source[key])

	var s := {"powers": {}}
	s.attack = 5.0 + gear_attack
	s.dmg_pct = fx.get("dmg_pct", 0.0) + 0.02 * (Home.world_level() - 1) + 0.04 * (level - 1) + 0.08 * sharpen + 0.06 * max(0, darkness)
	s.attack_speed = max(-0.6, fx.get("attack_speed", 0.0))
	s.crit = min(0.8, 0.05 + fx.get("crit", 0.0))
	s.crit_dmg = 0.5 + fx.get("crit_dmg", 0.0)
	s.armor = gear_armor + fx.get("armor", 0.0) + max(0, -darkness)
	s.max_hp = 120.0 + gear_hp + fx.get("max_hp", 0.0) + 6.0 * (level - 1) + 6.0 * (Home.world_level() - 1) + 10.0 * max(0, -darkness) - curse
	var strain := maxi(0, Gear.active_ring_count(with_gear) - 4)       # Ring Strain: -2% max HP per ring past the 4th
	s.max_hp *= 1.0 - 0.02 * strain
	s.ring_strain = strain
	s.weight_class = wclass
	s.untrained_steps = untrained
	s.cfx = cfx
	s.class_id = class_id
	s.move = max(-0.5, fx.get("move", 0.0))
	s.lifesteal = fx.get("lifesteal", 0.0)
	s.targets = 1 + int(fx.get("targets", 0.0))
	s.burn = int(max(fx.get("burn", 0.0), burn_floor))
	s.chill = int(fx.get("chill", 0.0))
	s.orbit_blades = int(fx.get("orbit_blades", 0.0))
	s.orbit_heal = fx.get("orbit_heal", 0.0)
	s.kill_heal_chance = fx.get("kill_heal_chance", 0.0)
	s.kill_heal = fx.get("kill_heal", 0.0)
	s.hit_burst = fx.get("hit_burst", 0.0)
	s.spread = fx.get("spread", 0.0)
	s.nova = fx.get("nova", 0.0)
	s.shatter = fx.get("shatter", 0.0)
	s.execute = fx.get("execute", 0.0)
	s.thorns = fx.get("thorns", 0.0)
	s.regen = fx.get("regen", 0.0)
	s.dodge = min(0.5, fx.get("dodge", 0.0))
	s.poison = int(fx.get("poison", 0.0))
	s.contagion = fx.get("contagion", 0.0)
	s.opener = fx.get("opener", 0.0)
	s.bane = fx.get("bane", 0.0)
	s.crit_heal = fx.get("crit_heal", 0.0)
	s.arc = min(0.8, fx.get("arc", 0.0))
	s.berserk = fx.get("berserk", 0.0)
	s.hex = fx.get("hex", 0.0)
	for key in ["pierce", "chain", "crit_burst"]:
		if fx.get(key, 0.0) > 0.0:
			s.powers[key] = true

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


static func _add(fx: Dictionary, key: String, value: float) -> void:
	fx[key] = fx.get(key, 0.0) + value


func skill(id: String) -> int:
	return skills.get(id, 0)


## How many points you have in a tag: every level of every skill that has it,
## plus what your evolutions give. "skip_skill" leaves one skill out so a skill's
## own levels do not count towards its own synergy bonus.
func tag_points(tag: String, skip_skill := "") -> int:
	var total := 0
	var skill_defs := GameData.skills()
	for id in skills:
		if id != skip_skill and tag in skill_defs[id].tags:
			total += skills[id]
	var evo_defs := GameData.evolutions()
	for id in evolutions:
		total += int(evo_defs[id].get("tags", {}).get(tag, 0))
	return total + Home.tag_bonus(tag)


## All tags you have points in, best first: [["fire", 5], ["blade", 2]]
func tag_summary() -> Array:
	var list := []
	for tag in GameData.tags():
		var p := tag_points(tag)
		if p > 0:
			list.append([tag, p])
	list.sort_custom(func(a, b): return a[1] > b[1])
	return list


func oath_name() -> String:
	if darkness >= 2:
		return "Shadowbound"
	if darkness <= -2:
		return "Lightbearer"
	return "Wanderer"


func add_xp(amount: int) -> bool:
	xp += roundi(amount * XP_SCALE * (1.0 + Meta.bonus("xp_pct") + GameData.seep_rules().xp * seep / 100.0))
	var leveled := false
	while xp >= xp_to_next:
		xp -= xp_to_next
		level += 1
		xp_to_next = 6 + 2 * (level - 1) + int(0.3 * (level - 1) * (level - 1))
		pending_level_ups += 1
		# Evolutions are offered at set levels (see "milestones" in data/evolutions.json).
		for m in GameData.milestones():
			if m.level == level:
				pending_evolutions.append(int(m.tier))
		leveled = true
	return leveled


## Put an item on. "pos" is the position to use; leave it empty to pick one
## (a free one, or the weakest worn item of that kind). Whatever was there goes to the backpack.
func equip(item: Dictionary, pos := "") -> String:
	var old_max: float = stats.max_hp
	if pos == "" or Gear.kind_of(pos) != item.slot:
		pos = Gear.target_position(gear, item)
	new_loot.erase(item)
	backpack.erase(item)
	if gear.has(pos):
		backpack.append(gear[pos])
	gear[pos] = item
	refresh()
	hp = min(stats.max_hp, hp + max(0.0, stats.max_hp - old_max))
	return ""


## Take a worn item off into the backpack. Returns an error message or "".
func unequip(pos: String) -> String:
	if not gear.has(pos):
		return ""
	if pos == "weapon":
		return "You need a weapon to fight."
	backpack.append(gear[pos])
	gear.erase(pos)
	refresh()
	return ""


## Wear every carried item that makes you stronger overall. Returns how many.
func equip_upgrades() -> int:
	var count := 0
	for item in (new_loot + backpack).duplicate():
		var diff := compare(item)
		if diff.x + diff.y > 0 and diff.x >= -3 and diff.y >= -3:
			equip(item)
			count += 1
	return count


func scrap(item: Dictionary) -> void:
	gold += item.value
	new_loot.erase(item)
	backpack.erase(item)


## Everything you carry but do not wear (the equipment screen's list).
func carried() -> Array:
	return new_loot + backpack


## Same name as Home.everything(), so the equipment screen can ask either one.
func everything() -> Array:
	return new_loot + backpack


## Sell / scrap, whichever this place calls it.
func dispose(item: Dictionary) -> void:
	scrap(item)


func dispose_value(item: Dictionary) -> int:
	return item.value


## Percent change in damage and toughness if this item were equipped.
func compare(item: Dictionary) -> Vector2i:
	return compare_in(gear, stats, item)


## Same, but for any worn gear (the Home screens use this too).
func compare_in(worn: Dictionary, current: Dictionary, item: Dictionary) -> Vector2i:
	var test_gear := worn.duplicate()
	var pos := Gear.target_position(worn, item)
	if worn.has(pos) and is_same(worn[pos], item):
		return Vector2i.ZERO
	test_gear[pos] = item
	var after := calc_stats(test_gear)
	return Vector2i(roundi((after.dps / current.dps - 1.0) * 100.0),
		roundi((after.toughness / current.toughness - 1.0) * 100.0))


## Take a skill from the level-up screen.
func learn_skill(id: String) -> void:
	_grow(func(): skills[id] = skill(id) + 1)


## Take an evolution.
func learn_evolution(id: String) -> void:
	_grow(func(): evolutions[id] = true)


## Change something that can raise max HP, and give the new HP for free.
func _grow(change: Callable) -> void:
	var old_max: float = stats.max_hp
	change.call()
	refresh()
	hp = min(stats.max_hp, hp + max(0.0, stats.max_hp - old_max))


## Spend a reroll. Returns false if none are left.
func use_reroll() -> bool:
	if rerolls <= 0:
		return false
	rerolls -= 1
	return true


## The skill cards offered on a level-up (5, or 6 with the Wide Gaze perk).
##
## Each skill gets a WEIGHT, and cards are drawn without repeats:
##   * +50% for every point you already have in each of its tags (synergy snowball)
##   * x boost / x suppress from your evolutions (they reshape what you are offered)
##   * skills unlocked by an evolution only appear once you own that evolution
## The last card is always a uniform "wildcard" so you can still change direction.
func level_up_choices() -> Array:
	var skill_defs := GameData.skills()
	var ids: Array = []
	var weights: Array = []
	for id in skill_defs:
		var def: Dictionary = skill_defs[id]
		if skill(id) >= int(def.max):
			continue
		if def.has("requires_evolution") and not def.requires_evolution.any(func(e): return evolutions.has(e)):
			continue
		if def.has("weapons") and not def.weapons.has(gear["weapon"].type):
			continue
		ids.append(id)
		weights.append(_skill_weight(def))
	var count := 5 + int(Meta.bonus("card_bonus")) + int(stats.cfx.get("spell_cards", 0.0))
	var picked: Array = []
	while picked.size() < count - 1 and not ids.is_empty():
		var i := _weighted_index(weights)
		picked.append(ids[i])
		ids.remove_at(i)
		weights.remove_at(i)
	if not ids.is_empty():           # the wildcard
		picked.append(ids.pick_random())
	return picked.map(func(id): return {"id": id, "evolution": false})


func _skill_weight(def: Dictionary) -> float:
	var overlap := 0
	for tag in def.tags:
		overlap += tag_points(tag)
	var w := 1.0 + 0.5 * overlap
	for tag in def.tags:                 # your class's home tags are offered twice as often
		if tag in class_def().home_tags:
			w *= 2.0
			break
	var evo_defs := GameData.evolutions()
	for id in evolutions:
		for tag in def.tags:
			w *= evo_defs[id].get("boost_tags", {}).get(tag, 1.0)
			w *= evo_defs[id].get("suppress_tags", {}).get(tag, 1.0)
	return w


func _weighted_index(weights: Array) -> int:
	var total := 0.0
	for w in weights:
		total += w
	var roll := randf() * total
	for i in weights.size():
		roll -= weights[i]
		if roll <= 0.0:
			return i
	return weights.size() - 1


## Can this evolution be offered right now? (tier, not owned, requirements met)
func evolution_available(id: String, tier: int) -> bool:
	var def: Dictionary = GameData.evolutions()[id]
	if int(def.tier) != tier or evolutions.has(id):
		return false
	return true


func evolution_requirements_met(id: String) -> bool:
	var req: Dictionary = GameData.evolutions()[id].requires
	for tag in req.tags:
		if tag_points(tag) < int(req.tags[tag]):
			return false
	var any_of: Array = req.any_evolution
	if not any_of.is_empty() and not any_of.any(func(e): return evolutions.has(e)):
		return false
	return true


## 3 evolution cards for a tier. They depend on the skills (tags) and earlier
## evolutions you have: first the ones whose requirements you meet (weighted
## by how many points you have in their tags), then a generic fallback, then,
## if still short, anything left in that tier.
func evolution_choices(tier: int) -> Array:
	var evo_defs := GameData.evolutions()
	var eligible: Array = []
	var weights: Array = []
	var fallbacks: Array = []
	var others: Array = []
	for id in evo_defs:
		if not evolution_available(id, tier):
			continue
		if evo_defs[id].get("fallback", false):
			fallbacks.append(id)
		elif evolution_requirements_met(id):
			var w := 1.0
			for tag in evo_defs[id].tags:
				w += 0.4 * tag_points(tag)
			eligible.append(id)
			weights.append(w)
		else:
			others.append(id)
	var picked: Array = []
	while picked.size() < 3 and not eligible.is_empty():
		var i := _weighted_index(weights)
		picked.append(eligible[i])
		eligible.remove_at(i)
		weights.remove_at(i)
	fallbacks.shuffle()
	others.shuffle()
	for id in fallbacks + others:
		if picked.size() >= 3:
			break
		picked.append(id)
	return picked.map(func(id): return {"id": id, "evolution": true})


## Apply an event option's effect (see GameData.EVENTS for the keys).
func apply_effect(effect: Dictionary) -> void:
	if effect.has("hp_pct"):
		hp = clamp(hp + stats.max_hp * effect.hp_pct, 1.0, stats.max_hp)
	darkness += effect.get("dark", 0)
	# GUESS: for now the dark choice stands in for "Oblivion" (the dream seeps in) and the light one for "Memory".
	seep = clamp(seep + effect.get("dark", 0) * (GameData.seep_rules().event_dark if effect.get("dark", 0) > 0 else -GameData.seep_rules().event_light), 0.0, 100.0)
	gold += effect.get("gold", 0)
	sharpen += effect.get("sharpen", 0)
	curse += effect.get("curse", 0)
	pending_level_ups += effect.get("skill_pick", 0)
	if effect.has("loot"):
		new_loot.append(ItemFactory.roll_item(item_stage(), 0.0, effect.loot[1], effect.loot[0]))
	refresh()
