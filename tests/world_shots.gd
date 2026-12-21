extends Node
## Screenshots of the overworld and new enemies into /tmp/shots (needs a display, e.g. xvfb-run).
var main

func snap(name: String, frames := 4) -> void:
	for i in frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/shots/%s.png" % name)

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	Home.new_game("sellsword")
	Run.clear_run()
	main.show_start()
	for i in 3:
		await get_tree().process_frame
	var w: World = main.world
	await snap("w_intro")
	w._pick(0)
	w._pick(0)
	Home.flags["met_aldric"] = true
	await snap("w_town")
	w.hero.pos = w._tile_center(Vector2i(37, 31))
	w._find_interaction()
	await snap("w_aldric")
	w._open_dialog(WorldStory.talk("aldric"))
	await snap("w_dialog")
	w._close_dialog()
	# Out on the roads with a pack in view.
	w.hero.pos = w._tile_center(Vector2i(12, 34))
	w.zone = "fields"
	await snap("w_road", 6)
	w.hero.pos = w._tile_center(Vector2i(9, 38))
	await snap("w_camp", 6)
	w.hero.pos = w._tile_center(Vector2i(36, 12))
	await snap("w_stair", 6)
	w.hero.pos = w._tile_center(Vector2i(60, 34))
	await snap("w_moor", 6)
	w.hero.pos = w._tile_center(Vector2i(15, 12))
	await snap("w_chapel", 6)
	# A fight with all the new foes.
	var all := ["archer", "ghoul", "wraith", "necromancer", "knight", "imp", "spider", "banshee", "wolf", "rat", "bandit", "drowned"]
	Home.quests["face"] = 1
	for i in 3:
		await get_tree().process_frame
	Run.stage = 6
	main.start_field_battle({"pack": all, "label": "Test"}, func(won, b): get_tree().quit())
	for i in 90:
		main.battle._process(0.05)
	await snap("b_new_enemies", 2)
	for i in 40:
		main.battle._process(0.05)
	await snap("b_new_enemies2", 2)
	# Evolved hero.
	Run.evolutions = {"pyromancer": true, "duelist": true}
	for e in GameData.evolutions():
		if GameData.evolutions()[e].tier == 3:
			Run.evolutions[e] = true
			break
	main.battle.queue_free()
	main.battle = null
	main.ui_root.show()
	main._refresh_side()
	await snap("evolved_panel", 4)
	get_tree().quit()
