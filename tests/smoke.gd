extends Node
## Automated playthrough used to check nothing is broken. Run from a terminal:
##   godot --headless --path . res://tests/smoke.tscn
## It plays full runs with every weapon by clicking through the real screens,
## fast-forwarding the battles, and prints a summary line per run.
var main

func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	_check_items()
	_check_old_save()
	await _check_class_modes()
	for class_id in GameData.classes():
		if OS.get_environment("SMOKE_ONLY") != "" and class_id != OS.get_environment("SMOKE_ONLY"):
			continue
		Home.new_game(class_id)
		Run.clear_run()
		for expedition in (int(OS.get_environment("SMOKE_EXPS")) if OS.get_environment("SMOKE_EXPS") != "" else 2):      # two expeditions in a row, with a hub visit between
			await _run_once(class_id)
			await _visit_hub()
	_check_save_roundtrip()
	await _check_full_outfit()
	print("SMOKE DONE")
	get_tree().quit()

func _run_once(weapon: String) -> void:
	main.start_expedition(0)
	Run.seep = [5.0, 50.0, 90.0].pick_random()      # exercise low, mid and high seep behaviours
	Run.refresh()
	var focus: String = GameData.tags().keys().pick_random()
	for guard in 600:
		await get_tree().process_frame
		if main.battle != null:
			var t := 0
			while main.battle != null and t < 30000:
				main.battle._process(0.05)
				t += 1
			if main.battle != null:     # a fight that never ends is a bug
				var b = main.battle
				print("ERROR: stuck battle, class ", Run.class_id, " seep ", roundi(Run.seep), " kind ", b.kind, " queue ", b.queue.size(), " enemies ", b.enemies.size(),
					" hero hp ", roundi(Run.hp), " hero pos ", b.hero.pos, " allies ", b.allies.size(), " first enemy ",
					(str(b.enemies[0].type) + " " + str(b.enemies[0].pos) + " hp " + str(roundi(b.enemies[0].hp))) if b.enemies.size() > 0 else "-")
				get_tree().quit()
				return
			continue
		var buttons := []
		_collect(main.content, buttons)
		if buttons.is_empty():
			print("ERROR: no buttons on screen")
			return
		var texts: Array = buttons.map(func(x): return x.text.split("\n")[0])
		if "Return to Embervale" in texts:
			print(weapon, " seep=", roundi(Run.seep), " focus=", focus, " END stage ", Run.stage + 1, " lvl ", Run.level, " kills ", Run.kills,
				" evos ", Run.evolutions.keys(), " tags ", Run.tag_summary())
			buttons[texts.find("Return to Embervale")].pressed.emit()
			return
		if main.level_choices.size() > 0:
			if main.level_choices.size() < 5:
				print("WARN only %d level cards" % main.level_choices.size())
			var best := 0
			for i in main.level_choices.size():
				if focus in GameData.skills()[main.level_choices[i].id].tags:
					best = i
					break
			main.pick_level(best)
			continue
		if main.evo_choices.size() > 0:
			if main.evo_choices.size() != 3:
				print("WARN evo cards ", main.evo_choices.size())
			main.pick_evolution(0)
			continue
		var equip := buttons.filter(func(x): return x.text == "Equip")
		if equip.size() > 0 and randf() < 0.7:
			equip[0].pressed.emit()
			continue
		var pick := buttons.filter(func(x): return not x.disabled and x.text != "Equip" and x.text != "Equipment" and not x.text.begins_with("Scrap") and not x.text.begins_with("Buy") and not x.text.begins_with("Reroll"))
		(pick.pick_random() if randf() < 0.5 else pick[0]).pressed.emit()
	print("ERROR: guard hit (run never ended)")

func _collect(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c is Button and not c.is_queued_for_deletion():
			out.append(c)
		_collect(c, out)


## Open every place on the map and press a few buttons to make sure nothing errors.
func _visit_hub() -> void:
	main.hub.show_hub()
	await get_tree().process_frame
	for id in GameData.hub().locations:
		main.hub.show_location(id)
		await get_tree().process_frame
		for i in 4:
			var buttons := []
			_collect(main.content, buttons)
			var usable := buttons.filter(func(b): return not b.disabled and not b.text.begins_with("Back") and not b.text.begins_with("Start over") and not b.text.begins_with("Approach") and not b.text.begins_with("Depart") and b.text != "")
			if id == "gate":
				break
			if usable.is_empty():
				break
			usable.pick_random().pressed.emit()
			await get_tree().process_frame
	print("   hub ok. gold ", Home.gold, " bag ", Home.bag.size(), " stash ", Home.stash.size(),
		" skills ", Home.grind_xp.keys().map(func(k): return "%s%d" % [k, Home.skill_level(k)]))
	main.hub.show_hub()


func _check_save_roundtrip() -> void:
	Home.save()
	var gold := Home.gold
	var bag := Home.bag.size()
	Home.load_save()
	if Home.gold != gold or Home.bag.size() != bag:
		print("ERROR: save roundtrip changed data")
	for item in Home.bag + Home.gear.values():
		if not item.rarity is int:
			print("ERROR: item rarity is not an int after load")
			return
	print("save roundtrip ok")


## Every kind of gear rolls sensible items at every rarity and depth.
func _check_items() -> void:
	var bad := 0
	for kind in GameData.slots().kinds:
		for rarity in 4:
			for stage in [0, 3, 6]:
				var item := ItemFactory.make_item(kind, rarity, stage)
				if item.name == "" or item.slot != kind or item.value < 1:
					bad += 1
					print("ERROR: bad item ", item)
				for a in item.affixes:
					if not GameData.AFFIXES.has(a.key) or a.value < 1:
						bad += 1
						print("ERROR: bad affix ", item)
				if item.slot != "weapon" and item.slot != "offhand" and ItemFactory.describe(item).size() == 0 and rarity > 0:
					print("WARN: empty item card ", item.name)
	print("item kinds ok (", GameData.slots().kinds.size(), " kinds), bad=", bad)


## An old (version 1) save must load: four gear slots, no class, no jewelry pouch.
func _check_old_save() -> void:
	var old_ring := {"id": 5, "slot": "trinket", "rarity": 1, "name": "Old Ring", "type": "", "attack": 0, "armor": 0, "hp": 0,
		"affixes": [{"key": "crit", "value": 6}, {"key": "hp", "value": 12}], "power": "", "power_text": "", "value": 9, "plus": 1}
	var old := {"started": true, "gold": 77, "meal": "", "danger_cleared": 1, "best_stage": 3, "expeditions": 4,
		"grind_xp": {"blade": 120.0}, "shop_stock": [],
		"gear": {
			"weapon": {"id": 1, "slot": "weapon", "rarity": 1, "name": "Keen Bow", "type": "bow", "attack": 8, "armor": 0, "hp": 0, "affixes": [], "power": "", "power_text": "", "value": 10, "plus": 0},
			"helm": {"id": 2, "slot": "helm", "rarity": 0, "name": "Iron Helm", "type": "", "attack": 0, "armor": 3, "hp": 0, "affixes": [], "power": "", "power_text": "", "value": 5, "plus": 0},
			"armor": {"id": 3, "slot": "armor", "rarity": 2, "name": "Steel Mail", "type": "", "attack": 0, "armor": 5, "hp": 12, "affixes": [{"key": "hp", "value": 20}], "power": "", "power_text": "", "value": 30, "plus": 0},
			"trinket": {"id": 4, "slot": "trinket", "rarity": 2, "name": "Silver Ring", "type": "", "attack": 0, "armor": 0, "hp": 0, "affixes": [{"key": "crit", "value": 7}], "power": "", "power_text": "", "value": 30, "plus": 0}},
		"bag": [old_ring, {"id": 6, "slot": "armor", "rarity": 0, "name": "Rusty Jerkin", "type": "", "attack": 0, "armor": 3, "hp": 8, "affixes": [], "power": "", "power_text": "", "value": 5, "plus": 0}],
		"stash": []}
	var json := JSON.stringify(old)
	Home.load_from(JSON.parse_string(json))      # goes through JSON so numbers are floats like a real save
	var ok: bool = Home.gold == 77 and Home.class_id == "strider" and Home.gear.has("chest") and Home.gear.has("charm_1") \
		and Home.gear.has("helm") and Home.gear.weapon.type == "bow" and Home.jewelry.size() == 1 and Home.bag.size() == 1 \
		and Home.bag[0].slot == "chest" and Home.grind_xp.blade == 120.0
	print("old save migration ", "ok" if ok else "ERROR: old save did not migrate: " + str(Home.gear.keys()) + " class " + Home.class_id)
	Run.clear_run()
	print("   old save power: ", roundi(Run.stats.dps * 10) / 10.0, " dps, ", roundi(Run.stats.max_hp), " hp")


## Wear something in every one of the 45 positions and make sure the numbers stay sane.
func _check_full_outfit() -> void:
	Home.new_game("sellsword")
	for pos in Gear.all_positions():
		var kind := Gear.kind_of(pos)
		Home.gear[pos] = ItemFactory.make_item(kind, 2, 4)
	Run.clear_run()
	var s: Dictionary = Run.stats
	var ok: bool = s.max_hp > 100.0 and s.dps > 0.0 and s.crit <= 0.8 and s.dodge <= 0.5 and is_finite(s.toughness)
	print("full outfit (", Home.gear.size(), " items) ", "ok" if ok else "ERROR", ": dps ", roundi(s.dps), " hp ", roundi(s.max_hp), " armor ", roundi(s.armor),
		" crit ", roundi(s.crit * 100), "% rings counted ", Gear.active_ring_count(Home.gear), " strain ", s.ring_strain)
	Home.gear.gauntlets = ItemFactory.make_item("gauntlets", 1, 2)
	Run.clear_run()
	print("   with gauntlets rings counted: ", Gear.active_ring_count(Home.gear), " (should be 2)")
	# Equipment screen: draw every tab with a full inventory and press a few buttons.
	for i in 30:
		Home.stash.append(ItemFactory.roll_item(3, 1.0))
	for t in ["body", "jewelry", "weapons"]:
		main.hub.eq.tab = t
		main.hub.show_location("stash")
		await get_tree().process_frame
	print("equipment screen ok")


## Every class fights one stage-6 style battle at low, mid and high seep, and we
## report which class features fired (allies, flower patches, forge heat, Lay on Hands...).
func _check_class_modes() -> void:
	for class_id in GameData.classes():
		var line: String = class_id.rpad(11)
		for seep in [5.0, 50.0, 95.0]:
			Home.new_game(class_id)
			Run.clear_run()
			main.start_expedition(0)
			Run.stage = 4
			Run.seep = seep
			Run.level = 10
			Run.refresh()
			Run.hp = Run.stats.max_hp * 0.25 if class_id == "oathsworn" else Run.stats.max_hp   # so Lay on Hands can fire
			main.start_battle("battle")
			var b = main.battle
			var most_allies := 0
			var most_patches := 0
			var t := 0
			while main.battle != null and t < 20000:
				b._process(0.05)
				most_allies = maxi(most_allies, b.allies.size())
				most_patches = maxi(most_patches, b.patches.size())
				t += 1
			if main.battle != null:
				print("ERROR: stuck battle in class check ", class_id, " seep ", seep)
				get_tree().quit()
				return
			line += "  seep %2d: hp %3d allies %d patches %2d heat %.2f layon %s riposte %.1f |" % [seep, Run.hp, most_allies, most_patches, b.forge_heat, b.layon_used, b.hero.riposte]
			# Leave the battle summary screen so the next class starts clean.
			main.show_map()
		print(line)
	print("class modes ok")
