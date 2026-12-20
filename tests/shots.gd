extends Node
## Takes screenshots of key screens into /tmp/shots (needs a display, e.g. xvfb-run).
var main
func snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/shots/%s.png" % name)
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.start_run("sword")
	for id in ["ember", "cinder", "edge", "haste", "viper", "static"]:
		Run.skills[id] = 2
	Run.level = 5
	Run.refresh()
	main.show_level_up(func(): pass)
	await get_tree().process_frame
	await snap("levelup")
	main.show_evolution(1, func(): pass)
	await get_tree().process_frame
	await snap("evolution")
	get_tree().quit()
