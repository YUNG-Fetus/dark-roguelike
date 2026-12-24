extends Control
## The game's "director": decides which screen is showing and what happens
## when you click things.
##
## Screens are built from code (not drawn in the editor) so the whole flow
## is readable in one file:
##   start -> map -> (battle | event | campfire | merchant | cache)
##         -> level-up picks -> spoils -> next stage map -> ... -> boss -> end
##
## Every screen function starts with _clear() and then adds labels and
## buttons to the "content" box. Buttons call a function when pressed.

const BattleScene := preload("res://scenes/battle.tscn")

const GOLD := Color("e0a43a")
const DIM := Color("8a8070")
const TEXT := Color("e8dcc8")

var content: VBoxContainer      # the big area on the right
var side_panel: VBoxContainer   # hero info on the left
var ui_root: Control            # everything except the battle
var battle: Node2D = null
var map_choices: Array = []     # node kinds offered this stage
var shop_items: Array = []
var level_choices: Array = []   # so keys 1/2/3 can pick a skill
var level_callback: Callable
var evo_choices: Array = []     # evolution cards currently on screen
var evo_tier := 1
var hub: HubScreens            # the home map and its places (scripts/hub_screens.gd)
var gear_screen: EquipmentScreen   # the paper doll used during an expedition (scripts/equipment_screen.gd)
var in_expedition := false
var side_box: PanelContainer        # the hero panel on the left
var primary: Button                 # the main "go on" button of this screen (Space or Enter presses it)
var world: World = null            # the walkable overworld (scripts/world.gd)
var last_danger := 0                # the danger level you last descended at


func _ready() -> void:
	theme = _make_theme()
	_build_layout()
	hub = HubScreens.new(self)
	gear_screen = EquipmentScreen.new(self, Run)
	show_title()


# ===========================================================================
# LAYOUT
# ===========================================================================

func _build_layout() -> void:
	var bg := ColorRect.new()
	bg.color = Color("0d0a12")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	ui_root = MarginContainer.new()
	ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		ui_root.add_theme_constant_override("margin_" + side, 16)
	add_child(ui_root)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 16)
	ui_root.add_child(columns)

	# Left: hero panel.
	side_box = PanelContainer.new()
	side_box.custom_minimum_size = Vector2(250, 0)
	columns.add_child(side_box)
	side_panel = VBoxContainer.new()
	side_box.add_child(side_panel)

	# Right: scrollable content.
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	columns.add_child(scroll)
	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 10)
	scroll.add_child(content)


# ===========================================================================
# SCREENS
# ===========================================================================

## The title screen: continue your saved life, or start again from the very first life.
func show_title() -> void:
	if world != null:
		world.teardown()
		world = null
	in_expedition = false
	ui_root.show()
	Run.clear_run()
	_clear()
	side_box.visible = false
	_title("The Ninth Dimming")
	_text("A dark crypt lies beneath the village of Embervale, and something below is dreaming.")
	_text("")
	var saved := Home.has_save()
	if saved:
		Home.load_save()
		primary = _button(content, "Continue    (%s)" % Home.save_summary(), func():
			Run.clear_run()
			hub.show_hub())
	var new_label := "New game" if saved else "Begin"
	var new_btn := _button(content, new_label, show_new_game if saved else show_class_select)
	if not saved:
		primary = new_btn
	_text("")
	_text("Build: %s" % GameData.build_id(), DIM)


## Asked before a saved life is thrown away.
func show_new_game() -> void:
	_clear()
	side_box.visible = false
	_title("Start a new game?")
	_text("This begins again from the very first life. Your saved life (%s), its gear, gold and everything you have unlocked will be erased." % Home.save_summary())
	_text("Nothing is erased until you pick a class on the next screen.", DIM)
	var yes := _button(content, "Yes, start over", show_class_select)
	yes.modulate = Color(1, 0.7, 0.7)
	primary = _button(content, "No, go back", show_title)


## Back from a screen that used to return straight home (e.g. the upgrade tree).
func show_start() -> void:
	if world != null:        # a wiped character starts a fresh world
		world.teardown()
		world = null
	if Home.started:
		hub.show_hub()
		return
	show_title()


## Pick a class for a brand new first life.
func show_class_select() -> void:
	_clear()
	_title("Choose your class")
	_text("Each class fights differently and starts with its own gear. Each also has a Dream Gift: a power that changes depending on how deeply the dream has hold of you.", DIM)
	var row := _row()
	for id in GameData.classes():
		var c: Dictionary = GameData.classes()[id]
		var w: Dictionary = GameData.WEAPONS[c.weapon]
		var tags: Array = c.home_tags.map(func(t): return GameData.tags()[t])
		var text := "[b][color=#e0a43a]%s[/color][/b]  [color=#8a8070]%s[/color]\n%s\n\n" % [c.name, c.dnd, c.desc]
		text += "[color=#e8dcc8][b]%s:[/b] %s[/color]\n\n" % [c.signature_name, c.signature_text]
		text += "[color=#c8a0e8][b]%s[/b][/color]\n[color=#8fd8ff]While the dream is quiet:[/color] %s\n[color=#ff8ad0]When the dream runs deep:[/color] %s\n\n" % [c.gift_name, c.low_text, c.high_text]
		text += "[color=#8a8070]Starts with: %s. Favours: %s.[/color]" % [w.name, ", ".join(tags)]
		var card := _rich_card(row, text, TEXT, func():
			Meta.reset()
			Home.new_game(id)
			Run.clear_run()
			hub.show_hub(), Vector2(205, 400))
		card.tooltip_text = c.name
	_button(content, "Back", show_title)


## Leave the hub and descend. "danger" is an index into data/hub.json "danger".
func start_expedition(danger: int) -> void:
	last_danger = danger
	Run.begin_expedition(danger)
	in_expedition = true
	show_map()


func show_map() -> void:
	_clear()
	var st := Run.stage
	# Pick 2 or 3 nodes. The last stage is always the boss.
	if st == GameData.STAGE_COUNT - 1:
		map_choices = ["boss"]
	elif st in GameData.GUARDIAN_STAGES:
		map_choices = ["guardian"]
	else:
		map_choices = ["battle"]
		var options := ["elite", "event", "camp", "merchant", "cache"]
		if st == 0:
			options.erase("elite")
		options.shuffle()
		map_choices.append_array(options.slice(0, 2 if randf() < 0.5 else 1))
	_title("Stage %d of %d" % [st + 1, GameData.STAGE_COUNT])
	_text(_progress_track(), DIM)
	_text("Choose your next step.", DIM)
	var row := _row()
	for node_kind in map_choices:
		var n: Dictionary = GameData.NODES[node_kind]
		_card(row, n.name, n.desc, n.color, enter_node.bind(node_kind))
	_text(Dream.crypt_mood(Run.seep), Color("c8a0e8"))
	_button(content, "Equipment", show_gear.bind(show_map))


func _progress_track() -> String:
	var s := ""
	for i in GameData.STAGE_COUNT:
		if i < Run.stage:
			s += "[x] "
		elif i == Run.stage:
			s += "[>] "
		else:
			s += "[B] " if i == GameData.STAGE_COUNT - 1 else "[ ] "
	return s


func enter_node(node_kind: String) -> void:
	match node_kind:
		"battle", "elite", "boss", "guardian":
			start_battle(node_kind)
		"event":
			show_event()
		"camp":
			show_camp()
		"merchant":
			shop_items = [ItemFactory.make_item("weapon", 1, Run.item_stage()), ItemFactory.make_item("chest", 1, Run.item_stage()),
				ItemFactory.roll_item(Run.item_stage(), 1.5 + Run.loot_luck()), ItemFactory.roll_item(Run.item_stage(), 2.5 + Run.loot_luck())]
			for item in shop_items:
				item.price = roundi(item.value * 3.2)
			show_merchant()
		"cache":
			Run.new_loot.append(ItemFactory.roll_item(Run.item_stage(), 1.5 + Run.loot_luck()))
			Run.new_loot.append(ItemFactory.roll_item(Run.item_stage(), 1.5 + Run.loot_luck()))
			show_spoils("You pry the cache open.")


# --- the overworld -----------------------------------------------------------

## Go to (or come back to) the walkable world.
func enter_world() -> void:
	in_expedition = false
	Run.clear_run()
	ui_root.hide()
	if world == null:
		world = World.new()
		add_child(world)
		world.setup(self)
	world.resume()


## A building in the world was entered: show its screen (shop, trainer, ...). Its Back button returns to the world.
func open_place(loc: String) -> void:
	ui_root.show()
	hub.show_location(loc)


## A fight out in the world. "done" is called with (won, battle) before the battle is removed.
func start_field_battle(opts: Dictionary, done: Callable) -> void:
	ui_root.hide()
	Run.refresh()
	battle = BattleScene.instantiate()
	add_child(battle)
	battle.start("field", opts)
	battle.finished.connect(func(won: bool):
		var b = battle
		battle = null
		done.call(won, b)
		b.queue_free())


# --- battle ----------------------------------------------------------------

func start_battle(kind: String) -> void:
	ui_root.hide()
	battle = BattleScene.instantiate()
	add_child(battle)
	battle.start(kind)
	battle.finished.connect(_on_battle_finished.bind(kind))


func _on_battle_finished(won: bool, kind: String) -> void:
	var gold_found: int = battle.gold_earned
	var dropped: int = battle.drops
	battle.queue_free()
	battle = null
	ui_root.show()
	if not won:
		show_end(false)
		return
	var reward := roundi(((12 + 6 * Run.stage) * (1.8 if kind == "elite" else (2.4 if kind == "guardian" else (3.0 if kind == "boss" else 1.0))) + gold_found) * (1.0 + Meta.bonus("gold_pct") + Home.grind_effects().get("gold_pct", 0.0) + Run.stats.cfx.get("gold_pct", 0.0)) * Home.danger(Run.danger_index).gold)
	Run.gold += reward
	Run.hp = min(Run.stats.max_hp, Run.hp + Run.stats.max_hp * 0.35)
	var msg := "Victory. +%d gold, %d item%s dropped. You recover some HP." % [reward, dropped, "" if dropped == 1 else "s"]
	if kind == "boss":
		Run.stage = GameData.STAGE_COUNT - 1
		after_level_ups(show_spoils.bind("The Hollow Knight falls. Take what you want, then end the run.", true))
	else:
		after_level_ups(show_spoils.bind(msg))


# --- level ups -------------------------------------------------------------

## Show one level-up screen per pending level, then any evolution waiting
## (evolutions come last so they can see the skill you just picked), then "next".
func after_level_ups(next: Callable) -> void:
	if Run.pending_level_ups > 0:
		Run.pending_level_ups -= 1
		show_level_up(after_level_ups.bind(next))
	elif not Run.pending_evolutions.is_empty():
		var tier: int = Run.pending_evolutions.pop_front()
		show_evolution(tier, after_level_ups.bind(next))
	else:
		next.call()


## Skill cards (and evolutions) earned by levelling up out in the world. They stay with you
## in the world and are saved; "done" is called when the last one is chosen.
func show_world_picks(done: Callable) -> void:
	var n: int = Home.pending_world_picks()
	var evos: Array = Home.pending_world_evos()
	Run.clear_run()
	Run.pending_level_ups = n
	Run.pending_evolutions = evos.duplicate()
	Run.rerolls = int(Meta.bonus("rerolls")) + 1
	ui_root.show()
	after_level_ups(func():
		Home.world_skills = Run.skills.duplicate()
		Home.world_evos = Run.evolutions.duplicate()
		Home.world_picks += n
		for t in evos:
			Home.world_evo_tiers.append(t)
		Home.save()
		done.call())


func show_level_up(next: Callable) -> void:
	_clear()
	level_callback = next
	level_choices = Run.level_up_choices()
	side_box.visible = false       # use the full width so all cards fit on one row
	_title("Level up: choose a skill")
	var row := _row()
	for i in level_choices.size():
		var id: String = level_choices[i].id
		var sk: Dictionary = GameData.skills()[id]
		var text := "[b][color=#%s]%d. %s[/color][/b]\n%s\n" % [GameData.tag_color(sk.tags[0]).to_html(false), i + 1, sk.name, sk.desc]
		for line in GameData.describe_effects(sk.effects):
			text += "\n%s" % line
		for tag in sk.get("per_tag", {}):
			for line in GameData.describe_effects(sk.per_tag[tag]):
				text += "\n[color=#%s]%s per %s point[/color]" % [GameData.tag_color(tag).to_html(false), line, GameData.tags()[tag]]
		text += "\n\n%s\n[color=#8a8070]Level %d of %d[/color]" % [_tag_chips(sk.tags), Run.skill(id) + 1, int(sk.max)]
		var accent: Color = Color("ff9a30") if sk.has("requires_evolution") else GameData.tag_color(sk.tags[0])
		_rich_card(row, text, accent, pick_level.bind(i), Vector2(172, 260))
	var reroll := _button(content, "Reroll cards (%d left)" % Run.rerolls, func():
		Run.use_reroll()
		show_level_up(level_callback))
	reroll.disabled = Run.rerolls <= 0


func pick_level(index: int) -> void:
	if index >= level_choices.size():
		return
	Run.learn_skill(level_choices[index].id)
	level_choices = []
	level_callback.call()


## The evolution screen: 3 big cards.
func show_evolution(tier: int, next: Callable) -> void:
	_clear()
	level_callback = next
	evo_tier = tier
	evo_choices = Run.evolution_choices(tier)
	side_box.visible = false
	_title("Evolution: choose your path")
	var row := _row()
	var defs := GameData.evolutions()
	for i in evo_choices.size():
		var id: String = evo_choices[i].id
		var d: Dictionary = defs[id]
		var text := "[b][color=#ff9a30]%d. %s[/color][/b]\n[color=#8a8070]Tier %d[/color]\n%s\n" % [i + 1, d.name, tier, d.desc]
		for line in GameData.describe_effects(d.effects):
			text += "\n%s" % line
		var unlocks := _unlock_text(id)
		if unlocks != "":
			text += "\n\n[color=#ff9a30]Unlocks: %s[/color]" % unlocks
		var tag_list: Array = d.tags.keys()
		if not tag_list.is_empty():
			text += "\n\n" + _tag_chips(tag_list)
		_rich_card(row, text, Color("ff9a30"), pick_evolution.bind(i), Vector2(285, 320))
	var reroll := _button(content, "Reroll evolutions (%d left)" % Run.rerolls, func():
		Run.use_reroll()
		show_evolution(evo_tier, level_callback))
	reroll.disabled = Run.rerolls <= 0


func pick_evolution(index: int) -> void:
	if index >= evo_choices.size():
		return
	Run.learn_evolution(evo_choices[index].id)
	evo_choices = []
	level_callback.call()


func _unlock_text(evo_id: String) -> String:
	var names := []
	for id in GameData.skills():
		var def: Dictionary = GameData.skills()[id]
		if def.has("requires_evolution") and def.requires_evolution.has(evo_id):
			names.append(def.name)
	return ", ".join(names)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if world != null and world.visible:      # the walkable world has its own keys
		return
	var index := -1
	match event.keycode:
		KEY_1: index = 0
		KEY_2: index = 1
		KEY_3: index = 2
		KEY_4: index = 3
		KEY_5: index = 4
		KEY_6: index = 5
		KEY_7: index = 6
		KEY_8: index = 7
	if not level_choices.is_empty():
		if index >= 0:
			pick_level(index)
		return
	if not evo_choices.is_empty():
		if index >= 0:
			pick_evolution(index)
		return
	if event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER] and primary != null and is_instance_valid(primary):
		primary.pressed.emit()
		return
	# At home: number keys open the places on the map, Escape goes back to the map.
	if not in_expedition and Home.started and battle == null:
		if hub.at_map and index >= 0:
			var ids: Array = GameData.hub().locations.keys()
			if index < ids.size():
				hub.show_location(ids[index])
		elif not hub.at_map and event.keycode in [KEY_ESCAPE, KEY_BACKSPACE]:
			hub.show_hub()


# --- loot ------------------------------------------------------------------

func show_spoils(message: String, is_boss := false) -> void:
	_clear()
	_title("Spoils")
	_text(message)
	_loot_section("New loot", Run.new_loot, show_spoils.bind(message, is_boss))
	_loot_section("Backpack", Run.backpack, show_spoils.bind(message, is_boss))
	var quick := HBoxContainer.new()
	content.add_child(quick)
	_button(quick, "Equip all upgrades", func():
		var n := Run.equip_upgrades()
		show_spoils(("Equipped %d upgrade%s. " % [n, "" if n == 1 else "s"]) + message, is_boss))
	_button(quick, "Scrap all Common", func():
		for item in (Run.new_loot + Run.backpack).duplicate():
			if item.rarity == 0:
				Run.scrap(item)
		show_spoils(message, is_boss))
	_button(quick, "Equipment", show_gear.bind(show_spoils.bind(message, is_boss)))
	_text("Unused loot stays in your backpack. Scrap what you do not need for gold.   Space continues.", DIM)
	if is_boss:
		primary = _button(content, "Finish the run", show_end.bind(true))
	else:
		primary = _button(content, "Continue", next_stage)


## The paper doll during an expedition. "back" is what to show when you are done.
func show_gear(back: Callable) -> void:
	_clear()
	_title("Equipment")
	gear_screen.redraw = show_gear.bind(back)
	gear_screen.build()
	primary = _button(content, "Back", back)


## A row of item cards with Equip / Scrap buttons. "refresh" redraws the screen.
func _loot_section(heading: String, items: Array, refresh: Callable) -> void:
	if items.is_empty():
		return
	_heading(heading)
	var row := _row()
	for item in items.duplicate():
		var card := _item_card(row, item)
		_button(card, "Equip", func(): Run.equip(item); refresh.call())
		_confirm_button(card, "Scrap +%dg" % item.value, func(): Run.scrap(item); refresh.call(), item.rarity >= 2)


func next_stage() -> void:
	Run.stage += 1
	Run.change_seep(GameData.seep_rules().per_stage)      # the deeper you go, the more the dream seeps in
	if Run.stage >= GameData.STAGE_COUNT:
		show_end(true)
	else:
		after_level_ups(show_map)


# --- events, camp, merchant -------------------------------------------------

func show_event() -> void:
	_clear()
	var ev: Dictionary = GameData.EVENTS.pick_random()
	_title(ev.title)
	_text(Dream.strip(Dream.warp(ev.text)))
	var row := _row()
	for option in ev.options:
		_card(row, option.label, option.desc, Color("8a60c0"), _choose_event_option.bind(option))


func _choose_event_option(option: Dictionary) -> void:
	Run.apply_effect(option.effect)
	if Run.new_loot.is_empty():
		_clear()
		_title("Aftermath")
		_text(option.result)
		_text("Your oath: %s" % Run.oath_name(), GOLD)
		primary = _button(content, "Continue", next_stage)
	else:
		show_spoils(option.result)


func show_camp() -> void:
	_clear()
	_title("Campfire")
	_text("The flames are warm. What do you do with the night?")
	var row := _row()
	_card(row, "Rest", "Heal 45%% of your max HP. The dream loosens its hold a little.", Color("d9732b"), func():
		Run.hp = min(Run.stats.max_hp, Run.hp + Run.stats.max_hp * 0.45)
		Run.change_seep(GameData.seep_rules().rest)
		next_stage())
	_card(row, "Sharpen", "+8% damage for the rest of the run.", Color("d9732b"), func():
		Run.sharpen += 1; Run.refresh(); next_stage())
	_card(row, "Meditate", "Gain a free skill pick. The dream presses closer.", Color("d9732b"), func():
		Run.pending_level_ups += 1
		Run.change_seep(GameData.seep_rules().meditate)
		next_stage())


func show_merchant() -> void:
	_clear()
	_title("Wandering Merchant")
	_text("Gold: %d" % Run.gold, GOLD)
	if shop_items.is_empty():
		_text("Sold out.", DIM)
	else:
		var row := _row()
		for item in shop_items.duplicate():
			var card := _item_card(row, item)
			var buy := _button(card, "Buy %dg" % item.price, func():
				Run.gold -= item.price
				shop_items.erase(item)
				Run.new_loot.append(item)
				show_merchant())
			buy.disabled = Run.gold < item.price
	_loot_section("Your loot", Run.new_loot, show_merchant)
	_loot_section("Backpack", Run.backpack, show_merchant)
	primary = _button(content, "Leave", next_stage)


func show_end(won: bool) -> void:
	var summary := Home.finish_expedition(won, Run.danger_index)
	_clear()
	_title("The crypt is yours" if won else "You have fallen")
	_text("Stage %d of %d, level %d, %d kills." % [min(Run.stage + 1, GameData.STAGE_COUNT), GameData.STAGE_COUNT, Run.level, Run.kills])
	_heading("You return home with")
	_text("%d gold%s" % [summary.gold, "" if won else " (you lost half on the way back)"], GOLD)
	if summary.kept.size() > 0:
		_text("%d item%s: %s" % [summary.kept.size(), "" if summary.kept.size() == 1 else "s", ", ".join(summary.kept.map(func(i): return ItemFactory.display_name(i)))])
	if summary.lost.size() > 0:
		_text("Lost in the dark: %s" % ", ".join(summary.lost.map(func(i): return ItemFactory.display_name(i))), Color("ff6a5a"))
	if summary.sold > 0:
		_text("No room, so extra items were sold for %dg." % summary.sold, DIM)
	for id in summary.levels:
		_text("%s skill level up: now %d" % [GameData.grind().skills[id].name, Home.skill_level(id)], Color("6fe07f"))
	_text("+%d Ember Shards (you now have %d)." % [summary.shards, Meta.shards], GOLD)
	primary = _button(content, "Return to Embervale", func():
		Run.clear_run()
		hub.show_hub())


# --- meta tree ---------------------------------------------------------------

## The permanent upgrade tree, shown as columns (branches) of cards.
func show_meta() -> void:
	_clear()
	_title("Meta Tree")
	_text("Ember Shards: %d    (earned at the end of every run)" % Meta.shards, GOLD)
	var nodes := GameData.meta_nodes()
	var branches := {}
	for id in nodes:
		var branch: String = nodes[id].branch
		if not branches.has(branch):
			branches[branch] = []
		branches[branch].append(id)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 8)
	content.add_child(columns)
	for branch in branches:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 8)
		columns.add_child(col)
		_add_label(col, branch, 18, TEXT)
		var ids: Array = branches[branch]
		ids.sort_custom(func(a, b): return nodes[a].row < nodes[b].row)
		for id in ids:
			var node: Dictionary = nodes[id]
			var r := Meta.rank(id)
			var panel := PanelContainer.new()
			panel.custom_minimum_size = Vector2(150, 0)
			panel.add_theme_stylebox_override("panel", _panel_style(Color("1a1422"), GOLD if r > 0 else Color("3a3040")))
			col.add_child(panel)
			var box := VBoxContainer.new()
			panel.add_child(box)
			_add_label(box, "%s  (%d/%d)" % [node.name, r, int(node.max)], 15, GOLD if r > 0 else TEXT)
			_add_label(box, node.desc, 12, DIM)
			var missing := Meta.missing_requirement(id)
			if r >= int(node.max):
				_add_label(box, "Maxed", 12, Color("6fe07f"))
			elif missing != "":
				_add_label(box, missing, 12, Color("ff6a5a"))
			else:
				var buy := _button(box, "Buy for %d shards" % Meta.cost(id), func():
					Meta.buy(id)
					show_meta())
				buy.disabled = not Meta.can_buy(id)
	var bottom := HBoxContainer.new()
	content.add_child(bottom)
	_button(bottom, "Back", show_start)
	_button(bottom, "Reset all progress", func():
		Meta.reset()
		show_meta())


# ===========================================================================
# SIDE PANEL
# ===========================================================================

func _refresh_side() -> void:
	for child in side_panel.get_children():
		child.queue_free()
	if Run.gear.is_empty():
		_add_label(side_panel, "Hero", 20, GOLD)
		_add_label(side_panel, "Choose a weapon to begin.", 14, DIM)
		return
	var s := Run.stats
	# Big portrait so you can see the gear on the hero.
	var pic := Control.new()
	pic.custom_minimum_size = Vector2(230, 170)
	pic.draw.connect(func(): PixelArt.draw_hero(pic, Vector2(115, 160), 6.0, 1.0, 0.3))
	side_panel.add_child(pic)
	_add_label(side_panel, "%s  (%s)" % [Run.class_def().name, Run.oath_name()], 16, GOLD).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var info := RichTextLabel.new()
	info.bbcode_enabled = true
	info.fit_content = true
	info.scroll_active = false
	info.add_theme_font_size_override("normal_font_size", 13)
	var t := ""
	if in_expedition:
		t = "Level %d    Gold [color=#e0a43a]%d[/color]\n" % [Run.level, Run.gold]
	else:
		t = "Gold [color=#e0a43a]%d[/color]\n" % Home.gold
	t += "HP %d / %d\nDamage/s %.1f    Armor %d    Crit %d%%\n\n" % [ceili(Run.hp), roundi(s.max_hp), s.dps, s.armor, roundi(s.crit * 100)]
	if in_expedition:    # the class Dream Gift: shown only when it is actually doing something
		var mode := Run.seep_mode()
		var def := Run.class_def()
		if mode != "mid":
			t += "[color=#c8a0e8]%s[/color]\n[color=#8a8070]%s[/color]\n" % [def.gift_name, def.low_text if mode == "low" else def.high_text]
	for pos in ["weapon", "offhand"]:
		if Run.gear.has(pos):
			var item: Dictionary = Run.gear[pos]
			t += "[color=#%s]%s[/color]\n" % [ItemFactory.rarity_color(item).to_html(false), ItemFactory.display_name(item)]
		else:
			t += "[color=#555]Empty %s[/color]\n" % pos
	t += "Wearing %d of %d slots" % [Run.gear.size(), Gear.all_positions().size()]
	if s.weight_class >= 0:
		t += ", %s armor" % GameData.slots().weight_names[s.weight_class].to_lower()
	t += "\n"
	var skill_names := []
	for id in Run.evolutions:
		skill_names.append("[color=#ff9a30]%s[/color]" % GameData.evolutions()[id].name)
	for id in Run.skills:
		skill_names.append("%s %d" % [GameData.skills()[id].name, Run.skills[id]])
	t += "\nSkills: " + (", ".join(skill_names) if skill_names.size() > 0 else "none yet")
	var tag_bits := []
	for entry in Run.tag_summary():
		tag_bits.append("[color=#%s]%s %d[/color]" % [GameData.tag_color(entry[0]).to_html(false), GameData.tags()[entry[0]], entry[1]])
	t += "\nTags: " + (", ".join(tag_bits) if not tag_bits.is_empty() else "none")
	t += "\nCarrying: %d" % (Run.backpack.size() if in_expedition else Home.bag.size() + Home.jewelry.size())
	info.text = t
	side_panel.add_child(info)


## Coloured tag names, e.g. "[orange]Fire[/orange]  [grey]Blade[/grey]".
func _tag_chips(tags: Array) -> String:
	var parts := []
	for t in tags:
		parts.append("[color=#%s]%s[/color]" % [GameData.tag_color(t).to_html(false), GameData.tags()[t]])
	return "  ".join(parts)


## A clickable card that shows rich (BBCode) text with a coloured border.
func _rich_card(parent: Node, bbcode: String, border: Color, on_press: Callable, min_size: Vector2) -> Button:
	var b := Button.new()
	b.custom_minimum_size = min_size
	b.pressed.connect(on_press)
	for state in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(state, _panel_style(Color("1a1422") if state != "hover" else Color("261d33"), border))
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.scroll_active = false
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE   # clicks go to the button
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.offset_left = 10
	label.offset_top = 10
	label.offset_right = -10
	label.offset_bottom = -10
	label.add_theme_font_size_override("normal_font_size", 13)
	label.add_theme_font_size_override("bold_font_size", 15)
	label.text = bbcode
	b.add_child(label)
	parent.add_child(b)
	return b


# ===========================================================================
# SMALL UI HELPERS
# ===========================================================================

func _clear() -> void:
	primary = null
	side_box.visible = true
	level_choices = []
	evo_choices = []
	for child in content.get_children():
		child.queue_free()
	_refresh_side()


func _add_label(parent: Node, text: String, size: int, color := TEXT) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _title(text: String) -> void:
	_add_label(content, text, 26, GOLD)


func _heading(text: String) -> void:
	_add_label(content, text, 18, TEXT)


func _text(text: String, color := TEXT) -> void:
	_add_label(content, text, 15, color)


func _row() -> HFlowContainer:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 10)
	row.add_theme_constant_override("v_separation", 10)
	content.add_child(row)
	return row


func _button(parent: Node, text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(on_press)
	parent.add_child(b)
	return b


## A big clickable choice card with a coloured border.
func _card(parent: Node, title: String, body: String, color: Color, on_press: Callable) -> Button:
	var b := _button(parent, title + "\n\n" + body, on_press)
	b.custom_minimum_size = Vector2(200, 130)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	for state in ["normal", "hover", "pressed", "focus"]:
		var sb := _panel_style(Color("1a1422") if state != "hover" else Color("261d33"), color)
		b.add_theme_stylebox_override(state, sb)
	return b


## An item card: name, stats, how it compares to what you wear. Returns the
## box so the caller can add buttons to it.
func _item_card(parent: Node, item: Dictionary) -> VBoxContainer:
	var color := ItemFactory.rarity_color(item)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(210, 0)
	panel.add_theme_stylebox_override("panel", _panel_style(Color("1a1422"), color))
	parent.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.add_theme_font_size_override("normal_font_size", 13)
	var t := "[color=#%s][b]%s[/b][/color]\n[color=#8a8070]%s %s[/color]\n" % [color.to_html(false), ItemFactory.display_name(item), GameData.RARITIES[item.rarity].name, ItemFactory.kind_label(item)]
	for line in ItemFactory.describe(item):
		t += "- %s\n" % line
	if item.power_text != "":
		t += "[color=#ff9a30]%s[/color]\n" % item.power_text
	var diff := Run.compare(item)
	t += "Damage %s   Toughness %s" % [_signed(diff.x), _signed(diff.y)]
	var worn = Run.gear.get(Gear.target_position(Run.gear, item))
	if worn != null and not is_same(worn, item):
		t += "\n[color=#8a8070]Replaces %s:[/color]" % ItemFactory.display_name(worn)
		for stat in [["attack", "Attack"], ["armor", "Armor"], ["hp", "HP"]]:
			var d: int = item[stat[0]] - worn[stat[0]]
			if d != 0:
				t += "\n  %s %s" % [stat[1], _signed_number(d)]
	label.text = t
	panel.tooltip_text = "%s\n%s" % [ItemFactory.display_name(item), "\n".join(ItemFactory.describe(item))]
	box.add_child(label)
	return box


func _signed_number(v: int) -> String:
	return "[color=#6fe07f]+%d[/color]" % v if v > 0 else "[color=#ff6a5a]%d[/color]" % v


## A button that needs a second click ("Sure?") when "needs_confirm" is true.
func _confirm_button(parent: Node, text: String, on_confirm: Callable, needs_confirm := true) -> Button:
	var b := Button.new()
	b.text = text
	var armed := [false]
	b.pressed.connect(func():
		if needs_confirm and not armed[0]:
			armed[0] = true
			b.text = "Sure? Click again"
			b.modulate = Color(1, 0.6, 0.5)
		else:
			on_confirm.call())
	parent.add_child(b)
	return b


func _signed(v: int) -> String:
	if v > 0:
		return "[color=#6fe07f]+%d%%[/color]" % v
	if v < 0:
		return "[color=#ff6a5a]%d%%[/color]" % v
	return "0%"


func _panel_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_content_margin_all(10)
	return sb


func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 15
	t.set_stylebox("panel", "PanelContainer", _panel_style(Color("15101c"), Color("2a2233")))
	t.set_stylebox("normal", "Button", _panel_style(Color("2a1c12"), Color("6b4a2a")))
	t.set_stylebox("hover", "Button", _panel_style(Color("3a2818"), Color("e0a43a")))
	t.set_stylebox("pressed", "Button", _panel_style(Color("1a120c"), Color("e0a43a")))
	t.set_stylebox("disabled", "Button", _panel_style(Color("1a1616"), Color("333333")))
	t.set_color("font_color", "Button", TEXT)
	return t
