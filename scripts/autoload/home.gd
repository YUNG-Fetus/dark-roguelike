extends Node
## Everything that belongs to your character BETWEEN expeditions: gold, the
## gear you wear, your backpack, the stash at home, grindable skill levels,
## the shop's stock and your progress. Saved to user://home.json.
##
## Autoload, reach it anywhere as `Home`.
##
## Item lists hold the same Dictionaries ItemFactory makes.

const SAVE_PATH := "user://home.json"
## GUESS: how many items fit. Bigger numbers = less inventory juggling.
const BAG_CAPACITY := 12
const STASH_CAPACITY := 60

signal changed

var started := false           # false until you pick a starting weapon
var gold := 0
var gear := {}                 # slot -> item you are wearing
var bag: Array = []            # backpack: what you carry around
var stash: Array = []          # stored at home
var grind_xp := {}             # grindable skill id -> xp
var shop_stock: Array = []
var meal := ""                 # meal id eaten for the next expedition
var danger_cleared := 0        # how many danger levels you have cleared
var best_stage := 0
var expeditions := 0


func _ready() -> void:
	load_save()


## First launch: begin with a plain weapon of your choice and a little gold.
func new_game(weapon_type: String) -> void:
	started = true
	gold = 30
	gear = {}
	bag = []
	stash = []
	grind_xp = {}
	shop_stock = []
	meal = ""
	danger_cleared = 0
	best_stage = 0
	expeditions = 0
	var starter := ItemFactory.make_item("weapon", 0, 0, weapon_type)
	starter.attack = 4
	gear["weapon"] = starter
	restock_shop()
	save()


# --- grindable skills ---------------------------------------------------------

func skill_level(id: String) -> int:
	var xp: float = grind_xp.get(id, 0.0)
	var level := 1
	while level < int(GameData.grind().max_level) and xp >= GameData.xp_for_level(level + 1):
		level += 1
	return level


## Adds xp. Returns true if it caused a level up.
func add_xp(id: String, amount: float) -> bool:
	var before := skill_level(id)
	grind_xp[id] = grind_xp.get(id, 0.0) + amount
	return skill_level(id) > before


## 0..1 progress through the current level, for the xp bar.
func level_progress(id: String) -> float:
	var level := skill_level(id)
	if level >= int(GameData.grind().max_level):
		return 1.0
	var lo := GameData.xp_for_level(level)
	var hi := GameData.xp_for_level(level + 1)
	return clamp((grind_xp.get(id, 0.0) - lo) / float(hi - lo), 0.0, 1.0)


## Stat bonuses from all grindable skill levels, as an effects dictionary.
func grind_effects() -> Dictionary:
	var fx := {}
	for id in GameData.grind().skills:
		var def: Dictionary = GameData.grind().skills[id]
		var lvl := skill_level(id) - 1
		for key in def.per_level:
			fx[key] = fx.get(key, 0.0) + def.per_level[key] * lvl
	return fx


## Permanent extra tag points from grind-skill milestones.
func tag_bonus(tag: String) -> int:
	var total := 0
	for id in GameData.grind().skills:
		var def: Dictionary = GameData.grind().skills[id]
		if def.tag == tag:
			for m in def.milestones:
				if skill_level(id) >= int(m.level):
					total += int(m.get("tag_points", 0))
	return total


func milestone_total(id: String, key: String) -> int:
	var total := 0
	for m in GameData.grind().skills[id].milestones:
		if skill_level(id) >= int(m.level):
			total += int(m.get(key, 0))
	return total


func max_plus() -> int:
	return 5 + milestone_total("smithing", "max_plus")


func enhance_cost(item: Dictionary) -> int:
	var base: int = item.value * (item.plus + 1) * 2
	return max(1, roundi(base * (1.0 - clamp(grind_effects().get("forge_discount", 0.0), 0.0, 0.6))))


func meal_effects() -> Dictionary:
	for m in GameData.hub().meals:
		if m.id == meal:
			return m.effects
	return {}


func danger(index: int) -> Dictionary:
	return GameData.hub().danger[index]


func danger_unlocked(index: int) -> bool:
	return index <= danger_cleared


# --- inventory ---------------------------------------------------------------

func equipped_items() -> Array:
	return gear.values()


func bag_free() -> int:
	return BAG_CAPACITY - bag.size()


func stash_free() -> int:
	return STASH_CAPACITY - stash.size()


## Put on an item from the bag or stash. The old item goes where there is room.
func equip(item: Dictionary) -> String:
	var old = gear.get(item.slot)
	var from_bag := bag.has(item)
	bag.erase(item)
	stash.erase(item)
	gear[item.slot] = item
	if old != null:
		if from_bag or stash_free() <= 0:
			bag.append(old)
		else:
			stash.append(old)
	changed.emit()
	return ""


## Take a worn item off. Returns an error message or "".
func unequip(item: Dictionary) -> String:
	if item.slot == "weapon":
		return "You need a weapon to fight."
	if bag_free() > 0:
		bag.append(item)
	elif stash_free() > 0:
		stash.append(item)
	else:
		return "No room in the backpack or stash."
	gear.erase(item.slot)
	changed.emit()
	return ""


func move_to_stash(item: Dictionary) -> String:
	if stash_free() <= 0:
		return "The stash is full."
	bag.erase(item)
	stash.append(item)
	changed.emit()
	return ""


func move_to_bag(item: Dictionary) -> String:
	if bag_free() <= 0:
		return "Your backpack is full."
	stash.erase(item)
	bag.append(item)
	changed.emit()
	return ""


func sell_price(item: Dictionary) -> int:
	return roundi(item.value * (1.0 + grind_effects().get("gold_pct", 0.0)))


func sell(item: Dictionary) -> void:
	gold += sell_price(item)
	bag.erase(item)
	stash.erase(item)
	changed.emit()


func buy(item: Dictionary) -> String:
	if gold < item.price:
		return "Not enough gold."
	if bag_free() <= 0 and stash_free() <= 0:
		return "No room to carry it."
	gold -= item.price
	shop_stock.erase(item)
	item.erase("price")
	if bag_free() > 0:
		bag.append(item)
	else:
		stash.append(item)
	changed.emit()
	return ""


## New stock for the shop, scaled to how deep you have been.
func restock_shop() -> void:
	shop_stock = []
	var count := 5 + (1 if skill_level("scavenging") >= 10 else 0) + (1 if skill_level("scavenging") >= 20 else 0)
	var stage := int(best_stage / 2.0)
	for i in count:
		var item := ItemFactory.roll_item(stage, 1.0 + 0.5 * i)
		item.price = roundi(item.value * 3.2)
		shop_stock.append(item)


# --- expeditions --------------------------------------------------------------

## Move everything from the finished run back home. Returns a summary
## dictionary for the "Expedition over" screen.
## GUESS: on death you keep what you wear, half your gold, and each carried item has a 50% chance to be lost.
func finish_expedition(won: bool, danger_index: int) -> Dictionary:
	var d := danger(danger_index)
	var summary := {"won": won, "gold": 0, "kept": [], "lost": [], "sold": 0, "levels": [], "shards": 0}
	var gold_gain := roundi(Run.gold * (1.0 if won else 0.5))
	summary.gold = gold_gain
	gold += gold_gain
	# What you wore at the end is what you wear at home.
	gear = Run.gear.duplicate()
	var carried: Array = Run.backpack + Run.new_loot
	for item in carried:
		if not won and randf() < 0.5:
			summary.lost.append(item)
			continue
		if bag_free() > 0:
			bag.append(item)
			summary.kept.append(item)
		elif stash_free() > 0:
			stash.append(item)
			summary.kept.append(item)
		else:
			var price := sell_price(item)    # nowhere to put it, so it is sold
			gold += price
			summary.sold += price
	# Skill xp from the run.
	for id in Run.grind_xp:
		if add_xp(id, Run.grind_xp[id]):
			summary.levels.append(id)
	summary.shards = Meta.award_run(won, d.shards)
	best_stage = max(best_stage, Run.stage + (1 if won else 0))
	if won:
		danger_cleared = max(danger_cleared, min(danger_index + 1, GameData.hub().danger.size() - 1))
	meal = ""
	expeditions += 1
	restock_shop()
	save()
	return summary


# --- saving -------------------------------------------------------------------

func save() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({
			"started": started, "gold": gold, "gear": gear, "bag": bag, "stash": stash,
			"grind_xp": grind_xp, "shop_stock": shop_stock, "meal": meal,
			"danger_cleared": danger_cleared, "best_stage": best_stage, "expeditions": expeditions}))


func load_save() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not data is Dictionary:
		return
	started = data.get("started", false)
	gold = int(data.get("gold", 0))
	gear = {}
	for slot in data.get("gear", {}):
		gear[slot] = ItemFactory.normalize(data.gear[slot])
	bag = _items(data.get("bag", []))
	stash = _items(data.get("stash", []))
	shop_stock = _items(data.get("shop_stock", []))
	for item in shop_stock:
		item.price = int(item.get("price", item.value * 3))
	grind_xp = data.get("grind_xp", {})
	meal = data.get("meal", "")
	danger_cleared = int(data.get("danger_cleared", 0))
	best_stage = int(data.get("best_stage", 0))
	expeditions = int(data.get("expeditions", 0))


func _items(list: Array) -> Array:
	var out: Array = []
	for item in list:
		out.append(ItemFactory.normalize(item))
	return out


## Wipe the character (not the meta tree).
func reset() -> void:
	started = false
	gear = {}
	bag = []
	stash = []
	gold = 0
	grind_xp = {}
	save()
