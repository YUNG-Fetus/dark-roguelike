extends Node
## Takes screenshots of key screens into /tmp/shots (needs a display, e.g. xvfb-run).
var main
func snap(name: String) -> void:
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/shots/%s.png" % name)
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	Home.new_game("sword")
	for i in 7:
		Home.bag.append(ItemFactory.roll_item(i))
	for i in 5:
		Home.stash.append(ItemFactory.roll_item(i))
	Home.gear["helm"] = ItemFactory.roll_item(2, 0.0, 2, "helm")
	Home.gold = 340
	Home.grind_xp = {"blade": 700.0, "fire": 300.0, "scavenging": 120.0, "ward": 2000.0}
	main.hub.show_hub()
	await snap("hub")
	main.hub.show_location("stash")
	main.hub.selected = Home.bag[0]
	main.hub.show_location("stash")
	await snap("stash")
	main.hub.show_location("trainer")
	await snap("trainer")
	main.hub.show_location("shop")
	await snap("shop")
	main.hub.show_location("gate")
	await snap("gate")
	main.start_expedition(0)
	for id in ["ember", "cinder", "edge", "haste", "viper", "static"]:
		Run.skills[id] = 2
	Run.level = 5
	Run.refresh()
	main.show_level_up(func(): pass)
	await snap("levelup")
	main.show_spoils("Test")
	await snap("spoils")
	main.start_battle("battle")
	main.battle.game_speed = 1.0
	for i in 150:
		await get_tree().process_frame
	await snap("battle")
	get_tree().quit()
