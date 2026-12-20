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


func _ready() -> void:
	theme = _make_theme()
	_build_layout()
	show_start()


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
	var side_box := PanelContainer.new()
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

func show_start() -> void:
	_clear()
	_title("Crypt of Embers")
	_text("Descend through seven stages. Your hero fights on their own. You choose the path, the gear, the skills, and who your hero becomes.")
	_heading("Choose a starting weapon")
	var row := _row()
	for type in GameData.WEAPONS:
		var w: Dictionary = GameData.WEAPONS[type]
		_card(row, w.name, w.desc, TEXT, start_run.bind(type))
	_text("Build: %s" % GameData.build_id(), DIM)
	_heading("Between runs")
	var meta_row := _row()
	_card(meta_row, "Meta Tree", "Spend Ember Shards on permanent upgrades.\nShards: %d    Best stage: %d" % [Meta.shards, Meta.best_stage], GOLD, show_meta)


func start_run(weapon_type: String) -> void:
	Run.new_run(weapon_type)
	show_map()


func show_map() -> void:
	_clear()
	var st := Run.stage
	# Pick 2 or 3 nodes. The last stage is always the boss.
	if st == GameData.STAGE_COUNT - 1:
		map_choices = ["boss"]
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
		"battle", "elite", "boss":
			start_battle(node_kind)
		"event":
			show_event()
		"camp":
			show_camp()
		"merchant":
			shop_items = [ItemFactory.make_item("weapon", 1, Run.stage), ItemFactory.make_item("armor", 1, Run.stage),
				ItemFactory.roll_item(Run.stage, 1.5), ItemFactory.roll_item(Run.stage, 2.5)]
			for item in shop_items:
				item.price = roundi(item.value * 3.2)
			show_merchant()
		"cache":
			Run.new_loot.append(ItemFactory.roll_item(Run.stage, 1.5))
			Run.new_loot.append(ItemFactory.roll_item(Run.stage, 1.5))
			show_spoils("You pry the cache open.")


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
	var reward := roundi(((12 + 6 * Run.stage) * (1.8 if kind == "elite" else (3.0 if kind == "boss" else 1.0)) + gold_found) * (1.0 + Meta.bonus("gold_pct")))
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


func show_level_up(next: Callable) -> void:
	_clear()
	level_callback = next
	level_choices = Run.level_up_choices()
	_title("Level up %d: choose a skill" % Run.level)
	_text("Skills that share a tag make each other stronger, and you are offered more of the tags you already have. Keys 1 to %d also pick." % level_choices.size(), DIM)
	_build_summary()
	var row := _row()
	for i in level_choices.size():
		var id: String = level_choices[i].id
		var sk: Dictionary = GameData.skills()[id]
		var body: String = sk.desc + "\n" + "\n".join(GameData.describe_effects(sk.effects))
		for tag in sk.get("per_tag", {}):
			var pts := Run.tag_points(tag, id)
			for line in GameData.describe_effects(sk.per_tag[tag]):
				body += "\nSYNERGY: %s per %s point (you have %d)" % [line, GameData.tags()[tag], pts]
		body += "\n\n" + _tag_names(sk.tags) + "\nLevel %d of %d" % [Run.skill(id) + 1, int(sk.max)]
		var accent: Color = GameData.tag_color(sk.tags[0])
		if sk.has("requires_evolution"):
			accent = Color("ff9a30")    # evolution-unlocked skills get a gold border
			body += "\n(Unlocked by your evolution)"
		var card := _card(row, "%d. %s" % [i + 1, sk.name], body, accent, pick_level.bind(i))
		card.custom_minimum_size = Vector2(195, 200)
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


## The evolution screen: 3 big cards. What you pick changes your later skill offers.
func show_evolution(tier: int, next: Callable) -> void:
	_clear()
	level_callback = next
	evo_tier = tier
	evo_choices = Run.evolution_choices(tier)
	_title("EVOLUTION  (tier %d)" % tier)
	_text("Your path is forking. What you choose now changes which skills you are offered from here on. Keys 1 to 3 also pick.", DIM)
	_build_summary()
	var row := _row()
	var defs := GameData.evolutions()
	for i in evo_choices.size():
		var id: String = evo_choices[i].id
		var d: Dictionary = defs[id]
		var body: String = d.desc + "\n\n" + "\n".join(GameData.describe_effects(d.effects))
		var shift := _offer_shift_text(d)
		if shift != "":
			body += "\n\nSKILL OFFERS: " + shift
		var unlocks := _unlock_text(id)
		if unlocks != "":
			body += "\nUNLOCKS: " + unlocks
		if not d.requires.tags.is_empty() or not d.requires.any_evolution.is_empty():
			body += "\n\nBecause you have: " + _requirement_text(d.requires)
		var card := _card(row, "%d. %s" % [i + 1, d.name], body, Color("ff9a30"), pick_evolution.bind(i))
		card.custom_minimum_size = Vector2(200, 300)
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


func _offer_shift_text(d: Dictionary) -> String:
	var parts := []
	for tag in d.get("boost_tags", {}):
		parts.append("more %s" % GameData.tags()[tag])
	for tag in d.get("suppress_tags", {}):
		parts.append("fewer %s" % GameData.tags()[tag])
	return ", ".join(parts)


func _unlock_text(evo_id: String) -> String:
	var names := []
	for id in GameData.skills():
		var def: Dictionary = GameData.skills()[id]
		if def.has("requires_evolution") and def.requires_evolution.has(evo_id):
			names.append(def.name)
	return ", ".join(names)


func _requirement_text(req: Dictionary) -> String:
	var parts := []
	for tag in req.tags:
		parts.append("%d %s points" % [int(req.tags[tag]), GameData.tags()[tag]])
	if not req.any_evolution.is_empty():
		var defs := GameData.evolutions()
		parts.append("evolved as " + " or ".join(req.any_evolution.map(func(e): return defs[e].name)))
	return ", ".join(parts)


func _tag_names(tags: Array) -> String:
	return "Tags: " + ", ".join(tags.map(func(t): return GameData.tags()[t]))


## One line showing your tag points, e.g. "Your build: Fire 5, Blade 2".
func _build_summary() -> void:
	var bits := []
	for entry in Run.tag_summary():
		bits.append("%s %d" % [GameData.tags()[entry[0]], entry[1]])
	_text("Your build: " + (", ".join(bits) if not bits.is_empty() else "no tags yet"), GOLD)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed):
		return
	var index := -1
	match event.keycode:
		KEY_1: index = 0
		KEY_2: index = 1
		KEY_3: index = 2
		KEY_4: index = 3
		KEY_5: index = 4
		KEY_6: index = 5
	if index < 0:
		return
	if not level_choices.is_empty():
		pick_level(index)
	elif not evo_choices.is_empty():
		pick_evolution(index)


# --- loot ------------------------------------------------------------------

func show_spoils(message: String, is_boss := false) -> void:
	_clear()
	_title("Spoils")
	_text(message)
	_loot_section("New loot", Run.new_loot, show_spoils.bind(message, is_boss))
	_loot_section("Backpack", Run.backpack, show_spoils.bind(message, is_boss))
	_text("Unused loot stays in your backpack. Scrap what you do not need for gold.", DIM)
	if is_boss:
		_button(content, "Finish the run", show_end.bind(true))
	else:
		_button(content, "Continue", next_stage)


## A row of item cards with Equip / Scrap buttons. "refresh" redraws the screen.
func _loot_section(heading: String, items: Array, refresh: Callable) -> void:
	if items.is_empty():
		return
	_heading(heading)
	var row := _row()
	for item in items.duplicate():
		var card := _item_card(row, item)
		_button(card, "Equip", func(): Run.equip(item); refresh.call())
		_button(card, "Scrap +%dg" % item.value, func(): Run.scrap(item); refresh.call())


func next_stage() -> void:
	Run.stage += 1
	if Run.stage >= GameData.STAGE_COUNT:
		show_end(true)
	else:
		after_level_ups(show_map)


# --- events, camp, merchant -------------------------------------------------

func show_event() -> void:
	_clear()
	var ev: Dictionary = GameData.EVENTS.pick_random()
	_title(ev.title)
	_text(ev.text)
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
		_button(content, "Continue", next_stage)
	else:
		show_spoils(option.result)


func show_camp() -> void:
	_clear()
	_title("Campfire")
	_text("The flames are warm. What do you do with the night?")
	var row := _row()
	_card(row, "Rest", "Heal 45% of your max HP.", Color("d9732b"), func():
		Run.hp = min(Run.stats.max_hp, Run.hp + Run.stats.max_hp * 0.45); next_stage())
	_card(row, "Sharpen", "+8% damage for the rest of the run.", Color("d9732b"), func():
		Run.sharpen += 1; Run.refresh(); next_stage())
	_card(row, "Meditate", "Gain a free skill pick.", Color("d9732b"), func():
		Run.pending_level_ups += 1; next_stage())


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
	_button(content, "Leave", next_stage)


func show_end(won: bool) -> void:
	_clear()
	_title("The crypt is yours" if won else "You have fallen")
	_text("Stage %d of %d, level %d, %d kills, %s." % [min(Run.stage + 1, GameData.STAGE_COUNT), GameData.STAGE_COUNT, Run.level, Run.kills, Run.oath_name()])
	var names := []
	for slot in GameData.SLOTS:
		names.append(Run.gear[slot].name if Run.gear.has(slot) else "none")
	_text("Build: " + " / ".join(names), DIM)
	var earned := Meta.award_run(won)
	_text("+%d Ember Shards (you now have %d). Spend them in the Meta Tree." % [earned, Meta.shards], GOLD)
	_button(content, "New run", show_start)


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
	_add_label(side_panel, Run.oath_name(), 16, GOLD).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var info := RichTextLabel.new()
	info.bbcode_enabled = true
	info.fit_content = true
	info.scroll_active = false
	info.add_theme_font_size_override("normal_font_size", 13)
	var t := "Level %d    Gold [color=#e0a43a]%d[/color]\n" % [Run.level, Run.gold]
	t += "HP %d / %d\nDamage/s %.1f    Armor %d    Crit %d%%\n\n" % [ceili(Run.hp), roundi(s.max_hp), s.dps, s.armor, roundi(s.crit * 100)]
	for slot in GameData.SLOTS:
		if Run.gear.has(slot):
			var item: Dictionary = Run.gear[slot]
			t += "[color=#%s]%s[/color]\n" % [ItemFactory.rarity_color(item).to_html(false), item.name]
		else:
			t += "[color=#555]Empty %s[/color]\n" % slot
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
	t += "\nBackpack: %d" % Run.backpack.size()
	info.text = t
	side_panel.add_child(info)


# ===========================================================================
# SMALL UI HELPERS
# ===========================================================================

func _clear() -> void:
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
	var kind: String = GameData.WEAPONS[item.type].name if item.slot == "weapon" else item.slot.capitalize()
	var t := "[color=#%s][b]%s[/b][/color]\n[color=#8a8070]%s %s[/color]\n" % [color.to_html(false), item.name, GameData.RARITIES[item.rarity].name, kind]
	for line in ItemFactory.describe(item):
		t += "- %s\n" % line
	if item.power_text != "":
		t += "[color=#ff9a30]%s[/color]\n" % item.power_text
	var diff := Run.compare(item)
	t += "Damage %s   Toughness %s" % [_signed(diff.x), _signed(diff.y)]
	label.text = t
	box.add_child(label)
	return box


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
