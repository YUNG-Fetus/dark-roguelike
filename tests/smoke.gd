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
	for weapon in ["sword", "bow", "staff", "axe"]:
		await _run_once(weapon)
	print("SMOKE DONE")
	get_tree().quit()

func _run_once(weapon: String) -> void:
	main.start_run(weapon)
	var focus: String = GameData.tags().keys().pick_random()
	for guard in 600:
		await get_tree().process_frame
		if main.battle != null:
			var t := 0
			while main.battle != null and t < 30000:
				main.battle._process(0.05)
				t += 1
			continue
		var buttons := []
		_collect(main.content, buttons)
		if buttons.is_empty():
			print("ERROR: no buttons on screen")
			return
		var texts: Array = buttons.map(func(x): return x.text.split("\n")[0])
		if "New run" in texts:
			print(weapon, " focus=", focus, " END stage ", Run.stage + 1, " lvl ", Run.level, " kills ", Run.kills,
				" evos ", Run.evolutions.keys(), " tags ", Run.tag_summary())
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
		var pick := buttons.filter(func(x): return not x.disabled and x.text != "Equip" and not x.text.begins_with("Scrap") and not x.text.begins_with("Buy") and not x.text.begins_with("Reroll"))
		(pick.pick_random() if randf() < 0.5 else pick[0]).pressed.emit()
	print("ERROR: guard hit (run never ended)")

func _collect(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c is Button and not c.is_queued_for_deletion():
			out.append(c)
		_collect(c, out)
