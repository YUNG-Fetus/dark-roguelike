class_name ItemFactory
extends RefCounted
## Makes random loot.
##
## An item is a plain Dictionary so it is easy to print and inspect:
## {
##   "id": 12, "slot": "weapon", "rarity": 1, "name": "Keen Sword",
##   "type": "sword",          # weapons only
##   "attack": 6, "armor": 0, "hp": 0,
##   "affixes": [{"key": "crit", "value": 6}],
##   "power": "", "power_text": "",   # legendaries only
##   "value": 12               # gold you get for scrapping it
## }

static var _next_id := 0


## Build one item for a slot at a given rarity (0 Common .. 3 Legendary).
static func make_item(slot: String, rarity: int, stage: int, weapon_type := "") -> Dictionary:
	_next_id += 1
	var stage_mult := 1.0 + 0.4 * stage        # items get stronger deeper in
	var rarity_mult := 1.0 + 0.12 * rarity     # and better with rarity
	var item := {
		"id": _next_id, "slot": slot, "rarity": rarity, "name": "",
		"type": "", "attack": 0, "armor": 0, "hp": 0,
		"affixes": [], "power": "", "power_text": "", "value": 0, "plus": 0,
	}

	# Base stats for each slot.
	match slot:
		"weapon":
			item.type = weapon_type if weapon_type != "" else GameData.WEAPONS.keys().pick_random()
			item.attack = roundi(randf_range(4, 6) * stage_mult * rarity_mult)
		"helm":
			item.armor = roundi(randf_range(2, 3) * stage_mult * rarity_mult)
		"armor":
			item.armor = roundi(randf_range(3, 4) * stage_mult * rarity_mult)
			item.hp = roundi(8 * stage_mult * rarity_mult)

	# Random affixes. Trinkets always get at least two (they have no base stats).
	var affix_count: int = GameData.RARITIES[rarity].affixes
	if slot == "trinket":
		affix_count = maxi(2, affix_count)
	var keys := GameData.AFFIXES.keys()
	keys.shuffle()
	for key in keys.slice(0, affix_count):
		var a: Dictionary = GameData.AFFIXES[key]
		var grow := stage_mult if a.get("scales", false) else 1.0 + 0.1 * stage
		item.affixes.append({"key": key, "value": roundi(randf_range(a.lo, a.hi) * grow)})

	# Name it.
	var tier: int = mini(3, floori(stage / 2.0))
	var base_name: String
	if slot == "weapon":
		base_name = GameData.WEAPONS[item.type].name
	else:
		base_name = GameData.BASE_NAMES[slot][tier]
	match rarity:
		0:
			item.name = base_name if slot == "trinket" else "%s %s" % [GameData.MATERIALS[tier], base_name]
		1:
			item.name = "%s %s" % [GameData.MAGIC_WORDS.pick_random(), base_name]
		2:
			item.name = "%s %s" % [GameData.RARE_WORDS.pick_random(), base_name]
		3:
			var legend: Dictionary = GameData.LEGENDARIES[slot].pick_random()
			item.name = legend.name
			item.power = legend.power
			item.power_text = legend.text
			if legend.has("type"):
				item.type = legend.type
			if slot == "trinket":
				item.affixes.append({"key": "crit", "value": 12})

	item.value = roundi(GameData.RARITIES[rarity].value * (1.0 + 0.2 * stage))
	return item


## Roll a random item. "luck" pushes the odds toward better rarities.
## Pass forced_rarity >= 0 to skip the roll. Slot "any" picks one at random.
static func roll_item(stage: int, luck := 0.0, forced_rarity := -1, slot := "any") -> Dictionary:
	var rarity := forced_rarity
	if rarity < 0:
		rarity = _roll_rarity(luck)
	if slot == "any":
		# Weapons and armor show up a bit more often than helms.
		slot = ["weapon", "weapon", "helm", "armor", "armor", "trinket", "trinket"].pick_random()
	return make_item(slot, rarity, stage)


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
	if item.armor > 0:
		lines.append("+%d Armor" % item.armor)
	if item.hp > 0:
		lines.append("+%d Max HP" % item.hp)
	for a in item.affixes:
		lines.append(GameData.AFFIXES[a.key].text % a.value)
	return lines


static func rarity_color(item: Dictionary) -> Color:
	return GameData.RARITIES[item.rarity].color


## The name to show: "Iron Helm +2".
static func display_name(item: Dictionary) -> String:
	return item.name if item.get("plus", 0) <= 0 else "%s +%d" % [item.name, item.plus]


## After loading from a save every number comes back as a float. Make the
## ones used as counts or array indexes into ints again, and keep ids unique.
static func normalize(item: Dictionary) -> Dictionary:
	for key in ["id", "rarity", "attack", "armor", "hp", "value", "plus"]:
		item[key] = int(item.get(key, 0))
	for a in item.affixes:
		a.value = int(a.value)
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
