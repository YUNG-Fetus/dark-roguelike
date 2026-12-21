extends Node
## Checks the overworld: the map is connected, people can be talked to, quests and fights work.
##   godot --headless --path . res://tests/world.tscn
var main
var failures := 0

## Keep choosing the first option of the conversation until it ends.
func _talk_through(w: World, limit := 8) -> void:
	for i in limit:
		if not w.talking:
			return
		w._pick(0)

func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAIL: ", what)

func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	Home.new_game(OS.get_environment("WORLD_CLASS") if OS.get_environment("WORLD_CLASS") != "" else "strider")
	Run.clear_run()
	main.show_start()          # (rebuilds the world for this new character)
	for i in 3:
		await get_tree().process_frame
	var w: World = main.world
	check(w != null, "world exists")
	check(Home.flags.get("intro_done", false) == false and w.talking, "intro dialogue opens on a new life")
	_talk_through(w)
	check(not w.talking, "intro closes")
	_check_map(w)
	await _check_story(w)
	await _check_fights(w)
	_check_save()
	print("WORLD DONE, failures: ", failures)
	get_tree().quit(1 if failures > 0 else 0)

## Every important place can be walked to from the start.
func _check_map(w: World) -> void:
	var reach := {}
	var start := WorldData.PLAYER_START
	var queue := [start]
	reach[start] = true
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if reach.has(n) or w._blocked_tile(n.x, n.y):
				continue
			reach[n] = true
			queue.append(n)
	for id in WorldData.NPCS:
		var t: Vector2i = WorldData.NPCS[id].tile
		check(reach.has(t) or reach.has(t + Vector2i(0, 1)) or reach.has(t + Vector2i(1, 0)), "can reach " + id)
	for b in WorldData.BUILDINGS:
		check(reach.has(WorldData.building_door(b)), "can reach door of " + b.id)
	check(reach.has(Vector2i(36, 10)), "can reach the stair")
	for poi in WorldData.POIS:
		check(reach.has(poi.tile), "can reach " + poi.id)
	for id in WorldData.BOSSES:
		check(reach.has(WorldData.BOSSES[id].tile), "can reach boss " + id)
	var per_zone := {}
	for mob in w.mobs:
		per_zone[mob.zone] = per_zone.get(mob.zone, 0) + 1
	print("mobs per zone: ", per_zone)
	print("reachable tiles: ", reach.size(), " of ", WorldData.W * WorldData.H)

func _check_story(w: World) -> void:
	# Talk to everyone: no crash, every node has text.
	for id in WorldData.NPCS:
		var node := WorldStory.talk(id)
		check(node.has("text") and node.text != "", "dialogue for " + id)
	# Aldric first meeting -> quest.
	w._open_dialog(WorldStory.talk("aldric"))
	_talk_through(w)
	check(int(Home.quests.get("face", 0)) == 1, "quest 'face' started")
	check(not w.talking, "dialogue closed")
	# Fight in the fields until the quest is ready.
	var tries := 0
	while int(Home.quests.get("face", 0)) == 1 and tries < 12:
		tries += 1
		await _fight_one(w, "fields")
	check(int(Home.quests.get("face", 0)) == 2, "quest 'face' ready after fights (state %s)" % str(Home.quests.get("face", 0)))
	w._open_dialog(WorldStory.talk("aldric"))
	_talk_through(w)
	check(int(Home.quests.get("face", 0)) == 3, "quest 'face' handed in")
	print("world level ", Home.world_level(), " xp ", Home.world_xp, " gold ", Home.gold, " memory ", Home.align.memory)
	# The other quests offer themselves.
	for id in ["gant", "seraphine"]:
		var node := WorldStory.talk(id)
		check(node.choices.size() > 0 and "quest" in str(node.choices), id + " offers a quest")
	w._open_dialog(WorldStory.talk("gant"))
	_talk_through(w)
	check(int(Home.quests.get("wood", 0)) == 1, "wood quest started")
	w._refresh_bosses()
	var found := false
	for mob in w.mobs:
		if mob.boss == "sorn":
			found = true
	check(found, "Captain Sorn appears")
	w._close_dialog()

## Start one fight with a mob of a zone and run it to the end.
func _fight_one(w: World, zone_id: String, force_boss := "") -> bool:
	var mob = null
	for m in w.mobs:
		if m.alive and ((force_boss != "" and m.boss == force_boss) or (force_boss == "" and m.zone == zone_id and m.boss == "")):
			mob = m
			break
	check(mob != null, "found a mob in " + zone_id)
	if mob == null:
		return false
	w._start_fight(mob)
	await get_tree().process_frame
	var t := 0
	var last_hp := 0.0
	while main.battle != null and t < 60000:
		main.battle._process(0.05)
		t += 1
		if main.battle != null:
			last_hp = Run.hp
	if OS.get_environment("WORLD_VERBOSE") != "":
		print("   fight in %s lasted %.0fs, hero hp left %d" % [zone_id, t * 0.05, roundi(last_hp)])
	check(main.battle == null, "fight in %s ended" % zone_id)
	await get_tree().process_frame
	return not (Home.deaths > 0 and w.talking)

func _check_fights(w: World) -> void:
	w._close_dialog()
	var rounds := int(OS.get_environment("WORLD_FIGHTS")) if OS.get_environment("WORLD_FIGHTS") != "" else 3
	for z in ["fields", "greywood", "moor", "stair", "chapel"]:
		var wins := 0
		var hp_left := 0.0
		for i in rounds:
			Home.world_hp = 1.0
			Run.clear_run()
			var d0 := Home.deaths
			await _fight_one(w, z)
			if Home.deaths == d0:
				wins += 1
				hp_left += Home.world_hp
			w._close_dialog()
			w.talking = false
			for mob in w.mobs:
				if mob.zone == z and not mob.alive:
					mob.alive = true
		print("zone %-9s won %d of %d   hp left on wins: %d%%" % [z, wins, rounds, 100.0 * hp_left / maxf(1.0, wins)])
	for boss in ["sorn", "tender", "echo"]:
		Home.quests[WorldData.BOSSES[boss].quest] = 1
		Home.flags.erase("boss_" + boss)
		w._refresh_bosses()
		var wins := 0
		for i in rounds:
			Home.world_hp = 1.0
			Run.clear_run()
			var d0 := Home.deaths
			await _fight_one(w, WorldData.BOSSES[boss].zone, boss)
			if Home.deaths == d0:
				wins += 1
				Home.flags.erase("boss_" + boss)
				Home.quests[WorldData.BOSSES[boss].quest] = 1
				w._refresh_bosses()
			w._close_dialog()
			w.talking = false
		print("boss %-8s won %d of %d" % [boss, wins, rounds])

func _check_save() -> void:
	Home.save()
	var q: Dictionary = Home.quests.duplicate(true)
	Home.quests = {}
	Home.load_save()
	check(Home.quests.size() == q.size(), "quests survive a save")
