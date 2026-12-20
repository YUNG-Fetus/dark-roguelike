class_name Gear
extends RefCounted
## Rules about WHAT you wear and WHERE (the "paper doll").
##
## Worn gear is a Dictionary: position -> item. A position is the kind of item
## for single slots ("helm", "chest") and kind + number for repeated ones
## ("ring_1" .. "ring_10", "bracelet_1" .. "bracelet_6", "chain_1", "charm_2").
## All the kinds are listed in data/slots.json; how each one rolls is in data/items.json.

const KINDS_JEWELRY := ["ring", "bracelet", "amulet", "chain", "charm"]


static func kinds() -> Dictionary:
	return GameData.slots().kinds


static func kind_name(kind: String) -> String:
	return kinds()[kind].name


## All positions of a kind: ["ring_1", ..., "ring_10"] or just ["helm"].
static func positions(kind: String) -> Array:
	var count: int = kinds()[kind].count
	if count <= 1:
		return [kind]
	var out := []
	for i in count:
		out.append("%s_%d" % [kind, i + 1])
	return out


## Every position on the doll, in display order (kinds in data/slots.json order).
static func all_positions() -> Array:
	var out := []
	for kind in kinds():
		out.append_array(positions(kind))
	return out


## "ring_3" -> "ring".
static func kind_of(pos: String) -> String:
	if kinds().has(pos):
		return pos
	return pos.substr(0, pos.rfind("_"))


## "ring_3" -> 3 (1 for single positions).
static func index_of(pos: String) -> int:
	if kinds().has(pos):
		return 1
	return int(pos.substr(pos.rfind("_") + 1))


static func pos_name(pos: String) -> String:
	var kind := kind_of(pos)
	if kinds()[kind].count <= 1:
		return kind_name(kind)
	return "%s %d" % [kind_name(kind), index_of(pos)]


static func is_jewelry(item: Dictionary) -> bool:
	return item.slot in KINDS_JEWELRY


## Items that live in the jewelry pouch rather than the backpack.
static func pouch_kind(item: Dictionary) -> bool:
	return is_jewelry(item)


# --- which positions currently work -------------------------------------------

## Is this position doing anything right now?
## * Plate gauntlets leave room for only ONE ring per hand (ring_1 and ring_6).
## * The belt decides how many charms hang from it: 1, or 2 for a Rare belt, 3 for a Legendary.
static func position_active(gear: Dictionary, pos: String) -> bool:
	var kind := kind_of(pos)
	var n := index_of(pos)
	if kind == "ring" and gear.has("gauntlets"):
		return n == 1 or n == 6
	if kind == "charm":
		var belt: Dictionary = gear.get("belt", {})
		var allowed := 1
		if not belt.is_empty():
			allowed = 3 if belt.rarity >= 3 else (2 if belt.rarity >= 2 else 1)
		return n <= allowed
	return true


static func inactive_reason(gear: Dictionary, pos: String) -> String:
	var kind := kind_of(pos)
	if kind == "ring":
		return "Blocked by gauntlets"
	if kind == "charm":
		return "Needs a better belt"
	return ""


## The position a new item goes to: the first free active one, otherwise the
## weakest worn item of that kind (so wearing a ring never fails).
static func target_position(gear: Dictionary, item: Dictionary) -> String:
	var free := ""
	var worst := ""
	var worst_score := INF
	for pos in positions(item.slot):
		if not gear.has(pos):
			if free == "" and position_active(gear, pos):
				return pos
			if free == "":
				free = pos
			continue
		var score := item_score(gear[pos])
		if score < worst_score:
			worst_score = score
			worst = pos
	return free if free != "" else worst


## A rough "how good is this" number, used to pick what to replace.
static func item_score(item: Dictionary) -> float:
	var s: float = item.attack * 2.0 + item.armor * 1.5 + item.hp * 0.2 + item.rarity * 3.0 + item.get("plus", 0)
	for a in item.affixes:
		s += float(a.value) * 0.5
	return s


# --- the real numbers ------------------------------------------------------------

## The worn items that count, each with a multiplier:
##   {"pos", "item", "mult"}
## Rules that live here:
##   * positions that are blocked (see position_active) do nothing
##   * a matched pair of pauldrons or vambraces (same name) gives +10% to both
##   * identical bracelets on one wrist stack: the 2nd gives 75%, the 3rd 50%
static func active_entries(gear: Dictionary) -> Array:
	var out := []
	for pos in gear:
		if not position_active(gear, pos):
			continue
		out.append({"pos": pos, "item": gear[pos], "mult": 1.0})
	# Matched pairs.
	for pair in [["pauldron_l", "pauldron_r"], ["vambrace_l", "vambrace_r"]]:
		if gear.has(pair[0]) and gear.has(pair[1]) and gear[pair[0]].name == gear[pair[1]].name:
			for e in out:
				if e.pos in pair:
					e.mult *= 1.1
	# Bracelet stacks, per wrist (positions 1-3 left, 4-6 right).
	var seen := {}
	for e in out:
		if kind_of(e.pos) != "bracelet":
			continue
		var wrist := 0 if index_of(e.pos) <= 3 else 1
		var key := "%d|%s|%s" % [wrist, e.item.name, e.item.affixes[0].key if not e.item.affixes.is_empty() else ""]
		var n: int = seen.get(key, 0)
		seen[key] = n + 1
		e.mult *= [1.0, 0.75, 0.5][mini(n, 2)]
	return out


## 0 light, 1 medium, 2 heavy: the heaviest armor piece you wear (-1 if none).
static func weight_class(gear: Dictionary) -> int:
	var heaviest := -1
	for pos in gear:
		var w: int = gear[pos].get("weight", -1)
		heaviest = maxi(heaviest, w)
	return heaviest


## How many rings count (for Ring Strain).
static func active_ring_count(gear: Dictionary) -> int:
	var n := 0
	for pos in gear:
		if kind_of(pos) == "ring" and position_active(gear, pos):
			n += 1
	return n


## Hero look: position -> tier (1 Common .. 4 Legendary) for every worn item.
static func outfit(gear: Dictionary) -> Dictionary:
	var out := {}
	for pos in gear:
		out[pos] = gear[pos].rarity + 1
	return out
