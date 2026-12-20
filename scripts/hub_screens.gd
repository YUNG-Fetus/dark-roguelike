class_name HubScreens
extends RefCounted
## The home world between expeditions: a clickable map of locations, each
## leading to a static scene (Shop, Stash, Trainer, Tavern, Forge, Shrine, Gate).
##
## The places, their positions, colours and little drawn scenes live in
## data/hub.json. This script builds the screens on top of main.gd's helpers
## (m._title, m._card, m._item_card, ...). `m` is the main screen.

const MAP_SIZE := Vector2(640, 380)
const DIM := Color("8a8070")
const GOLD := Color("e0a43a")

var m                         # the main screen (scripts/main.gd)
var selected := {}            # the item picked on the Stash screen
var message := ""             # a one line result shown at the top of a place
var at_map := true            # true while the world map is showing (number keys open places)


func _init(main_screen) -> void:
	m = main_screen


# ===========================================================================
# THE MAP
# ===========================================================================

func show_hub() -> void:
	at_map = true
	m.in_expedition = false
	Run.clear_run()
	m._clear()
	m._title("Embervale")
	m._text("Gold: %d      Click a place, or press its number key. Escape comes back here." % Home.gold, DIM)
	var map := Control.new()
	map.custom_minimum_size = MAP_SIZE
	map.draw.connect(_draw_map.bind(map))
	m.content.add_child(map)
	var locations: Dictionary = GameData.hub().locations
	var number := 0
	for id in locations:
		number += 1
		var loc: Dictionary = locations[id]
		var center := Vector2(loc.pos[0] * MAP_SIZE.x, loc.pos[1] * MAP_SIZE.y)
		var b := Button.new()
		b.position = center - Vector2(62, 34)
		b.size = Vector2(124, 74)
		var hover = m._panel_style(Color(1, 1, 1, 0.06), Color(loc.color))
		b.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		b.add_theme_stylebox_override("hover", hover)
		b.add_theme_stylebox_override("pressed", hover)
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.tooltip_text = loc.desc
		b.pressed.connect(show_location.bind(id))
		var label := Label.new()
		label.text = "%d  %s" % [number, loc.name]
		label.add_theme_font_size_override("font_size", 13)
		label.add_theme_color_override("font_color", Color(loc.color))
		label.add_theme_color_override("font_outline_color", Color.BLACK)
		label.add_theme_constant_override("outline_size", 4)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		label.offset_top = -22
		b.add_child(label)
		map.add_child(b)
	_quick_depart()



## Quick depart: skip walking to the gate.
func _quick_depart() -> void:
	var d: Dictionary = Home.danger(m.last_danger)
	var go: Button = m._button(m.content, "Descend now: %s" % d.name, m.start_expedition.bind(m.last_danger))
	go.add_theme_color_override("font_color", Color("ff6a5a"))
	m.primary = go
	m._text("Space descends at your last danger level. The Gate lets you choose another.", DIM)


## Draws the world: ground, trees, roads and a small building per location.
func _draw_map(map: Control) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	map.draw_rect(Rect2(Vector2.ZERO, MAP_SIZE), Color("14101a"))
	for y in range(0, int(MAP_SIZE.y), 10):
		for x in range(0, int(MAP_SIZE.x), 10):
			var v := rng.randf()
			var c := Color("191420") if v < 0.5 else (Color("1d1726") if v < 0.8 else Color("161c1a"))
			map.draw_rect(Rect2(x, y, 10, 10), c)
			if rng.randf() < 0.06:    # a tree
				map.draw_rect(Rect2(x + 3, y + 5, 2, 4), Color("2a1c12"))
				map.draw_rect(Rect2(x + 1, y + 1, 6, 5), Color("1c3022"))
	var locations: Dictionary = GameData.hub().locations
	for path in GameData.hub().paths:
		var a := Vector2(locations[path[0]].pos[0] * MAP_SIZE.x, locations[path[0]].pos[1] * MAP_SIZE.y)
		var b := Vector2(locations[path[1]].pos[0] * MAP_SIZE.x, locations[path[1]].pos[1] * MAP_SIZE.y)
		map.draw_line(a, b, Color("3a2e22"), 6.0)
		map.draw_line(a, b, Color("4a3c2c"), 2.0)
	for id in locations:
		var loc: Dictionary = locations[id]
		var c := Vector2(loc.pos[0] * MAP_SIZE.x, loc.pos[1] * MAP_SIZE.y)
		var col := Color(loc.color)
		map.draw_rect(Rect2(c + Vector2(-16, -22), Vector2(32, 22)), col.darkened(0.55))     # walls
		map.draw_rect(Rect2(c + Vector2(-20, -30), Vector2(40, 9)), col)                      # roof
		map.draw_rect(Rect2(c + Vector2(-4, -12), Vector2(8, 12)), Color("0d0a12"))           # door
		map.draw_rect(Rect2(c + Vector2(-13, -17), Vector2(5, 5)), Color("ffcf4a").darkened(0.2))   # window


# ===========================================================================
# A PLACE
# ===========================================================================

func show_location(id: String) -> void:
	at_map = false
	var loc: Dictionary = GameData.hub().locations[id]
	m._clear()
	m._title(loc.name)
	_scene(loc)
	m._text(loc.desc, DIM)
	if message != "":
		m._text(message, GOLD)
	match id:
		"town": _town()
		"shop": _shop()
		"trainer": _trainer()
		"stash": _stash()
		"tavern": _tavern()
		"forge": _forge()
		"shrine": _shrine()
		"gate": _gate()
	m._button(m.content, "Back to the map", func():
		message = ""
		selected = {}
		show_hub())


## The static scene picture: a few coloured rectangles from data/hub.json
## (160 x 40 "pixels", drawn 4x). Replace with real art later.
func _scene(loc: Dictionary) -> void:
	var scene: Dictionary = loc.scene
	var pic := Control.new()
	pic.custom_minimum_size = Vector2(640, 160)
	pic.draw.connect(func():
		pic.draw_rect(Rect2(0, 0, 640, 160), Color(scene.sky))
		pic.draw_rect(Rect2(0, 112, 640, 48), Color(scene.ground))
		for p in scene.props:
			pic.draw_rect(Rect2(p.r[0] * 4, p.r[1] * 4, p.r[2] * 4, p.r[3] * 4), Color(p.c))
		pic.draw_rect(Rect2(0, 0, 640, 160), Color(0, 0, 0, 0.12)))
	m.content.add_child(pic)


func _flash(text: String, here: String) -> void:
	message = text
	show_location(here)


# --- town square ------------------------------------------------------------

func _town() -> void:
	var s := Run.stats
	m._text("Gold %d    Best stage reached %d    Expeditions %d" % [Home.gold, Home.best_stage, Home.expeditions])
	m._text("Your power: %.1f damage per second, %d max HP, %d armor." % [s.dps, roundi(s.max_hp), roundi(s.armor)])
	var best := []
	for id in GameData.grind().skills:
		best.append([id, Home.skill_level(id)])
	best.sort_custom(func(a, b): return a[1] > b[1])
	var top := best.slice(0, 3).map(func(e): return "%s %d" % [GameData.grind().skills[e[0]].name, e[1]])
	m._text("Strongest skills: " + ", ".join(top))
	m._text("Tip: wear your best gear, eat at the tavern, then take the Expedition Gate. Everything you do on an expedition trains your skills.", DIM)
	var confirm = m._button(m.content, "Start over (wipes your character)", func():
		m._button(m.content, "Really wipe everything?", func():
			Home.reset()
			Meta.reset()
			message = ""
			m.show_start()))
	confirm.modulate = Color(1, 0.6, 0.6)


# --- shop --------------------------------------------------------------------

func _shop() -> void:
	m._text("Gold: %d    Backpack %d/%d" % [Home.gold, Home.bag.size(), Home.BAG_CAPACITY], GOLD)
	var row = m._row()
	for item in Home.shop_stock.duplicate():
		var card: VBoxContainer = m._item_card(row, item)
		var buy: Button = m._button(card, "Buy %dg" % item.price, func():
			var error := Home.buy(item)
			Home.save()
			_flash(error if error != "" else "Bought %s." % ItemFactory.display_name(item), "shop"))
		buy.disabled = Home.gold < item.price
	if Home.shop_stock.is_empty():
		m._text("Sold out. New stock arrives after your next expedition.", DIM)
	m._heading("Sell")
	var junk := []
	for item in Home.bag + Home.stash:
		if item.rarity <= 1:
			junk.append(item)
	var total := 0
	for item in junk:
		total += Home.sell_price(item)
	var sell_all: Button = m._confirm_button(m.content, "Sell all Common and Magic items you are not wearing (+%dg)" % total, func():
		for item in junk:
			Home.sell(item)
		Home.save()
		_flash("Sold %d items for %dg." % [junk.size(), total], "shop"))
	sell_all.disabled = junk.is_empty()
	m._text("Sell single items from the Stash.", DIM)


# --- trainer / skills panel ----------------------------------------------------

func _trainer() -> void:
	var grind: Dictionary = GameData.grind()
	var row = m._row()
	for id in grind.skills:
		var def: Dictionary = grind.skills[id]
		var level := Home.skill_level(id)
		var color: Color = GameData.tag_color(def.tag) if def.tag != null else Color("c8c0a8")
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(200, 0)
		panel.add_theme_stylebox_override("panel", m._panel_style(Color("1a1422"), color))
		row.add_child(panel)
		var box := VBoxContainer.new()
		panel.add_child(box)
		m._add_label(box, "%s  %d / %d" % [def.name, level, int(grind.max_level)], 15, color)
		var bar := ProgressBar.new()
		bar.max_value = 1.0
		bar.value = Home.level_progress(id)
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 8)
		box.add_child(bar)
		var xp: float = Home.grind_xp.get(id, 0.0)
		var next := GameData.xp_for_level(level + 1) if level < int(grind.max_level) else 0
		m._add_label(box, ("%d / %d xp" % [roundi(xp), next]) if next > 0 else "Maxed", 11, DIM)
		for line in GameData.describe_effects(def.per_level, level - 1):
			m._add_label(box, line, 12, Color("e8dcc8"))
		m._add_label(box, def.desc, 11, DIM)
		for ms in def.milestones:
			var reached: bool = level >= int(ms.level)
			m._add_label(box, "%s Lv %d: %s" % ["[x]" if reached else "[ ]", int(ms.level), ms.text], 11,
				Color("6fe07f") if reached else DIM)


# --- stash / inventory ----------------------------------------------------------

func _stash() -> void:
	m._text("Gold %d" % Home.gold, GOLD)
	m._button(m.content, "Wear all upgrades", func():
		var n := 0
		for item in (Home.bag + Home.stash).duplicate():
			var diff := Run.compare(item)
			if diff.x + diff.y > 0 and diff.x >= -3 and diff.y >= -3:
				Home.equip(item)
				Run.clear_run()
				n += 1
		_act("", "Now wearing %d upgrade%s." % [n, "" if n == 1 else "s"]))
	m._heading("Wearing")
	var worn = m._row()
	for slot in GameData.SLOTS:
		if Home.gear.has(slot):
			_tile(worn, Home.gear[slot], "worn")
		else:
			var empty = m._add_label(worn, "Empty %s" % slot, 13, Color("555555"))
			empty.custom_minimum_size = Vector2(120, 40)
	m._heading("Backpack  %d / %d" % [Home.bag.size(), Home.BAG_CAPACITY])
	var bag_row = m._row()
	for item in Home.bag:
		_tile(bag_row, item, "bag")
	m._heading("Stash  %d / %d" % [Home.stash.size(), Home.STASH_CAPACITY])
	var stash_row = m._row()
	for item in Home.stash:
		_tile(stash_row, item, "stash")
	if not selected.is_empty():
		m._heading("Selected")
		var box: VBoxContainer = m._item_card(m._row(), selected)
		var where := _where(selected)
		if where == "worn":
			m._button(box, "Take off", func(): _act(Home.unequip(selected), "Took off %s." % ItemFactory.display_name(selected)))
		else:
			m._button(box, "Wear", func(): _act(Home.equip(selected), "Now wearing %s." % ItemFactory.display_name(selected)))
			if where == "bag":
				m._button(box, "Move to stash", func(): _act(Home.move_to_stash(selected), "Moved to the stash."))
			else:
				m._button(box, "Move to backpack", func(): _act(Home.move_to_bag(selected), "Moved to the backpack."))
			m._confirm_button(box, "Sell +%dg" % Home.sell_price(selected), func():
				var name := ItemFactory.display_name(selected)
				Home.sell(selected)
				selected = {}
				_act("", "Sold %s." % name), selected.rarity >= 2)


func _where(item: Dictionary) -> String:
	if Home.gear.get(item.slot) != null and is_same(Home.gear[item.slot], item):
		return "worn"
	return "bag" if Home.bag.any(func(i): return is_same(i, item)) else "stash"


func _act(error: String, success: String) -> void:
	Home.save()
	message = error if error != "" else success
	show_location("stash")


## A small clickable tile for one item.
func _tile(parent: Node, item: Dictionary, _where_hint: String) -> void:
	var is_selected := not selected.is_empty() and is_same(selected, item)
	var b := Button.new()
	b.text = "%s\n%s" % [ItemFactory.display_name(item), item.slot.capitalize()]
	b.custom_minimum_size = Vector2(120, 44)
	b.add_theme_font_size_override("font_size", 11)
	b.clip_text = true
	var color := ItemFactory.rarity_color(item)
	for state in ["normal", "hover", "pressed", "focus"]:
		var sb: StyleBoxFlat = m._panel_style(Color("2a2236") if is_selected else Color("1a1422"), color)
		sb.set_content_margin_all(4)
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_color_override("font_color", color)
	b.tooltip_text = "%s\n%s" % [ItemFactory.display_name(item), "\n".join(ItemFactory.describe(item))]
	b.pressed.connect(func():
		selected = item
		show_location("stash"))
	parent.add_child(b)


# --- tavern --------------------------------------------------------------------

func _tavern() -> void:
	m._text("Gold: %d" % Home.gold, GOLD)
	if Home.meal != "":
		m._text("You have eaten. The effect lasts for your next expedition.", Color("6fe07f"))
	var row = m._row()
	for meal in GameData.hub().meals:
		var body: String = meal.desc + "\n\n" + "\n".join(GameData.describe_effects(meal.effects)) + "\n\nCosts %dg" % int(meal.cost)
		var card: Button = m._card(row, meal.name, body, Color("d9732b"), func():
			if Home.gold < int(meal.cost):
				_flash("Not enough gold.", "tavern")
				return
			Home.gold -= int(meal.cost)
			Home.meal = meal.id
			Home.save()
			_flash("You eat the %s." % meal.name, "tavern"))
		card.custom_minimum_size = Vector2(200, 170)
		card.disabled = Home.gold < int(meal.cost)


# --- forge ----------------------------------------------------------------------

func _forge() -> void:
	m._text("Gold: %d    Smithing %d    Items can reach +%d" % [Home.gold, Home.skill_level("smithing"), Home.max_plus()], GOLD)
	var items: Array = Home.gear.values() + Home.bag + Home.stash
	var row = m._row()
	for item in items:
		var box: VBoxContainer = m._item_card(row, item)
		var cost := Home.enhance_cost(item)
		var b: Button = m._button(box, "Enhance for %dg" % cost if item.plus < Home.max_plus() else "At maximum", func():
			if Home.gold < cost:
				_flash("Not enough gold.", "forge")
				return
			if ItemFactory.enhance(item, Home.max_plus()):
				Home.gold -= cost
				if Home.add_xp("smithing", cost / 4.0):
					message = "Smithing level up!"
				else:
					message = "Enhanced %s." % ItemFactory.display_name(item)
				Home.save()
				show_location("forge"))
		b.disabled = item.plus >= Home.max_plus() or Home.gold < cost


# --- shrine ----------------------------------------------------------------------

func _shrine() -> void:
	m._text("Ember Shards: %d" % Meta.shards, GOLD)
	m._button(m.content, "Approach the Meta Tree", m.show_meta)


# --- expedition gate ---------------------------------------------------------------

func _gate() -> void:
	var s := Run.stats
	m._text("You will wear: " + ", ".join(Home.gear.values().map(func(i): return ItemFactory.display_name(i))))
	m._text("Power: %.1f damage per second, %d HP.%s" % [s.dps, roundi(s.max_hp),
		"" if Home.meal == "" else "   You are well fed."], DIM)
	m._heading("Choose a danger level")
	var row = m._row()
	var levels: Array = GameData.hub().danger
	for i in levels.size():
		var d: Dictionary = levels[i]
		var open := Home.danger_unlocked(i)
		var body: String = d.desc + "\n\nFoes x%.1f health, x%.2f damage\nLoot +%d tiers, gold x%.1f" % [d.enemy_hp, d.enemy_dmg, int(d.loot_stage), d.gold]
		if not open:
			body += "\n\nLOCKED"
		var card: Button = m._card(row, d.name, body, Color("ff3a3a") if open else Color("555555"), m.start_expedition.bind(i))
		card.custom_minimum_size = Vector2(200, 190)
		card.disabled = not open
