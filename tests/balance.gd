extends Node
## Balance check: a reasonably smart bot plays many expeditions from a FRESH character
## (no meta or grind progress) and prints the win rate and where it dies.
##   godot --headless --path . res://tests/balance.tscn
## Optional: set env BALANCE_RUNS (default 24) and BALANCE_DANGER (default 0).
var main
var battle_seconds := 0.0   # game time spent in fights during the current run
const NODE_PRIORITY := ["Elite Hunt", "Skirmish", "Forgotten Cache", "Campfire", "Wandering Merchant", "Strange Encounter", "The Hollow Knight"]

func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	var runs := int(OS.get_environment("BALANCE_RUNS")) if OS.get_environment("BALANCE_RUNS") != "" else 24
	var danger := int(OS.get_environment("BALANCE_DANGER"))
	var wins := 0
	var stage_counts := {}
	var levels := 0
	var total_secs := 0.0
	var win_secs := 0.0
	var per_class := {}
	for r in runs:
		Meta.reset()
		var ids := GameData.classes().keys()
		var class_id: String = OS.get_environment("BALANCE_CLASS") if OS.get_environment("BALANCE_CLASS") != "" else ids[r % ids.size()]
		Home.new_game(class_id)
		Run.clear_run()
		Home.danger_cleared = 2
		battle_seconds = 0.0
		var result := await _play(danger)
		result["class"] = class_id
		total_secs += battle_seconds
		if result.won:
			win_secs += battle_seconds
		per_class[class_id] = per_class.get(class_id, []) + [1 if result.won else 0]
		wins += 1 if result.won else 0
		stage_counts[result.stage] = stage_counts.get(result.stage, 0) + 1
		levels += result.level
	print("BALANCE danger=%d runs=%d wins=%d (%.0f%%) avg level %.1f  died-at-stage %s" % [danger, runs, wins, 100.0 * wins / runs, float(levels) / runs, str(stage_counts)])
	print("   fight time per run: avg %.1f min (winning runs %.1f min). Add roughly 3 to 5 min of menus and choices." % [total_secs / runs / 60.0, win_secs / maxf(1.0, wins) / 60.0])
	for id in per_class:
		print("   ", id, ": ", per_class[id].reduce(func(a, b): return a + b, 0), " of ", per_class[id].size(), " won")
	get_tree().quit()

func _play(danger: int) -> Dictionary:
	main.start_expedition(danger)
	var focus: String = ["fire", "blade", "ward", "poison", "lightning", "holy", "beast", "curse", "shadow", "frost", "blood"].pick_random()
	for guard in 800:
		await get_tree().process_frame
		if main.battle != null:
			var t := 0
			while main.battle != null and t < 100000:
				main.battle._process(0.05)
				battle_seconds += 0.05
				t += 1
			if main.battle != null:
				var b = main.battle
				print("STUCK battle: queue ", b.queue.size(), " enemies ", b.enemies.size(), " hero ", b.hero.pos, " hp ", Run.hp, " kind ", b.kind, " win_time ", b.win_time, " first enemy ", b.enemies[0].type if b.enemies.size() > 0 else "-", " ", b.enemies[0].pos if b.enemies.size() > 0 else "")
				return {"won": false, "stage": -9, "level": Run.level}
			continue
		var buttons := []
		_collect(main.content, buttons)
		var texts: Array = buttons.map(func(x): return x.text.split("\n")[0])
		if "Return to Embervale" in texts:
			var won: bool = main.content.get_children().any(func(c): return c is Label and c.text == "The crypt is yours")
			var res := {"won": won, "stage": Run.stage + 1, "level": Run.level}
			buttons[texts.find("Return to Embervale")].pressed.emit()
			return res
		if main.level_choices.size() > 0:
			var best := 0
			for i in main.level_choices.size():
				if focus in GameData.skills()[main.level_choices[i].id].tags:
					best = i
					break
			main.pick_level(best)
			continue
		if main.evo_choices.size() > 0:
			main.pick_evolution(0)
			continue
		# gear: wear anything that improves both damage and toughness a bit
		var equipped := false
		for item in (Run.new_loot + Run.backpack).duplicate():
			var diff := Run.compare(item)
			if diff.x + diff.y > 0 and diff.x >= -3 and diff.y >= -3:
				Run.equip(item)
				equipped = true
		if equipped:
			main.show_spoils("")
			await get_tree().process_frame
			continue
		# pick the best node by priority
		var picked: Button = null
		for want in NODE_PRIORITY:
			for i in buttons.size():
				if texts[i].strip_edges() == want:
					picked = buttons[i]
					break
			if picked != null:
				break
		if picked == null:
			var usable := buttons.filter(func(b): return not b.disabled and not b.text.begins_with("Scrap") and not b.text.begins_with("Buy") and not b.text.begins_with("Equip") and not b.text.begins_with("Reroll"))
			picked = usable[0] if usable.size() > 0 else buttons[0]
		picked.pressed.emit()
	return {"won": false, "stage": -1, "level": Run.level}

func _collect(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c is Button and not c.is_queued_for_deletion():
			out.append(c)
		_collect(c, out)
