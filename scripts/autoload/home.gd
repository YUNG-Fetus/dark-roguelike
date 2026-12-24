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
## Rings, bracelets, necklaces and charms go into their own pouch so they never crowd the backpack.
const JEWELRY_CAPACITY := 30
## Bumped when the save layout changes. Older saves are upgraded when loaded (see load_save).
const SAVE_VERSION := 4

signal changed

var started := false           # false until you pick a starting weapon
var gold := 0
var class_id := "sellsword"    # your class this life (data/classes.json)
var gear := {}                 # position ("helm", "ring_3") -> item you are wearing
var bag: Array = []            # backpack: what you carry around
var jewelry: Array = []        # jewelry pouch: rings, bracelets, necklaces, charms
var stash: Array = []          # stored at home
var grind_xp := {}             # grindable skill id -> xp
var shop_stock: Array = []
var meal := ""                 # meal id eaten for the next expedition
var danger_cleared := 0        # how many danger levels you have cleared
var best_stage := 0
var expeditions := 0
# --- the overworld (see scripts/world.gd) ---
var flags := {}                # story and world switches, e.g. "met_aldric": true, "chest_greywood_1": true
var quests := {}               # quest id -> 1 active, 2 ready to hand in, 3 done
var quest_prog := {}           # quest id -> array of progress numbers, one per objective
var rep := {}                  # faction id -> -3 .. 3
var align := {"mercy": 0, "memory": 0}   # + is Mercy / Memory, - is Necessity / Oblivion
var world_skills := {}          # skills picked on world level-ups
var world_evos := {}            # evolutions picked on world level-ups
var world_picks := 0            # world level-up skill picks already taken
var world_evo_tiers: Array = [] # evolution tiers already taken
var world_xp := 0              # xp from fights out in the world
var world_hp := 1.0            # health as a fraction of max, carried between fights
var deaths := 0                # times you have fallen (the village remembers)
var dream := 0.0               # how far the dream has seeped into the world, 0 to 100. Never shown, only felt (see scripts/systems/dream.gd)


func _ready() -> void:
	load_save()


## Start a new life as a class: starting gear, a little gold, an empty home.
func new_game(chosen_class: String) -> void:
	started = true
	class_id = chosen_class
	gold = 30
	gear = {}
	bag = []
	jewelry = []
	stash = []
	grind_xp = {}
	shop_stock = []
	meal = ""
	danger_cleared = 0
	best_stage = 0
	expeditions = 0
	flags = {}
	quests = {}
	quest_prog = {}
	rep = {}
	align = {"mercy": 0, "memory": 0}
	world_xp = 0
	world_skills = {}
	world_evos = {}
	world_picks = 0
	world_evo_tiers = []
	world_hp = 1.0
	deaths = 0
	dream = 0.0
	for entry in GameData.classes()[chosen_class].starter:
		var item := make_starter_item(entry)
		gear[Gear.target_position(gear, item)] = item
	restock_shop()
	save()


## Build one starting item from a class "starter" entry in data/classes.json.
func make_starter_item(entry: Dictionary) -> Dictionary:
	var item := ItemFactory.make_item(entry.kind, 0, 0, entry.get("type", ""))
	if entry.has("name"):
		item.name = entry.name
	if entry.kind == "weapon":
		item.attack = 5
	if entry.has("weight"):
		item.weight = int(entry.weight)
	var def: Dictionary = GameData.items().kinds[entry.kind]
	if entry.get("robe", false):
		item.robe = true
		item.bonus = def.robe_bonus.duplicate()
	elif entry.kind == "shirt":
		item.robe = false
		item.bonus = {}
	if entry.has("affix"):
		item.affixes = [{"key": entry.affix, "value": 8}]
	return item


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


func jewelry_free() -> int:
	return JEWELRY_CAPACITY - jewelry.size()


func stash_free() -> int:
	return STASH_CAPACITY - stash.size()


## The list this item is carried in: the pouch for jewelry, the backpack otherwise.
func carry_list(item: Dictionary) -> Array:
	return jewelry if Gear.is_jewelry(item) else bag


func carry_free(item: Dictionary) -> int:
	return jewelry_free() if Gear.is_jewelry(item) else bag_free()


## Everything carried (backpack and pouch), not the stash.
func carried() -> Array:
	return bag + jewelry


## Every item you own that is not worn.
func everything() -> Array:
	return bag + jewelry + stash


## Put an item somewhere: carried if there is room (and "prefer_carry"), else the stash, else carried.
## Returns false when there is no room at all.
func stow(item: Dictionary, prefer_carry := true) -> bool:
	if prefer_carry and carry_free(item) > 0:
		carry_list(item).append(item)
	elif stash_free() > 0:
		stash.append(item)
	elif carry_free(item) > 0:
		carry_list(item).append(item)
	else:
		return false
	return true


func _remove(item: Dictionary) -> void:
	bag.erase(item)
	jewelry.erase(item)
	stash.erase(item)


## Put on an item from the backpack, pouch or stash. "pos" is where to wear it
## (leave empty to pick). The old item goes back where there is room. Returns an error or "".
func equip(item: Dictionary, pos := "") -> String:
	if pos == "" or Gear.kind_of(pos) != item.slot:
		pos = Gear.target_position(gear, item)
	var old = gear.get(pos)
	var from_carry := bag.has(item) or jewelry.has(item)
	_remove(item)
	if old != null and not stow(old, from_carry):
		stow(item, from_carry)
		return "No room for the item you are replacing."
	gear[pos] = item
	changed.emit()
	return ""


## Take a worn item off (by position). Returns an error message or "".
func unequip(pos: String) -> String:
	if not gear.has(pos):
		return ""
	if pos == "weapon":
		return "You need a weapon to fight."
	if not stow(gear[pos]):
		return "No room in the backpack, pouch or stash."
	gear.erase(pos)
	changed.emit()
	return ""


## Which position an item is worn in, or "" if it is not worn.
func worn_position(item: Dictionary) -> String:
	for pos in gear:
		if is_same(gear[pos], item):
			return pos
	return ""


func move_to_stash(item: Dictionary) -> String:
	if stash_free() <= 0:
		return "The stash is full."
	_remove(item)
	stash.append(item)
	changed.emit()
	return ""


func move_to_bag(item: Dictionary) -> String:
	if carry_free(item) <= 0:
		return "Your pouch is full." if Gear.is_jewelry(item) else "Your backpack is full."
	_remove(item)
	carry_list(item).append(item)
	changed.emit()
	return ""


## Sell / scrap, whichever this place calls it (the equipment screen uses the same names for the run).
func dispose(item: Dictionary) -> void:
	sell(item)


func dispose_value(item: Dictionary) -> int:
	return sell_price(item)


func compare(item: Dictionary) -> Vector2i:
	return Run.compare_in(gear, Run.stats, item)


func sell_price(item: Dictionary) -> int:
	return roundi(item.value * (1.0 + grind_effects().get("gold_pct", 0.0)))


func sell(item: Dictionary) -> void:
	gold += sell_price(item)
	_remove(item)
	changed.emit()


func buy(item: Dictionary) -> String:
	if gold < item.price:
		return "Not enough gold."
	if carry_free(item) <= 0 and stash_free() <= 0:
		return "No room to carry it."
	gold -= item.price
	shop_stock.erase(item)
	item.erase("price")
	stow(item)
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
		if stow(item):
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
	if not won:
		deaths += 1
		Dream.add(Dream.PER_FALL)
	Dream.add(Dream.PER_EXPEDITION + Run.seep * 0.06)     # the deeper you went, the more it follows you home
	restock_shop()
	save()
	return summary


# --- saving -------------------------------------------------------------------

func save() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({
			"version": SAVE_VERSION, "class_id": class_id,
			"started": started, "gold": gold, "gear": gear, "bag": bag, "jewelry": jewelry, "stash": stash,
			"grind_xp": grind_xp, "shop_stock": shop_stock, "meal": meal,
			"danger_cleared": danger_cleared, "best_stage": best_stage, "expeditions": expeditions,
			"flags": flags, "quests": quests, "quest_prog": quest_prog, "rep": rep, "align": align,
			"world_skills": world_skills, "world_evos": world_evos, "world_picks": world_picks, "world_evo_tiers": world_evo_tiers,
			"world_xp": world_xp, "world_hp": world_hp, "deaths": deaths, "dream": dream}))


func load_save() -> void:
	var data := read_save()
	if not data.is_empty():
		load_from(data)


## The saved game as a dictionary, or {} if there is none (or it cannot be read).
func read_save() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	return data if data is Dictionary else {}


## True when there is a life to continue.
func has_save() -> bool:
	var data := read_save()
	return not data.is_empty() and data.get("started", false) and GameData.classes().has(data.get("class_id", ""))


## A short plain line about the saved life, for the title screen.
func save_summary() -> String:
	var data := read_save()
	if data.is_empty() or not GameData.classes().has(data.get("class_id", "")):
		return ""
	var cls: String = GameData.classes()[data.class_id].name
	var lvl := 1
	var xp := int(data.get("world_xp", 0))
	while lvl < 30 and xp >= world_xp_for(lvl + 1):
		lvl += 1
	return "%s, level %d" % [cls, lvl]


func _quests_done() -> int:
	var n := 0
	for id in quests:
		if int(quests[id]) >= 3:
			n += 1
	return n


## Read a save dictionary. Old saves (version 1: four gear slots, no class, no
## jewelry pouch) are upgraded here so nothing is lost:
##   * old "armor" becomes "chest", old "trinket" becomes a "charm"
##   * your class is guessed from your weapon (sword Sellsword, bow Strider, staff Ashwright, axe Reaver)
##   * jewelry in the backpack moves to the new pouch
func load_from(data: Dictionary) -> void:
	started = data.get("started", false)
	gold = int(data.get("gold", 0))
	gear = {}
	var valid := Gear.all_positions()
	for key in data.get("gear", {}):
		var item := ItemFactory.normalize(data.gear[key])
		var pos: String = key
		if not pos in valid:
			pos = GameData.slots().old_gear_position.get(key, "")
		if pos == "" or Gear.kind_of(pos) != item.slot or gear.has(pos):
			pos = Gear.target_position(gear, item)
		gear[pos] = item
	bag = _items(data.get("bag", []))
	jewelry = _items(data.get("jewelry", []))
	stash = _items(data.get("stash", []))
	for item in bag.duplicate():              # jewelry found in an old backpack
		if Gear.is_jewelry(item):
			bag.erase(item)
			stow(item)
	shop_stock = _items(data.get("shop_stock", []))
	for item in shop_stock:
		item.price = int(item.get("price", item.value * 3))
	class_id = data.get("class_id", "")
	if not GameData.classes().has(class_id):
		var weapon_type: String = gear["weapon"].type if gear.has("weapon") else "sword"
		class_id = {"sword": "sellsword", "bow": "strider", "staff": "ashwright", "axe": "reaver",
			"dagger": "cutthroat", "mace": "oathsworn"}.get(weapon_type, "sellsword")
	grind_xp = data.get("grind_xp", {})
	meal = data.get("meal", "")
	danger_cleared = int(data.get("danger_cleared", 0))
	best_stage = int(data.get("best_stage", 0))
	expeditions = int(data.get("expeditions", 0))
	flags = data.get("flags", {})
	quests = data.get("quests", {})
	quest_prog = data.get("quest_prog", {})
	rep = data.get("rep", {})
	align = data.get("align", {"mercy": 0, "memory": 0})
	world_xp = int(data.get("world_xp", 0))
	world_skills = {}
	for id in data.get("world_skills", {}):
		world_skills[id] = int(data.world_skills[id])      # (JSON hands back floats)
	world_evos = data.get("world_evos", {})
	world_picks = int(data.get("world_picks", 0))
	world_evo_tiers = []
	for t in data.get("world_evo_tiers", []):
		world_evo_tiers.append(int(t))
	world_hp = float(data.get("world_hp", 1.0))
	deaths = int(data.get("deaths", 0))
	# Older saves had no dream value: guess it from how much has happened.
	dream = float(data.get("dream", minf(60.0, deaths * Dream.PER_FALL + expeditions * Dream.PER_EXPEDITION + _quests_done() * Dream.PER_QUEST)))


# --- world level -------------------------------------------------------------

## xp needed to reach a world level (level 1 needs 0). Fights out in the world feed this.
func world_xp_for(level: int) -> int:
	return int(40.0 * pow(level - 1, 1.6))

func world_level() -> int:
	var lv := 1
	while lv < 30 and world_xp >= world_xp_for(lv + 1):
		lv += 1
	return lv

## Skill picks owed for world levels already reached.
func pending_world_picks() -> int:
	return maxi(0, world_level() - 1 - world_picks)


## Evolution tiers owed (offered at the same levels as in the crypt).
func pending_world_evos() -> Array:
	var out: Array = []
	for m in GameData.milestones():
		if world_level() >= int(m.level) and not int(m.tier) in world_evo_tiers:
			out.append(int(m.tier))
	return out


## Gain world xp. Returns true if that was a level up.
func gain_world_xp(amount: int) -> bool:
	var before := world_level()
	world_xp += amount
	return world_level() > before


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
	jewelry = []
	stash = []
	gold = 0
	grind_xp = {}
	flags = {}
	quests = {}
	quest_prog = {}
	rep = {}
	align = {"mercy": 0, "memory": 0}
	world_xp = 0
	world_hp = 1.0
	deaths = 0
	dream = 0.0
	save()
