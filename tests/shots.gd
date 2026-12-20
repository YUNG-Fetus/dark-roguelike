extends Node
## Takes screenshots of key screens into /tmp/shots (needs a display, e.g. xvfb-run).
var main
func snap(name: String, scroll := 0) -> void:
	main.content.get_parent().scroll_vertical = scroll
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/shots/%s.png" % name)
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	Home.reset()
	main.show_start()
	await snap("classes")
	Home.new_game("sellsword")
	Run.clear_run()
	for i in 7:
		Home.bag.append(ItemFactory.roll_item(i))
	for i in 5:
		Home.stash.append(ItemFactory.roll_item(i))
	for i in 18:
		Home.stash.append(ItemFactory.roll_item(randi() % 6, 1.0))
	# Dress the hero in most slots so the paper doll and the hero sprite show the layers.
	for pos in Gear.all_positions():
		var kind := Gear.kind_of(pos)
		if kind in ["ring", "bracelet", "charm"] and Gear.index_of(pos) > 4:
			continue
		if kind in ["weapon", "offhand"]:
			continue
		Home.gear[pos] = ItemFactory.make_item(kind, randi() % 4, 3)
	Home.gold = 340
	Home.grind_xp = {"blade": 700.0, "fire": 300.0, "scavenging": 120.0, "ward": 2000.0}
	Run.clear_run()
	main.hub.show_hub()
	await snap("hub")
	main.hub.show_location("stash")
	await snap("stash")
	await snap("stash_doll", 330)
	await snap("stash_list", 900)
	main.hub.eq.selected = Home.bag[0]
	main.hub.eq.tab = "jewelry"
	main.hub.show_location("stash")
	await snap("jewelry")
	main.hub.eq.tab = "weapons"
	main.hub.eq.selected = {}
	main.hub.show_location("stash")
	await snap("weapons")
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
