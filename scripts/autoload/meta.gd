extends Node
## Progress that is kept between runs: Ember Shards and the meta tree.
##
## Autoload (reach it anywhere as `Meta`). It saves to a small JSON file in
## Godot's "user://" folder. On the web build the browser stores it for you,
## so your shards survive refreshing the page (but not clearing site data).

const SAVE_PATH := "user://save.json"

var shards := 0           # the currency you spend in the meta tree
var ranks := {}           # meta node id -> how many times you bought it
var best_stage := 0
var runs := 0


func _ready() -> void:
	load_save()


## Total bonus for one effect key, e.g. bonus("max_hp") adds up every
## rank of every meta node that gives max_hp.
func bonus(key: String) -> float:
	var total := 0.0
	var nodes := GameData.meta_nodes()
	for id in ranks:
		if nodes.has(id) and nodes[id].effects.has(key):
			total += nodes[id].effects[key] * ranks[id]
	return total


func rank(id: String) -> int:
	return ranks.get(id, 0)


## Each rank costs more than the last: cost * (rank + 1).
func cost(id: String) -> int:
	return roundi(GameData.meta_nodes()[id].cost * (rank(id) + 1))


func missing_requirement(id: String) -> String:
	var nodes := GameData.meta_nodes()
	for req_id in nodes[id].requires:
		if rank(req_id) < nodes[id].requires[req_id]:
			return "Needs %s rank %d" % [nodes[req_id].name, nodes[id].requires[req_id]]
	return ""


func can_buy(id: String) -> bool:
	var node: Dictionary = GameData.meta_nodes()[id]
	return rank(id) < node.max and missing_requirement(id) == "" and shards >= cost(id)


func buy(id: String) -> void:
	if can_buy(id):
		shards -= cost(id)
		ranks[id] = rank(id) + 1
		save()


## Called when a run ends. Returns the shards earned (also saved).
## GUESS: formula, tune it. Deeper runs and wins pay more.
func award_run(won: bool, multiplier := 1.0) -> int:
	var earned := roundi((2 * Run.stage + Run.kills / 4 + Run.level + (25 if won else 0)) * multiplier)
	shards += earned
	runs += 1
	best_stage = max(best_stage, Run.stage + 1)
	save()
	return earned


func save() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"shards": shards, "ranks": ranks, "best_stage": best_stage, "runs": runs}))


func load_save() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if data is Dictionary:
		shards = int(data.get("shards", 0))
		best_stage = int(data.get("best_stage", 0))
		runs = int(data.get("runs", 0))
		ranks = {}
		for id in data.get("ranks", {}):
			ranks[id] = int(data.ranks[id])


## Wipes all saved progress (used by the Reset button on the meta screen).
func reset() -> void:
	shards = 0
	ranks = {}
	best_stage = 0
	runs = 0
	save()
