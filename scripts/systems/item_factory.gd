class_name ItemFactory
extends RefCounted
## Makes random loot.
##
## An item is a plain Dictionary so it is easy to print and inspect:
## {
##   "id": 12, "slot": "chest", "rarity": 1, "name": "Keen Mail",
##   "type": "sword",          # weapons and off-hands only
##   "weight": 1,              # armor pieces: 0 Light, 1 Medium, 2 Heavy (-1 = none)
##   "attack": 6, "armor": 0, "hp": 0,
##   "bonus": {},              # extra built-in effects (off-hands, robes)
##   "robe": false,            # a robe only works with no chest armor over it
##   "affixes": [{"key": "crit", "value": 6}],
##   "power": "", "power_text": "",   # legendaries only
##   "value": 12               # gold you get for scrapping it
## }
## The "slot" is the KIND of gear (see data/slots.json). How each kind rolls
## is described in data/items.json.

static var _next_id := 0


## Build one item for a kind of gear at a given rarity (0 Common .. 3 Legendary).
static func make_item(slot: String, rarity: int, stage: int, weapon_type := "") -> Dictionary:
	_next_id += 1
	var stage_mult := 1.0 + 0.4 * stage        # items get stronger deeper in
	var rarity_mult := 1.0 + 0.12 * rarity     # and better with rarity
	var def: Dictionary = GameData.items().kinds[slot]
	var item := {
		"id": _next_id, "slot": slot, "rarity": rarity, "name": "",
		"type": "", "weight": -1, "attack": 0, "armor": 0, "hp": 0, "bonus": {}, "robe": false,
		"affixes": [], "power": "", "power_text": "", "value": 0, "plus": 0,
	}
	var scale := stage_mult * rarity_mult

	# Base stats for each kind.
	if slot == "weapon":
		item.type = weapon_type if weapon_type != "" else GameData.WEAPONS.keys().pick_random()
		item.attack = roundi(randf_range(def.attack[0], def.attack[1]) * scale)
	elif slot == "offhand":
		item.type = weapon_type if weapon_type != "" else GameData.items().offhand_types.keys().pick_random()
		var o: Dictionary = GameData.items().offhand_types[item.type]
		if o.has("armor"):
			item.armor = roundi(randf_range(o.armor[0], o.armor[1]) * scale)
		if o.has("hp"):
			item.hp = roundi(randf_range(o.hp[0], o.hp[1]) * scale)
		if o.has("attack"):
			item.attack = roundi(randf_range(o.attack[0], o.attack[1]) * scale)
		item.bonus = o.bonus.duplicate()
	else:
		if def.get("weighted", false):
			item.weight = [0, 1, 1, 2].pick_random()
		var armor_mult: float = GameData.items().weight_mult.armor[item.weight] if item.weight >= 0 else 1.0
		if def.has("armor"):
			item.armor = roundi(randf_range(def.armor[0], def.armor[1]) * scale * armor_mult)
			if def.armor[1] >= 0.5:
				item.armor = maxi(1, item.armor)        # real armor pieces never round down to nothing
		if def.has("hp"):
			item.hp = roundi(randf_range(def.hp[0], def.hp[1]) * scale)
		if def.has("robe_chance") and randf() < def.robe_chance:
			item.robe = true
			item.bonus = def.robe_bonus.duplicate()

	# Random affixes from this kind's pool. Jewelry always gets at least one.
	var affix_count: int = mini(GameData.RARITIES[rarity].affixes, int(def.affix_max))
	affix_count = maxi(affix_count, int(def.get("affix_min", 0)))
	var keys: Array = def.pool.duplicate()
	keys.shuffle()
	var affix_scale: float = def.affix_scale
	for key in keys.slice(0, affix_count):
		item.affixes.append({"key": key, "value": _roll_affix(key, stage, affix_scale)})

	# Name it.
	var tier: int = mini(3, floori(stage / 2.0))
	var base_name: String
	if slot == "weapon":
		base_name = GameData.WEAPONS[item.type].name
	elif slot == "offhand":
		base_name = GameData.items().offhand_types[item.type].name
	elif item.robe:
		base_name = def.robe_names[tier]
	else:
		base_name = def.names[tier]
	var plain: bool = def.get("jewelry", false) or slot in ["hood", "mask", "cloak", "shirt", "gloves", "belt", "trousers", "socks", "tabard"]
	match rarity:
		0:
			item.name = base_name if (plain or slot == "offhand") else "%s %s" % [GameData.MATERIALS[tier], base_name]
		1:
			item.name = "%s %s" % [GameData.MAGIC_WORDS.pick_random(), base_name]
		2:
			item.name = "%s %s" % [GameData.RARE_WORDS.pick_random(), base_name]
		3:
			var legends: Array = GameData.LEGENDARIES.get(slot, [])
			if legends.is_empty():
				item.name = "%s %s" % [GameData.items().legend_words.pick_random(), base_name]
				var extra: String = def.pool.pick_random()
				item.affixes.append({"key": extra, "value": _roll_affix(extra, stage, affix_scale)})
			else:
				var legend: Dictionary = legends.pick_random()
				item.name = legend.name
				item.power = legend.power
				item.power_text = legend.text
				if legend.has("type"):
					item.type = legend.type
				if slot == "charm":
					item.affixes.append({"key": "crit", "value": 12})

	item.value = roundi(GameData.RARITIES[rarity].value * (1.0 + 0.2 * stage) * (0.45 if def.get("jewelry", false) and slot != "amulet" else 1.0))
	item.value = maxi(item.value, 1)
	return item


static func _roll_affix(key: String, stage: int, affix_scale: float) -> int:
	var a: Dictionary = GameData.AFFIXES[key]
	var stage_mult := 1.0 + 0.4 * stage
	var grow := stage_mult if a.get("scales", false) else 1.0 + 0.1 * stage
	return maxi(1, roundi(randf_range(a.lo, a.hi) * grow * affix_scale))


## Roll a random item. "luck" pushes the odds toward better rarities.
## Pass forced_rarity >= 0 to skip the roll. Slot "any" picks a kind at random,
## and kinds you have nothing in yet are twice as likely (fewer, better drops).
static func roll_item(stage: int, luck := 0.0, forced_rarity := -1, slot := "any") -> Dictionary:
	var rarity := forced_rarity
	if rarity < 0:
		rarity = _roll_rarity(luck)
	if slot == "any":
		slot = _roll_kind()
	return make_item(slot, rarity, stage)


## A weighted random kind. Kinds you have nothing worn in are twice as likely.
static func _roll_kind() -> String:
	var kinds: Dictionary = GameData.items().kinds
	var worn: Dictionary = Run.gear
	var total := 0.0
	var weights := {}
	for kind in kinds:
		var w: float = kinds[kind].drop
		var filled := 0
		for pos in Gear.positions(kind):
			if worn.has(pos):
				filled += 1
		if filled == 0:
			w *= 2.0
		weights[kind] = w
		total += w
	var roll := randf() * total
	for kind in weights:
		roll -= weights[kind]
		if roll <= 0.0:
			return kind
	return "weapon"


## Weighted random pick from GameData.RARITIES.
static func _roll_rarity(luck: float) -> int:
	var weights: Array[float] = []
	var total := 0.0
	for i in GameData.RARITIES.size():
		var w: float = GameData.RARITIES[i].weight * (1.0 + luck * i if i > 0 else 1.0)
		weights.append(w)
		total += w
	var roll := randf() * total
	for i in weights.size():
		if roll < weights[i]:
			return i
		roll -= weights[i]
	return 0


## Human readable lines for an item card, e.g. ["6 base attack", "+8% Damage"].
static func describe(item: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	if item.slot == "weapon":
		lines.append("%d base attack" % item.attack)
	elif item.attack > 0:
		lines.append("+%d Attack" % item.attack)
	if item.armor > 0:
		lines.append("+%d Armor" % item.armor)
	if item.hp > 0:
		lines.append("+%d Max HP" % item.hp)
	for line in GameData.describe_effects(item.get("bonus", {})):
		lines.append(line + (" (only with no chest armor)" if item.get("robe", false) else ""))
	for a in item.affixes:
		lines.append(GameData.AFFIXES[a.key].text % a.value)
	return lines


## "Armor", "Heavy Helm", "Sword", "Shield" ...: the line under the item's name.
static func kind_label(item: Dictionary) -> String:
	if item.slot == "weapon":
		return GameData.WEAPONS[item.type].name
	if item.slot == "offhand":
		return "Off-hand: %s" % GameData.items().offhand_types[item.type].name
	var label := Gear.kind_name(item.slot)
	if item.get("robe", false):
		label += " (robe)"
	if item.get("weight", -1) >= 0:
		label = "%s %s" % [GameData.slots().weight_names[item.weight], label]
	return label


static func rarity_color(item: Dictionary) -> Color:
	return GameData.RARITIES[item.rarity].color


## The name to show: "Iron Helm +2".
static func display_name(item: Dictionary) -> String:
	return item.name if item.get("plus", 0) <= 0 else "%s +%d" % [item.name, item.plus]


## After loading from a save every number comes back as a float. Make the
## ones used as counts or array indexes into ints again, and keep ids unique.
## Also upgrades items from older saves (old slots "armor" and "trinket", no
## weight / bonus fields) so they keep working.
static func normalize(item: Dictionary) -> Dictionary:
	for key in ["id", "rarity", "attack", "armor", "hp", "value", "plus"]:
		item[key] = int(item.get(key, 0))
	for a in item.affixes:
		a.value = int(a.value)
	var old_map: Dictionary = GameData.slots().old_slot_map
	if not GameData.slots().kinds.has(item.slot):
		item.slot = old_map.get(item.slot, "charm")
	item["weight"] = int(item.get("weight", 1 if item.slot == "chest" or item.slot == "helm" else -1))
	if not item.has("bonus") or not item.bonus is Dictionary:
		item["bonus"] = {}
	item["robe"] = bool(item.get("robe", false))
	if item.slot == "offhand" and item.type == "":
		item.type = "shield"
	_next_id = max(_next_id, item.id)
	return item


## Make an item +1 stronger. Returns false if it is already at "max_plus".
static func enhance(item: Dictionary, max_plus: int) -> bool:
	if item.plus >= max_plus:
		return false
	item.plus += 1
	if item.attack > 0:
		item.attack += max(1, roundi(item.attack * 0.12))
	if item.armor > 0:
		item.armor += max(1, roundi(item.armor * 0.12))
	if item.hp > 0:
		item.hp += max(1, roundi(item.hp * 0.12))
	item.value = roundi(item.value * 1.25)
	return true
