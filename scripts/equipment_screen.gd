class_name EquipmentScreen
extends RefCounted
## The equipment screen: a paper doll of everything the hero wears, plus the
## items you carry, with filters, quick compare and bulk actions.
##
## One screen serves two places:
##   * at home (the Stash), "who" is the Home autoload: backpack, jewelry pouch and stash
##   * on an expedition, "who" is the Run autoload: the loot and backpack you carry
## Both have the same little interface: gear, carried(), equip(item, pos),
## unequip(pos), dispose(item), dispose_value(item) and compare(item).
##
## Reading the screen:
##   * Top: three tabs (Body, Jewelry, Weapons). The Body tab is a table: one row per
##     part of the body, one column per layer (Clothing under Armor under Outer).
##   * Click a worn item to see it (and take it off). Click an item below, then click a
##     slot to wear it exactly there; "Wear" picks the slot for you.
##   * Click an EMPTY slot to filter the list to items that fit it.
##   * Every item tile shows how it changes your Damage / Toughness if you wore it.

const DIM := Color("8a8070")
const GOLD := Color("e0a43a")
const GOOD := Color("6fe07f")
const BAD := Color("ff6a5a")

var m                          # the main screen (scripts/main.gd): we borrow its widgets
var who                        # Home or Run
var redraw: Callable           # redraws the whole screen that holds us (set by the host)
var tab := "body"
var selected := {}             # an item picked from the lists (not worn)
var selected_pos := ""         # a worn position picked on the doll
var message := ""
var filter_kind := "all"
var filter_rarity := -1        # -1 = any, otherwise exactly this rarity
var filter_where := "all"      # Home only: "all", "carried" or "stash"
var only_upgrades := false


func _init(main_screen, owner_node) -> void:
	m = main_screen
	who = owner_node


# ===========================================================================
# BUILDING THE SCREEN
# ===========================================================================

func build() -> void:
	var s: Dictionary = Run.stats
	if message != "":
		m._text(message, GOLD)
	m._text(_summary_line(s), DIM)
	for note in _notes(s):
		m._text(note, Color("c8a0e8"))

	# Tabs.
	var tabs := HBoxContainer.new()
	m.content.add_child(tabs)
	for t in GameData.slots().tabs:
		var b: Button = m._button(tabs, "%s  (%d)" % [t[1], _worn_count(t[0])], func():
			tab = t[0]
			redraw.call())
		if t[0] == tab:
			b.modulate = Color(1.0, 0.85, 0.4)

	match tab:
		"body": _body_table()
		"jewelry": _jewelry()
		"weapons": _weapons()

	_bulk_actions()
	_selected_panel()
	_item_list()


func _worn_count(tab_id: String) -> int:
	var n := 0
	for pos in who.gear:
		if GameData.slots().kinds[Gear.kind_of(pos)].tab == tab_id:
			n += 1
	return n


func _summary_line(s: Dictionary) -> String:
	var total_slots := Gear.all_positions().size()
	return "Wearing %d of %d slots.   Damage/s %.1f    Max HP %d    Armor %d    Crit %d%%" % [
		who.gear.size(), total_slots, s.dps, roundi(s.max_hp), roundi(s.armor), roundi(s.crit * 100)]


## Short rule reminders that apply to what you wear right now.
func _notes(s: Dictionary) -> Array:
	var out := []
	var names: Array = GameData.slots().weight_names
	if s.weight_class >= 0:
		var line := "Armor weight: %s (your class is trained in %s)." % [names[s.weight_class], names[int(Run.class_def().trained)]]
		if s.untrained_steps > 0:
			line += " Too heavy: -%d%% attack speed." % (15 * s.untrained_steps)
		if s.weight_class == 2:
			line += " Heavy armor: -10% move speed."
		out.append(line)
	if s.ring_strain > 0:
		out.append("Ring Strain: %d rings past the fourth cost you %d%% max HP." % [s.ring_strain, 2 * s.ring_strain])
	if who.gear.has("gauntlets"):
		out.append("Gauntlets leave room for only one ring per hand.")
	if not who.gear.has("gloves") and not who.gear.has("gauntlets"):
		out.append("Bare hands: +5% crit.")
	if who.gear.has("chest"):
		for pos in who.gear:
			if who.gear[pos].get("robe", false):
				out.append("Your robe does nothing while you wear chest armor.")
				break
	return out


# --- the doll ------------------------------------------------------------------

func _body_table() -> void:
	var slots: Dictionary = GameData.slots()
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 4)
	m.content.add_child(grid)
	var spacer := Control.new()
	grid.add_child(spacer)
	for layer in slots.layers:
		m._add_label(grid, layer[1], 13, DIM).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for area in slots.areas:
		var kinds_here := []
		for kind in slots.kinds:
			var def: Dictionary = slots.kinds[kind]
			if def.tab == "body" and def.area == area[0]:
				kinds_here.append(kind)
		if kinds_here.is_empty():
			continue
		var area_label: Label = m._add_label(grid, area[1], 13, DIM)
		area_label.custom_minimum_size = Vector2(80, 0)
		for layer in slots.layers:
			var cell := HBoxContainer.new()
			cell.add_theme_constant_override("separation", 3)
			grid.add_child(cell)
			var any := false
			for kind in kinds_here:
				if slots.kinds[kind].layer == layer[0]:
					for pos in Gear.positions(kind):
						cell.add_child(_slot_button(pos, 168 if _layer_kinds(kinds_here, layer[0]) == 1 else 82))
						any = true
			if not any:
				cell.custom_minimum_size = Vector2(168, 0)


func _layer_kinds(kinds_here: Array, layer: String) -> int:
	var n := 0
	for kind in kinds_here:
		if GameData.slots().kinds[kind].layer == layer:
			n += Gear.positions(kind).size()
	return n


func _jewelry() -> void:
	_jewelry_group("Rings (left hand)", Gear.positions("ring").slice(0, 5))
	_jewelry_group("Rings (right hand)", Gear.positions("ring").slice(5, 10))
	_jewelry_group("Bracelets (left wrist). Identical ones stack: the 2nd gives 75%, the 3rd 50%.", Gear.positions("bracelet").slice(0, 3))
	_jewelry_group("Bracelets (right wrist)", Gear.positions("bracelet").slice(3, 6))
	_jewelry_group("Neck: one amulet and two chains", Gear.positions("amulet") + Gear.positions("chain"))
	_jewelry_group("Charms on the belt (a Rare belt holds 2, a Legendary belt 3)", Gear.positions("charm"))


func _jewelry_group(title: String, positions: Array) -> void:
	m._add_label(m.content, title, 13, DIM)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	m.content.add_child(row)
	for pos in positions:
		row.add_child(_slot_button(pos, 116))


func _weapons() -> void:
	m._add_label(m.content, "Hands", 13, DIM)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	m.content.add_child(row)
	row.add_child(_slot_button("weapon", 250))
	row.add_child(_slot_button("offhand", 250))
	m._text("The off-hand is a class item: shield, quiver, spellbook, poison vial, holy symbol, pact relic, skull lantern, glass censer or war trophy.", DIM)


## One slot on the doll: shows the worn item (coloured by rarity) or the empty slot's name.
func _slot_button(pos: String, width: float) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(width, 34)
	b.clip_text = true
	b.add_theme_font_size_override("font_size", 11)
	var active := Gear.position_active(who.gear, pos)
	var item = who.gear.get(pos)
	var color := Color("3a3345")
	var text := ""
	if item != null:
		color = ItemFactory.rarity_color(item)
		text = ItemFactory.display_name(item)
		if not active:
			text = "(off) " + text
			color = color.darkened(0.5)
		b.tooltip_text = "%s\n%s%s" % [ItemFactory.display_name(item), "\n".join(ItemFactory.describe(item)),
			"" if active else "\nNot working: " + Gear.inactive_reason(who.gear, pos)]
	else:
		text = Gear.pos_name(pos)
		if not active:
			text += " (blocked)"
		b.tooltip_text = "%s: empty. Click to list items that fit." % Gear.pos_name(pos)
	b.text = text
	var picked := selected_pos == pos
	for state in ["normal", "hover", "pressed", "focus"]:
		var sb: StyleBoxFlat = m._panel_style(Color("2a2236") if picked else Color("141018"), Color.WHITE if picked else color)
		sb.set_content_margin_all(3)
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_color_override("font_color", color if item != null else Color("6a6275"))
	b.pressed.connect(_on_slot.bind(pos))
	return b


func _on_slot(pos: String) -> void:
	var kind := Gear.kind_of(pos)
	if not selected.is_empty() and selected.slot == kind:       # wear the picked item right here
		var item := selected
		var err: String = who.equip(item, pos)
		_done(err, "Now wearing %s." % ItemFactory.display_name(item))
		selected = {}
		return
	if who.gear.has(pos):
		selected = {}
		selected_pos = pos
		message = ""
	else:
		filter_kind = kind
		selected_pos = ""
		message = "Showing items that fit: %s." % Gear.kind_name(kind)
	redraw.call()


# --- bulk actions -----------------------------------------------------------------

func _all_items() -> Array:
	return who.everything() if who == Home else who.carried()


func _is_upgrade(item: Dictionary) -> bool:
	var d: Vector2i = who.compare(item)
	return d.x + d.y > 0 and d.x >= -3 and d.y >= -3


func _bulk_actions() -> void:
	m._heading("Bulk actions")
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	m.content.add_child(row)
	m._button(row, "Wear all upgrades", func():
		var n := 0
		for item in _all_items().duplicate():
			if _is_upgrade(item) and who.equip(item) == "":
				n += 1
		_done("", "Now wearing %d upgrade%s." % [n, "" if n == 1 else "s"]))
	var junk := _all_items().filter(func(i): return i.rarity <= 1 and not _is_upgrade(i))
	var total := 0
	for item in junk:
		total += who.dispose_value(item)
	var junk_btn: Button = m._confirm_button(row, "Sell junk (%d Common/Magic, +%dg)" % [junk.size(), total], func():
		for item in junk:
			who.dispose(item)
		selected = {}
		_done("", "Sold %d items for %dg." % [junk.size(), total]))
	junk_btn.disabled = junk.is_empty()
	if who == Home:
		m._button(row, "Carried items to stash", func():
			var n := 0
			for item in (Home.bag + Home.jewelry).duplicate():
				if Home.move_to_stash(item) == "":
					n += 1
			_done("", "Moved %d items to the stash." % n))
	m._confirm_button(row, "Take everything off", func():
		var n := 0
		for pos in who.gear.keys():
			if pos != "weapon" and who.unequip(pos) == "":
				n += 1
		selected_pos = ""
		_done("", "Took off %d items." % n))


# --- the selected item ------------------------------------------------------------------

func _selected_panel() -> void:
	if selected_pos != "" and who.gear.has(selected_pos):
		var item: Dictionary = who.gear[selected_pos]
		m._heading("Worn: %s" % Gear.pos_name(selected_pos))
		var box: VBoxContainer = m._item_card(m._row(), item)
		m._button(box, "Take off", func():
			var err: String = who.unequip(selected_pos)
			selected_pos = ""
			_done(err, "Took off %s." % ItemFactory.display_name(item)))
		return
	if selected.is_empty():
		return
	m._heading("Selected   (click a matching slot above to wear it there)")
	var item := selected
	var box: VBoxContainer = m._item_card(m._row(), item)
	m._button(box, "Wear", func():
		var err: String = who.equip(item)
		selected = {}
		_done(err, "Now wearing %s." % ItemFactory.display_name(item)))
	if who == Home:
		if Home.stash.any(func(i): return is_same(i, item)):
			m._button(box, "Move to backpack", func(): _done(Home.move_to_bag(item), "Moved to your backpack."))
		else:
			m._button(box, "Move to stash", func(): _done(Home.move_to_stash(item), "Moved to the stash."))
	m._confirm_button(box, ("Sell +%dg" if who == Home else "Scrap +%dg") % who.dispose_value(item), func():
		var name := ItemFactory.display_name(item)
		who.dispose(item)
		selected = {}
		_done("", "Sold %s." % name), item.rarity >= 2)


# --- the item list ----------------------------------------------------------------------

func _item_list() -> void:
	m._heading("Items you carry")
	# Filters.
	var bar := HFlowContainer.new()
	bar.add_theme_constant_override("h_separation", 8)
	m.content.add_child(bar)
	var kind_pick := OptionButton.new()
	kind_pick.add_item("All kinds")
	var kind_ids := ["all"]
	for kind in GameData.slots().kinds:
		kind_pick.add_item(Gear.kind_name(kind))
		kind_ids.append(kind)
	kind_pick.select(kind_ids.find(filter_kind))
	kind_pick.item_selected.connect(func(i):
		filter_kind = kind_ids[i]
		redraw.call())
	bar.add_child(kind_pick)
	var rarity_pick := OptionButton.new()
	rarity_pick.add_item("Any rarity")
	for r in GameData.RARITIES:
		rarity_pick.add_item(r.name)
	rarity_pick.select(filter_rarity + 1)
	rarity_pick.item_selected.connect(func(i):
		filter_rarity = i - 1
		redraw.call())
	bar.add_child(rarity_pick)
	if who == Home:
		var where_pick := OptionButton.new()
		var where_ids := ["all", "carried", "stash"]
		for label in ["Backpack, pouch and stash", "Backpack and pouch only", "Stash only"]:
			where_pick.add_item(label)
		where_pick.select(where_ids.find(filter_where))
		where_pick.item_selected.connect(func(i):
			filter_where = where_ids[i]
			redraw.call())
		bar.add_child(where_pick)
	var up := CheckBox.new()
	up.text = "Upgrades only"
	up.button_pressed = only_upgrades
	up.toggled.connect(func(on):
		only_upgrades = on
		redraw.call())
	bar.add_child(up)
	m._button(bar, "Clear filters", func():
		filter_kind = "all"
		filter_rarity = -1
		filter_where = "all"
		only_upgrades = false
		redraw.call())

	# What passes the filters.
	var shown := []
	for item in _all_items():
		if filter_kind != "all" and item.slot != filter_kind:
			continue
		if filter_rarity >= 0 and item.rarity != filter_rarity:
			continue
		if who == Home:
			var in_stash: bool = Home.stash.any(func(i): return is_same(i, item))
			if filter_where == "carried" and in_stash:
				continue
			if filter_where == "stash" and not in_stash:
				continue
		if only_upgrades and not _is_upgrade(item):
			continue
		shown.append(item)
	shown.sort_custom(func(a, b):
		if a.rarity != b.rarity:
			return a.rarity > b.rarity
		return a.slot < b.slot)
	var counts := ""
	if who == Home:
		counts = "   Backpack %d/%d    Pouch %d/%d    Stash %d/%d" % [Home.bag.size(), Home.BAG_CAPACITY,
			Home.jewelry.size(), Home.JEWELRY_CAPACITY, Home.stash.size(), Home.STASH_CAPACITY]
	m._text("%d shown of %d.%s" % [shown.size(), _all_items().size(), counts], DIM)
	if shown.size() > 0:
		var total := 0
		for item in shown:
			total += who.dispose_value(item)
		var sell_btn: Button = m._confirm_button(m.content, "%s everything shown (%d items, +%dg)" % ["Sell" if who == Home else "Scrap", shown.size(), total], func():
			for item in shown:
				who.dispose(item)
			selected = {}
			_done("", "Sold %d items for %dg." % [shown.size(), total]))
		sell_btn.modulate = Color(1, 0.8, 0.8)
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	m.content.add_child(flow)
	for item in shown.slice(0, 80):
		flow.add_child(_tile(item))
	if shown.size() > 80:
		m._text("Only the first 80 are drawn. Use the filters to narrow the list.", DIM)


## A small clickable tile: name, kind, and the quick compare ("Dmg +4% Tough -2%").
func _tile(item: Dictionary) -> Button:
	var b := Button.new()
	var d: Vector2i = who.compare(item)
	var tag := "  [stash]" if (who == Home and Home.stash.any(func(i): return is_same(i, item))) else ""
	b.text = "%s\n%s%s\nDmg %+d%%  Tough %+d%%" % [ItemFactory.display_name(item), ItemFactory.kind_label(item), tag, d.x, d.y]
	b.custom_minimum_size = Vector2(150, 56)
	b.add_theme_font_size_override("font_size", 10)
	b.clip_text = true
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var color := ItemFactory.rarity_color(item)
	var is_selected := not selected.is_empty() and is_same(selected, item)
	var edge := color
	if d.x + d.y > 0 and d.x >= -3 and d.y >= -3:
		edge = GOOD if not is_selected else Color.WHITE        # a green edge marks an upgrade
	for state in ["normal", "hover", "pressed", "focus"]:
		var sb: StyleBoxFlat = m._panel_style(Color("2a2236") if is_selected else Color("1a1422"), edge)
		sb.set_content_margin_all(4)
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_color_override("font_color", color)
	b.tooltip_text = "%s\n%s\n%s" % [ItemFactory.display_name(item), ItemFactory.kind_label(item), "\n".join(ItemFactory.describe(item))]
	b.pressed.connect(func():
		selected = item
		selected_pos = ""
		redraw.call())
	return b


## After any change: refresh stats, save at home, and redraw.
func _done(error: String, success: String) -> void:
	if who == Home:
		Run.clear_run()
		Home.save()
	message = error if error != "" else success
	redraw.call()
