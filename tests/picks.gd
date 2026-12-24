extends Node
## Level-ups in the world offer skill cards (and evolutions), keep them, and save them.
##   xvfb-run -a godot --rendering-driver opengl3 --path . res://tests/picks.tscn
var main
var failures := 0
var finished := false

func _finish() -> void:
	finished = true

func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAIL: ", what)

func snap(name: String) -> void:
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	get_viewport().get_texture().get_image().save_png("/tmp/shots/%s.png" % name)

func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	Home.new_game("sellsword")
	Run.clear_run()
	main.show_start()
	for i in 3:
		await get_tree().process_frame
	var w: World = main.world
	Home.flags["intro_done"] = true
	w.talking = false
	w.suspend()
	Home.gain_world_xp(Home.world_xp_for(6))      # straight to level 6: 5 picks and an evolution
	check(Home.pending_world_picks() == 5, "five picks owed, got %d" % Home.pending_world_picks())
	check(Home.pending_world_evos() == [1], "tier 1 evolution owed")
	main.show_world_picks(_finish)
	await snap("pick_skill")
	var guard := 0
	while not finished and guard < 20:
		guard += 1
		if main.level_choices.size() > 0:
			main.pick_level(0)
		elif main.evo_choices.size() > 0:
			await snap("pick_evolution")
			main.pick_evolution(0)
		await get_tree().process_frame
	check(finished, "all picks finish (guard %d, picks %d)" % [guard, Home.world_picks])
	check(Home.pending_world_picks() == 0 and Home.pending_world_evos().is_empty(), "nothing left owed")
	check(Home.world_skills.size() > 0 and Home.world_evos.size() == 1, "picks stored")
	Run.clear_run()
	check(Run.skills.size() == Home.world_skills.size(), "skills survive clear_run")
	# Save and load keeps them.
	Home.save()
	var skills_before := Home.world_skills.duplicate()
	Home.world_skills = {}
	Home.load_save()
	check(Home.world_skills == skills_before, "skills survive save and load")
	print("PICKS DONE, failures: ", failures)
	get_tree().quit(1 if failures > 0 else 0)
