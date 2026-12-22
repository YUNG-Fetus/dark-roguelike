extends Node
## Title, save/continue and dialogue checks, with screenshots into /tmp/shots (needs a display, e.g. xvfb-run).
## Prints FAIL lines for anything wrong; "UI DONE, failures: 0" when all is well.
var main
var fails := 0

func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL: ", what)

func snap(name: String, frames := 4) -> void:
	for i in frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/shots/%s.png" % name)

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	if FileAccess.file_exists(Home.SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Home.SAVE_PATH))
	Home.reset()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	# No save yet: the title offers only a beginning.
	check(not Home.has_save(), "no save at first")
	main.show_title()
	await snap("t_title_empty")
	main.show_class_select()
	await snap("t_classes")
	# Start a life, walk into the world, save.
	Meta.reset()
	Home.new_game("sellsword")
	Home.gold = 77
	Home.save()
	check(Home.has_save(), "save exists after new game")
	main.show_title()
	await snap("t_title_continue")
	main.show_new_game()
	await snap("t_confirm")
	# The old save survives until a class is chosen.
	check(Home.read_save().get("gold", 0) == 77, "save intact while confirming")
	# Continue brings the life back.
	Home.gold = 5
	main.show_title()      # reloads from disk
	check(Home.gold == 77, "continue reloads the saved life (gold %d)" % Home.gold)
	main.enter_world()
	for i in 3:
		await get_tree().process_frame
	var w: World = main.world
	check(w.talking, "intro dialogue opens on a new life")
	# The line types out, and the first press only finishes it.
	for i in 3:
		await get_tree().process_frame
	await snap("d_typing_0")
	check(not w._reveal_done or w.dialog_text.visible_characters == -1, "reveal state sane")
	w._dialog_key(KEY_E)
	check(w._reveal_done, "first press finishes the line")
	check(w.talking, "first press does not skip the page")
	w._open_age = 1.0
	w._dialog_key(KEY_E)
	check(w.talking and w.dialog_text.text.begins_with("People turn away"), "second press moves on")
	w._finish_reveal()
	w._open_age = 1.0
	# A key pressed the instant a page opens cannot skip it.
	w._open_age = 0.0
	w._dialog_key(KEY_E)
	check(w.talking, "a page cannot be skipped the moment it opens")
	w._open_age = 1.0
	w._dialog_key(KEY_E)
	check(not w.talking, "intro closes")
	check(Home.flags.get("intro_done", false), "intro flag set")
	# Escape pauses, and pausing saves from the menu.
	w._toggle_pause()
	check(w.paused and w.pause_panel.visible, "pause opens")
	await snap("p_pause")
	w._save_now()
	w._toggle_pause()
	# The same line at each depth of the dream.
	for tier_dream in [0.0, 25.0, 50.0, 80.0]:
		Home.dream = tier_dream
		w._open_dialog(WorldStory.talk("iven"))
		w._finish_reveal()
		await snap("d_iven_%d" % int(tier_dream), 6)
		check(w.dialog_panel.visible and w.dialog_panel.position.y + w.dialog_panel.size.y <= 531.0, "dialog box fits at dream %d" % int(tier_dream))
		w._close_dialog()
	# Rapid re-open leaves no stray buttons.
	w._open_dialog(WorldStory.talk("iven"))
	w._open_dialog(WorldStory.talk("iven"))
	check(w.dialog_choices.get_child_count() == 2, "no stray choice buttons (%d)" % w.dialog_choices.get_child_count())
	w._close_dialog()
	# Numbers about the dream stay out of sight.
	Home.dream = 0.0
	w._update_hud(true)
	check(not ("xp" in w.info_label.text), "no xp numbers in the HUD")
	check(not ("seep" in w._journal_text().to_lower()), "journal never says seep")
	# Exit to title writes the save, and Continue returns.
	w._exit_to_title()
	check(main.world == null, "world is gone at the title")
	check(Home.has_save(), "still a save after exiting")
	print("UI DONE, failures: ", fails)
	get_tree().quit()
