class_name World
extends Node2D
## The overworld: a walkable map of Embervale and the lands around it.
##
## You walk (W A S D, arrow keys, or click), talk to people (E), step into buildings (E at the door) and
## fight whatever you bump into. Foes you can see on the road are real groups: they notice you, chase you, and
## touching one starts an auto-battle (see battle.gd, kind "field"). Winning pays gold, loot and world xp.
##
## The map, people, quests and dialogue are data in scripts/systems/world_data.gd and world_story.gd.
## This file is the engine: movement, drawing, the HUD, quests, dialogue and starting fights.
##
## Node2D scaled 2x in main.gd so one world pixel is two screen pixels. The HUD is a CanvasLayer (crisp text).

const T := WorldData.TILE
const VIEW := Vector2(480, 270)        # what the screen shows, in world pixels
const HERO_R := 4.0

var m                                  # main.gd
var tiles := PackedByteArray()
var ground_tex := {}                   # tile kind -> Array of textures (variants)
var water_tex: Array = []
var hero := {"pos": Vector2.ZERO, "vel": Vector2.ZERO, "facing": 1.0, "anim": 0.0, "moving": false, "invuln": 0.0}
var cam := Vector2.ZERO
var mobs: Array = []
var npc_tex := {}
var clock := 0.0
var zone := "town"
var target = null                      # click-to-move destination (Vector2) or null
var active := true                     # false while a menu, battle or expedition screen is on top
var talking := false
var paused := false                    # the pause menu is open
var _reveal := 0.0                     # characters of the current line shown so far
var _reveal_done := true               # the whole line is on screen
var _open_age := 0.0                   # seconds since the dialogue box opened (stops a held key skipping through it)
var pause_panel: PanelContainer
var tint: ColorRect
var in_fight := false
var current_interact := {}
var toasts: Array = []                 # [text, color, life]
var banner_text := ""
var banner_life := 0.0
var regen_acc := 0.0
var chests_open := {}

var hud: CanvasLayer
var hud_root: Control
var hp_bar: Control
var info_label: Label
var quest_label: RichTextLabel
var prompt_label: Label
var banner_label: Label
var toast_label: RichTextLabel
var dialog_panel: PanelContainer
var dialog_who: Label
var dialog_text: RichTextLabel
var dialog_choices: VBoxContainer
var journal_panel: PanelContainer
var journal_text: RichTextLabel
var _node = {}                         # the dialogue node on screen
var _choice_rows: Array = []
var _hud_timer := 0.0


# ===========================================================================
# SETUP
# ===========================================================================

func setup(main_screen) -> void:
	m = main_screen
	scale = Vector2(2, 2)
	tiles = WorldData.build_tiles()
	_make_ground()
	_build_hud()
	hero.pos = _tile_center(WorldData.PLAYER_START)
	zone = "town"
	_spawn_mobs()
	_refresh_bosses()
	_update_cam(true)
	if not Home.flags.get("intro_done", false):
		call_deferred("_open_dialog", WorldStory.intro())


## Called whenever the world comes back on screen (after a shop, a fight, an expedition).
func resume() -> void:
	visible = true
	hud.visible = true
	active = true
	talking = false
	paused = false
	dialog_panel.visible = false
	pause_panel.visible = false
	in_fight = false
	set_process(true)
	Run.clear_run()
	Run.hp = Run.stats.max_hp * clampf(Home.world_hp, 0.05, 1.0)
	_check_quests()
	_refresh_bosses()
	_update_hud(true)
	Sfx.music(WorldData.ZONES[zone].music)


func suspend() -> void:
	active = false
	visible = false
	hud.visible = false
	set_process(false)


func _tile_center(t: Vector2i) -> Vector2:
	return Vector2(t.x * T + T / 2.0, t.y * T + T / 2.0)


# ===========================================================================
# ART: ground tiles
# ===========================================================================

func _make_ground() -> void:
	var bases := {WorldData.GRASS: Color("38492b"), WorldData.ROAD: Color("6a5840"), WorldData.PLAZA: Color("575260"),
		WorldData.ASH: Color("47423f"), WorldData.RUIN: Color("45464e"), WorldData.DEAD: Color("55502f"), WorldData.BRIDGE: Color("6b4a2a"),
		WorldData.WATER: Color("25455f")}
	for kind in bases:
		ground_tex[kind] = []
		for variant in 4:
			ground_tex[kind].append(_ground_image(kind, variant, bases[kind], 0))
	for f in 2:
		water_tex.append(_ground_image(WorldData.WATER, 0, bases[WorldData.WATER], f + 1))


func _ground_image(kind: int, variant: int, base: Color, frame: int) -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = kind * 1000 + variant * 31 + frame * 7
	var img := Image.create_empty(T, T, false, Image.FORMAT_RGBA8)
	img.fill(base)
	for i in 26:
		var x := rng.randi() % T
		var y := rng.randi() % T
		var shade := rng.randf_range(-0.07, 0.09)
		img.set_pixel(x, y, base.lightened(shade) if shade > 0 else base.darkened(-shade))
	match kind:
		WorldData.PLAZA:     # cobbles
			for i in T:
				img.set_pixel(i, 7, base.darkened(0.18))
				img.set_pixel(7 if i < 8 else 15, i, base.darkened(0.18))
		WorldData.ROAD:      # pebbles
			for i in 5:
				var px := rng.randi() % (T - 1)
				var py := rng.randi() % (T - 1)
				img.set_pixel(px, py, base.lightened(0.2))
				img.set_pixel(px + 1, py, base.darkened(0.2))
		WorldData.WATER:
			for i in 3:
				var y := (rng.randi() % (T - 2)) + 1
				var x := (rng.randi() % 8) + frame * 3
				for k in 5:
					img.set_pixel((x + k) % T, y, base.lightened(0.28))
		WorldData.BRIDGE:
			for y in [3, 7, 11, 15]:
				for x in T:
					img.set_pixel(x, y % T, base.darkened(0.3))
		WorldData.RUIN:
			if variant % 2 == 0:
				for i in 7:
					img.set_pixel((3 + i) % T, (2 + i * 2) % T, base.darkened(0.3))
		WorldData.GRASS:
			if variant == 0:      # a tuft
				img.set_pixel(5, 8, Color("5a7a3a"))
				img.set_pixel(6, 7, Color("5a7a3a"))
			if variant == 2:      # a flower
				img.set_pixel(10, 5, Color("d8d870"))
	return ImageTexture.create_from_image(img)


func _ground_for_tile(x: int, y: int) -> Texture2D:
	var kind: int = tiles[y * WorldData.W + x]
	if kind in [WorldData.TREE, WorldData.ROCK, WorldData.WALL, WorldData.FOG]:
		match WorldData.zone_at(Vector2i(x, y)):
			"moor": kind = WorldData.ASH
			"chapel": kind = WorldData.RUIN
			"town": kind = WorldData.PLAZA
			_: kind = WorldData.GRASS
		if tiles[y * WorldData.W + x] == WorldData.WALL:
			kind = WorldData.RUIN
	if kind == WorldData.WATER:
		return water_tex[int(clock * 1.6) % 2]
	var variants: Array = ground_tex[kind]
	return variants[(x * 7 + y * 13) % variants.size()]


# ===========================================================================
# HUD
# ===========================================================================

func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.layer = 5
	m.add_child(hud)
	hud_root = Control.new()
	hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.theme = m.theme
	hud.add_child(hud_root)

	# Top left: health, level, gold, place.
	var left := PanelContainer.new()
	left.position = Vector2(12, 10)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(left)
	var lv := VBoxContainer.new()
	left.add_child(lv)
	hp_bar = Control.new()
	hp_bar.custom_minimum_size = Vector2(230, 22)
	hp_bar.draw.connect(_draw_hp_bar)
	lv.add_child(hp_bar)
	info_label = Label.new()
	info_label.add_theme_font_size_override("font_size", 14)
	lv.add_child(info_label)

	# Top right: buttons and the quest tracker.
	var right := VBoxContainer.new()
	right.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	right.position = Vector2(960 - 292, 10)
	right.custom_minimum_size = Vector2(280, 0)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(right)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	right.add_child(buttons)
	for entry in [["Gear [I]", _open_gear], ["Journal [J]", _toggle_journal]]:
		var b := Button.new()
		b.text = entry[0]
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(entry[1])
		buttons.add_child(b)
	quest_label = RichTextLabel.new()
	quest_label.bbcode_enabled = true
	quest_label.fit_content = true
	quest_label.scroll_active = false
	quest_label.custom_minimum_size = Vector2(280, 0)
	quest_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quest_label.add_theme_font_size_override("normal_font_size", 13)
	quest_label.add_theme_font_size_override("bold_font_size", 13)
	right.add_child(quest_label)

	# Middle: interaction prompt, zone banner, toasts.
	prompt_label = Label.new()
	prompt_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt_label.position = Vector2(300, 470)
	prompt_label.custom_minimum_size = Vector2(360, 0)
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.add_theme_font_size_override("font_size", 16)
	prompt_label.add_theme_color_override("font_color", Color("ffe27a"))
	prompt_label.add_theme_color_override("font_outline_color", Color.BLACK)
	prompt_label.add_theme_constant_override("outline_size", 6)
	hud_root.add_child(prompt_label)
	banner_label = Label.new()
	banner_label.position = Vector2(180, 70)
	banner_label.custom_minimum_size = Vector2(600, 0)
	banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_label.add_theme_font_size_override("font_size", 30)
	banner_label.add_theme_color_override("font_color", Color("e8dcc8"))
	banner_label.add_theme_color_override("font_outline_color", Color.BLACK)
	banner_label.add_theme_constant_override("outline_size", 8)
	hud_root.add_child(banner_label)
	toast_label = RichTextLabel.new()
	toast_label.bbcode_enabled = true
	toast_label.fit_content = true
	toast_label.scroll_active = false
	toast_label.position = Vector2(12, 430)
	toast_label.custom_minimum_size = Vector2(360, 90)
	toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_label.add_theme_font_size_override("normal_font_size", 14)
	hud_root.add_child(toast_label)

	# The dialogue box.
	dialog_panel = PanelContainer.new()
	dialog_panel.position = Vector2(110, 300)
	dialog_panel.custom_minimum_size = Vector2(740, 0)
	dialog_panel.visible = false
	hud_root.add_child(dialog_panel)
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 6)
	dialog_panel.add_child(dv)
	dialog_who = Label.new()
	dialog_who.add_theme_font_size_override("font_size", 18)
	dialog_who.add_theme_color_override("font_color", Color("e0a43a"))
	dv.add_child(dialog_who)
	dialog_text = RichTextLabel.new()
	dialog_text.bbcode_enabled = true
	dialog_text.fit_content = true
	dialog_text.scroll_active = false
	dialog_text.custom_minimum_size = Vector2(720, 0)
	dialog_text.add_theme_font_size_override("normal_font_size", 15)
	dv.add_child(dialog_text)
	dialog_choices = VBoxContainer.new()
	dv.add_child(dialog_choices)

	# The pause menu (Esc).
	pause_panel = PanelContainer.new()
	pause_panel.position = Vector2(360, 150)
	pause_panel.custom_minimum_size = Vector2(240, 0)
	pause_panel.visible = false
	hud_root.add_child(pause_panel)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 8)
	pause_panel.add_child(pv)
	var pt := Label.new()
	pt.text = "Paused"
	pt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pt.add_theme_font_size_override("font_size", 20)
	pt.add_theme_color_override("font_color", Color("e0a43a"))
	pv.add_child(pt)
	for entry in [["Resume", _toggle_pause], ["Save game", _save_now], ["Exit to title", _exit_to_title]]:
		var pb := Button.new()
		pb.text = entry[0]
		pb.focus_mode = Control.FOCUS_NONE
		pb.pressed.connect(entry[1])
		pv.add_child(pb)

	# A faint colour over the whole screen that grows with the dream.
	tint = ColorRect.new()
	tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tint.color = Dream.screen_tint()
	hud.add_child(tint)
	hud.move_child(tint, 0)

	# The journal.
	journal_panel = PanelContainer.new()
	journal_panel.position = Vector2(120, 40)
	journal_panel.custom_minimum_size = Vector2(720, 450)
	journal_panel.visible = false
	hud_root.add_child(journal_panel)
	var jv := VBoxContainer.new()
	journal_panel.add_child(jv)
	journal_text = RichTextLabel.new()
	journal_text.bbcode_enabled = true
	journal_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	journal_text.custom_minimum_size = Vector2(700, 390)
	journal_text.add_theme_font_size_override("normal_font_size", 14)
	jv.add_child(journal_text)
	var close := Button.new()
	close.text = "Close [J]"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(_toggle_journal)
	jv.add_child(close)


func _draw_hp_bar() -> void:
	var frac: float = clampf(Run.hp / maxf(1.0, Run.stats.max_hp), 0.0, 1.0)
	hp_bar.draw_rect(Rect2(0, 0, 230, 16), Color.BLACK)
	hp_bar.draw_rect(Rect2(2, 2, 226 * frac, 12), Color("8f1d1d"))
	hp_bar.draw_rect(Rect2(2, 2, 226 * frac, 5), Color("c0392b"))
	hp_bar.draw_string(ThemeDB.fallback_font, Vector2(8, 13), "%d / %d" % [ceili(Run.hp), roundi(Run.stats.max_hp)], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("e8dcc8"))
	# A thin bar for progress to the next level, instead of xp numbers.
	var lvl := Home.world_level()
	var from := Home.world_xp_for(lvl)
	var span := maxf(1.0, float(Home.world_xp_for(lvl + 1) - from))
	var xp_frac: float = clampf(float(Home.world_xp - from) / span, 0.0, 1.0) if lvl < 30 else 1.0
	hp_bar.draw_rect(Rect2(0, 17, 230, 4), Color.BLACK)
	hp_bar.draw_rect(Rect2(1, 18, 228 * xp_frac, 2), Color("2f9d4c"))


func _toggle_pause() -> void:
	if talking or in_fight:
		return
	paused = not paused
	pause_panel.visible = paused
	target = null


func _save_now() -> void:
	Home.save()
	Meta.save()
	_toast("Game saved.", Color("6fe07f"))
	Sfx.play("click")


func _exit_to_title() -> void:
	Home.save()
	paused = false
	m.show_title()


func _update_hud(force := false) -> void:
	tint.color = Dream.screen_tint()
	hp_bar.queue_redraw()
	var lvl := Home.world_level()
	info_label.text = "Level %d    Gold %d\n%s" % [lvl, Home.gold, WorldData.ZONES[zone].name]
	# Quest tracker.
	var t := ""
	for id in WorldData.QUESTS:
		var st := int(Home.quests.get(id, 0))
		if st == 1 or st == 2:
			var q: Dictionary = WorldData.QUESTS[id]
			t += "[b][color=#e0a43a]%s[/color][/b]\n" % q.name
			if st == 2:
				t += "[color=#6fe07f]Ready: talk to %s[/color]\n" % WorldData.NPCS[q.giver].name
			else:
				var prog: Array = Home.quest_prog.get(id, [])
				for i in q.obj.size():
					var o: Dictionary = q.obj[i]
					var have := int(prog[i]) if i < prog.size() else 0
					var need := int(o.get("n", 1))
					var done := have >= need
					t += "[color=%s] - %s%s[/color]\n" % ["#6fe07f" if done else "#c8c0b0", o.label, "" if need <= 1 else " (%d/%d)" % [mini(have, need), need]]
	quest_label.text = t
	# Toasts.
	var tt := ""
	for toast in toasts:
		tt += "[color=#%s]%s[/color]\n" % [(toast[1] as Color).to_html(false), toast[0]]
	toast_label.text = tt
	toast_label.position.y = 520 - toast_label.size.y


func _toast(text: String, color := Color("e8dcc8")) -> void:
	toasts.append([text, color, 6.0])
	if toasts.size() > 5:
		toasts.pop_front()


func _show_banner(text: String) -> void:
	banner_text = text
	banner_life = 3.0
	banner_label.text = text
	banner_label.modulate.a = 1.0


# ===========================================================================
# MAIN LOOP
# ===========================================================================

func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	clock += delta
	for t in toasts:
		t[2] -= delta
	toasts = toasts.filter(func(t): return t[2] > 0.0)
	if banner_life > 0.0:
		banner_life -= delta
		banner_label.modulate.a = clampf(banner_life, 0.0, 1.0)
	if active and not talking and not paused and not in_fight and not journal_panel.visible:
		_move_hero(delta)
		_mobs_step(delta)
		_regen(delta)
		_zone_check()
		_find_interaction()
	else:
		prompt_label.text = "" if talking or paused or in_fight else prompt_label.text
	if talking:
		_open_age += delta
		_step_reveal(delta)
	hero.anim += delta
	_hud_timer -= delta
	if _hud_timer <= 0.0:
		_hud_timer = 0.15
		_update_hud()
	_update_cam(false)
	queue_redraw()


func _update_cam(snap: bool) -> void:
	var want: Vector2 = hero.pos - VIEW / 2.0
	want = want.clamp(Vector2.ZERO, Vector2(WorldData.W * T, WorldData.H * T) - VIEW)
	cam = want if snap else cam.lerp(want, 0.18)
	var cam_px := cam.round()
	position = -cam_px * 2.0


func _regen(delta: float) -> void:
	var chased := false
	for mob in mobs:
		if mob.alive and mob.state == "chase":
			chased = true
	if chased or Run.hp >= Run.stats.max_hp:
		return
	var rate := 0.012 if zone != "town" else 0.06
	Run.hp = minf(Run.stats.max_hp, Run.hp + Run.stats.max_hp * rate * delta)
	Home.world_hp = Run.hp / Run.stats.max_hp


func _zone_check() -> void:
	var z := WorldData.zone_at(Vector2i(int(hero.pos.x / T), int(hero.pos.y / T)))
	if z != zone:
		zone = z
		_show_banner(WorldData.ZONES[z].name)
		Sfx.music(WorldData.ZONES[z].music)
		if z == "town":
			Run.hp = Run.stats.max_hp
			Home.world_hp = 1.0


# ===========================================================================
# MOVEMENT
# ===========================================================================

func _blocked_tile(tx: int, ty: int) -> bool:
	if tx < 0 or ty < 0 or tx >= WorldData.W or ty >= WorldData.H:
		return true
	return tiles[ty * WorldData.W + tx] in WorldData.BLOCKED


func _can_stand(p: Vector2, r := HERO_R) -> bool:
	var x0 := int((p.x - r) / T)
	var x1 := int((p.x + r) / T)
	var y0 := int((p.y - r * 0.6) / T)
	var y1 := int((p.y + 1.0) / T)
	for ty in range(y0, y1 + 1):
		for tx in range(x0, x1 + 1):
			if _blocked_tile(tx, ty):
				return false
	return true


func _npc_blocks(p: Vector2) -> bool:
	for id in WorldData.NPCS:
		if p.distance_to(_npc_pos(id)) < 7.0:
			return true
	for poi in WorldData.POIS:
		if poi.kind == "chest" and p.distance_to(_tile_center(poi.tile)) < 7.0:
			return true
	return false


## Move with sliding: try the whole step, then each axis on its own.
func _step_to(p: Vector2, step: Vector2, r := HERO_R) -> Vector2:
	var full := p + step
	if _can_stand(full, r) and not _npc_blocks(full):
		return full
	var ax := Vector2(p.x + step.x, p.y)
	if _can_stand(ax, r) and not _npc_blocks(ax):
		return ax
	var ay := Vector2(p.x, p.y + step.y)
	if _can_stand(ay, r) and not _npc_blocks(ay):
		return ay
	return p


func _move_hero(delta: float) -> void:
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): dir.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): dir.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): dir.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): dir.y += 1.0
	if dir != Vector2.ZERO:
		target = null
	elif target != null:
		var to: Vector2 = target - hero.pos
		if to.length() < 3.0:
			target = null
		else:
			dir = to.normalized()
	hero.invuln -= delta
	var speed: float = 62.0 * Run.stats.move_speed / 34.0
	var want: Vector2 = dir.normalized() * speed
	hero.vel = hero.vel.lerp(want, minf(1.0, delta * 14.0))
	hero.moving = hero.vel.length() > 8.0
	if hero.vel.length() > 0.5:
		var old: Vector2 = hero.pos
		hero.pos = _step_to(hero.pos, hero.vel * delta)
		if target != null and hero.pos.distance_to(old) < 0.05:
			target = null                       # walked into something: stop
	if absf(hero.vel.x) > 4.0:
		hero.facing = 1.0 if hero.vel.x > 0 else -1.0


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if talking:
			_dialog_key(event.keycode)
			get_viewport().set_input_as_handled()
			return
		if paused:
			if event.keycode == KEY_ESCAPE:
				_toggle_pause()
			get_viewport().set_input_as_handled()
			return
		match event.keycode:
			KEY_E, KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
				if active and not in_fight and not journal_panel.visible:
					_interact()
				get_viewport().set_input_as_handled()
			KEY_I:
				if active and not in_fight:
					_open_gear()
					get_viewport().set_input_as_handled()
			KEY_J, KEY_TAB:
				_toggle_journal()
				get_viewport().set_input_as_handled()
			KEY_ESCAPE:
				if journal_panel.visible:
					_toggle_journal()
				elif active and not in_fight:
					_toggle_pause()
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if active and not talking and not paused and not in_fight and not journal_panel.visible:
			target = get_local_mouse_position()


# ===========================================================================
# DRAWING
# ===========================================================================

func _draw() -> void:
	var c := cam.round()
	var x0 := maxi(0, int(c.x / T))
	var y0 := maxi(0, int(c.y / T))
	var x1 := mini(WorldData.W - 1, int((c.x + VIEW.x) / T) + 1)
	var y1 := mini(WorldData.H - 1, int((c.y + VIEW.y) / T) + 1)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			draw_texture(_ground_for_tile(x, y), Vector2(x * T, y * T))
	# Everything with height, sorted by its feet so things in front cover things behind.
	var objs: Array = []
	for y in range(y0, y1 + 3):
		for x in range(x0 - 1, x1 + 1):
			if x < 0 or y < 0 or x >= WorldData.W or y >= WorldData.H:
				continue
			var k: int = tiles[y * WorldData.W + x]
			if k == WorldData.TREE:
				objs.append([y * T + T, 0, Vector2i(x, y)])
			elif k == WorldData.ROCK:
				objs.append([y * T + T - 2, 1, Vector2i(x, y)])
	var view_rect := Rect2(c, VIEW).grow(40.0)
	for b in WorldData.BUILDINGS:
		var r: Rect2i = b.rect
		if view_rect.intersects(Rect2(r.position * T, r.size * T)):
			objs.append([(r.position.y + r.size.y) * T, 2, b])
	objs.append([WorldData.GATE_TILE.y * T - 24.0, 3, null])
	for id in WorldData.NPCS:
		var p := _npc_pos(id)
		if view_rect.has_point(p):
			objs.append([p.y, 4, id])
	for poi in WorldData.POIS:
		var p := _tile_center(poi.tile)
		if view_rect.has_point(p):
			objs.append([p.y + 2.0, 5, poi])
	for mob in mobs:
		if mob.alive and view_rect.has_point(mob.pos):
			objs.append([mob.pos.y, 6, mob])
	objs.append([hero.pos.y, 7, null])
	objs.sort_custom(func(a, b): return a[0] < b[0])
	for o in objs:
		match o[1]:
			0: _draw_tree(o[2])
			1: _draw_rock(o[2])
			2: _draw_building(o[2])
			3: _draw_gate()
			4: _draw_npc(o[2])
			5: _draw_poi(o[2])
			6: _draw_mob(o[2])
			7: _draw_hero()
	# Fog at the edge of the known map, and a tint for the zone you are in.
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			if tiles[y * WorldData.W + x] == WorldData.FOG:
				var wob := sin(clock * 0.8 + x * 0.7 + y * 1.3) * 0.08
				draw_rect(Rect2(x * T - 2, y * T - 2, T + 4, T + 4), Color(0.62, 0.66, 0.72, 0.88 + wob))
	var tint: Color = WorldData.ZONES[zone].tint
	if tint.a > 0.0:
		draw_rect(Rect2(c, VIEW), tint)
	_draw_vignette(c)


func _draw_vignette(c: Vector2) -> void:
	draw_rect(Rect2(c.x, c.y, VIEW.x, 10), Color(0, 0, 0, 0.18))
	draw_rect(Rect2(c.x, c.y + VIEW.y - 10, VIEW.x, 10), Color(0, 0, 0, 0.18))
	draw_rect(Rect2(c.x, c.y, 10, VIEW.y), Color(0, 0, 0, 0.18))
	draw_rect(Rect2(c.x + VIEW.x - 10, c.y, 10, VIEW.y), Color(0, 0, 0, 0.18))


func _draw_tree(t: Vector2i) -> void:
	var base := Vector2(t.x * T + T / 2.0, t.y * T + T)
	var z := WorldData.zone_at(t)
	var seed_v := (t.x * 31 + t.y * 17) % 5
	draw_rect(Rect2(base + Vector2(-5, -1), Vector2(10, 2)), Color(0, 0, 0, 0.3))
	if z == "moor" or z == "chapel" or z == "stair":       # bare, twisted trees
		var bark := Color("3a2f2a")
		draw_rect(Rect2(base + Vector2(-1, -16), Vector2(3, 16)), bark)
		draw_rect(Rect2(base + Vector2(-5, -14 - seed_v % 2), Vector2(4, 2)), bark)
		draw_rect(Rect2(base + Vector2(2, -18), Vector2(5, 2)), bark)
		draw_rect(Rect2(base + Vector2(-4, -20), Vector2(2, 5)), bark)
		draw_rect(Rect2(base + Vector2(5, -21), Vector2(2, 4)), bark)
		return
	var dark := z == "greywood"
	draw_rect(Rect2(base + Vector2(-2, -9), Vector2(4, 9)), Color("4a3320"))
	var leaf := Color("1f3a22") if dark else Color("2d5a2a")
	var leaf2 := Color("2b4f2c") if dark else Color("3f7a38")
	draw_circle(base + Vector2(0, -16), 9.0, leaf)
	draw_circle(base + Vector2(-5, -12), 6.0, leaf)
	draw_circle(base + Vector2(5, -12), 6.0, leaf)
	draw_circle(base + Vector2(-2 + seed_v % 3, -18), 5.0, leaf2)


func _draw_rock(t: Vector2i) -> void:
	var base := Vector2(t.x * T + T / 2.0, t.y * T + T - 2)
	draw_rect(Rect2(base + Vector2(-6, -7), Vector2(12, 8)), Color("5a5a64"))
	draw_rect(Rect2(base + Vector2(-5, -9), Vector2(8, 3)), Color("6e6e7a"))
	draw_rect(Rect2(base + Vector2(1, -3), Vector2(5, 4)), Color("45454e"))


func _draw_building(b: Dictionary) -> void:
	var r: Rect2i = b.rect
	var x := r.position.x * T
	var y := r.position.y * T
	var w := r.size.x * T
	var h := r.size.y * T
	draw_rect(Rect2(x - 2, y + h - 3, w + 4, 6), Color(0, 0, 0, 0.3))
	draw_rect(Rect2(x, y + 14, w, h - 14), b.wall)
	draw_rect(Rect2(x, y, w, 26), b.roof)
	draw_rect(Rect2(x - 3, y + 22, w + 6, 5), (b.roof as Color).darkened(0.3))
	for i in int(w / 12.0):
		draw_rect(Rect2(x + 4 + i * 12, y + 3, 6, 2), (b.roof as Color).lightened(0.15))
	# Windows (warm light) and the door.
	var door := WorldData.building_door(b)
	for i in r.size.x:
		var wx := x + i * T
		if r.position.x + i == door.x:
			draw_rect(Rect2(wx + 1, y + h - 22, T - 2, 22), Color("1a1218"))
			draw_rect(Rect2(wx + 2, y + h - 21, T - 4, 21), Color("2b2018"))
			draw_rect(Rect2(wx + 11, y + h - 11, 2, 2), Color("e0a43a"))
		elif i % 2 == 0:
			draw_rect(Rect2(wx + 3, y + 34, 10, 9), Color("1a1218"))
			var flick := 0.8 + 0.2 * sin(clock * 3.0 + i)
			draw_rect(Rect2(wx + 4, y + 35, 8, 7), Color(0.95 * flick, 0.7 * flick, 0.28))
	var font := ThemeDB.fallback_font
	draw_string_outline(font, Vector2(x, y - 4), b.name, HORIZONTAL_ALIGNMENT_CENTER, w, 9, 4, Color.BLACK)
	draw_string(font, Vector2(x, y - 4), b.name, HORIZONTAL_ALIGNMENT_CENTER, w, 9, Color("e8dcc8"))


func _draw_gate() -> void:
	var x := 33 * T
	var y := 6 * T
	draw_rect(Rect2(x, y, 7 * T, 3 * T), Color("34303c"))
	draw_rect(Rect2(x, y, 7 * T, 8), Color("4a4656"))
	for i in 7:
		draw_rect(Rect2(x + i * T + 2, y + 10, 12, 4), Color("2a2630"))
	# The arch with a violet glow of the dream.
	var cx := 36 * T + T / 2.0
	draw_rect(Rect2(cx - 14, y + 14, 28, 34), Color("0c0812"))
	draw_circle(Vector2(cx, y + 14), 14.0, Color("0c0812"))
	var pulse := 0.5 + 0.5 * sin(clock * 2.0)
	draw_rect(Rect2(cx - 10, y + 24, 20, 24), Color(0.5, 0.2, 0.7, 0.25 + 0.15 * pulse))
	var font := ThemeDB.fallback_font
	draw_string_outline(font, Vector2(x, y - 4), "The Weeping Stair  (to the crypt)", HORIZONTAL_ALIGNMENT_CENTER, 7 * T, 9, 4, Color.BLACK)
	draw_string(font, Vector2(x, y - 4), "The Weeping Stair  (to the crypt)", HORIZONTAL_ALIGNMENT_CENTER, 7 * T, 9, Color("c8a0e8"))


func _draw_poi(poi: Dictionary) -> void:
	var p := _tile_center(poi.tile)
	match poi.kind:
		"fire":
			draw_rect(Rect2(p + Vector2(-5, -3), Vector2(10, 4)), Color("3a3a42"))
			if poi.id == "fire_town":      # the well
				draw_rect(Rect2(p + Vector2(-8, -8), Vector2(16, 10)), Color("5a5a66"))
				draw_rect(Rect2(p + Vector2(-6, -6), Vector2(12, 6)), Color("1a1a24"))
				var glow := 0.5 + 0.5 * sin(clock * 2.2)
				draw_rect(Rect2(p + Vector2(-5, -5), Vector2(10, 4)), Color(0.95, 0.5, 0.2, 0.25 + 0.2 * glow))
			else:
				var f := 1.0 + 0.3 * sin(clock * 11.0 + p.x)
				draw_rect(Rect2(p + Vector2(-3, -9 * f), Vector2(6, 9 * f)), Color("e8602a"))
				draw_rect(Rect2(p + Vector2(-1.5, -6 * f), Vector2(3, 6 * f)), Color("ffd45a"))
				draw_circle(p + Vector2(0, -4), 14.0, Color(1.0, 0.55, 0.2, 0.08))
		"chest":
			var opened: bool = Home.flags.get("chest_" + poi.id, false)
			draw_rect(Rect2(p + Vector2(-6, -9), Vector2(12, 9)), Color("5a3a1e"))
			draw_rect(Rect2(p + Vector2(-6, -9), Vector2(12, 3)), Color("7a5a2e") if not opened else Color("2a1a0e"))
			draw_rect(Rect2(p + Vector2(-1, -7), Vector2(2, 3)), Color("e0a43a"))
			if not opened:
				var glint := 0.5 + 0.5 * sin(clock * 3.0 + p.x)
				draw_rect(Rect2(p + Vector2(4, -12), Vector2(2, 2)), Color(1, 0.9, 0.5, glint))
		"sign":
			draw_rect(Rect2(p + Vector2(-1, -10), Vector2(2, 10)), Color("4a3320"))
			draw_rect(Rect2(p + Vector2(-6, -14), Vector2(12, 7)), Color("6a4a2a"))
			draw_rect(Rect2(p + Vector2(-4, -12), Vector2(8, 1)), Color("2a1a0e"))
			draw_rect(Rect2(p + Vector2(-4, -10), Vector2(6, 1)), Color("2a1a0e"))


func _npc_pos(id: String) -> Vector2:
	var tile: Vector2i = WorldData.NPCS[id].tile
	return _tile_center(tile) + Vector2(0, 6)


func _npc_texture(id: String) -> Texture2D:
	if not npc_tex.has(id):
		npc_tex[id] = PixelArt.npc(WorldData.NPCS[id].look)
	return npc_tex[id]


func _draw_npc(id: String) -> void:
	var p := _npc_pos(id)
	var d: Dictionary = WorldData.NPCS[id]
	var tex := _npc_texture(id)
	var bob := sin(clock * 2.0 + p.x) * 0.5
	draw_rect(Rect2(p + Vector2(-5, -1), Vector2(10, 3)), Color(0, 0, 0, 0.35))
	var s := 0.8 if d.get("small", false) else 1.0
	draw_set_transform(p + Vector2(0, bob), 0.0, Vector2(s * (1.0 if hero.pos.x >= p.x else -1.0), s))
	draw_texture(tex, Vector2(-8, -24))
	draw_set_transform(Vector2.ZERO)
	var mark := _npc_marker(id)
	if mark != "":
		var font := ThemeDB.fallback_font
		var by := p.y - 30.0 - absf(sin(clock * 4.0)) * 2.0
		draw_string_outline(font, Vector2(p.x - 6, by), mark, HORIZONTAL_ALIGNMENT_CENTER, 12, 14, 4, Color.BLACK)
		draw_string(font, Vector2(p.x - 6, by), mark, HORIZONTAL_ALIGNMENT_CENTER, 12, 14, Color("ffe27a") if mark == "!" else Color("6fe07f"))
	if hero.pos.distance_to(p) < 40.0:
		var font := ThemeDB.fallback_font
		draw_string_outline(font, Vector2(p.x - 40, p.y + 11), d.name, HORIZONTAL_ALIGNMENT_CENTER, 80, 8, 3, Color.BLACK)
		draw_string(font, Vector2(p.x - 40, p.y + 11), d.name, HORIZONTAL_ALIGNMENT_CENTER, 80, 8, Color("e8dcc8"))


## "!" if this person has a quest to give you, "?" if one is ready to hand in.
func _npc_marker(id: String) -> String:
	for qid in WorldData.QUESTS:
		var q: Dictionary = WorldData.QUESTS[qid]
		if q.giver != id:
			continue
		var st := int(Home.quests.get(qid, 0))
		if st == 2:
			return "?"
		if st == 0 and _quest_available(qid):
			return "!"
	# Seraphine and Vael share a hand-in.
	if (id == "vael" or id == "seraphine") and int(Home.quests.get("moor", 0)) == 2:
		return "?"
	return ""


func _quest_available(qid: String) -> bool:
	match qid:
		"face": return true
		"wood", "moor": return int(Home.quests.get("face", 0)) == 3 and Home.flags.get("met_aldric", false)
		"echo": return int(Home.quests.get("face", 0)) == 3 and (int(Home.quests.get("wood", 0)) == 3 or int(Home.quests.get("moor", 0)) == 3)
		"stair": return int(Home.quests.get("echo", 0)) == 3
	return false


func _draw_mob(mob: Dictionary) -> void:
	var font := ThemeDB.fallback_font
	var scale_v := 3.0 if mob.boss != "" else 1.5
	var types: Array = mob.types
	var shown := mini(types.size(), 1 if mob.boss != "" else 3)
	draw_rect(Rect2(mob.pos + Vector2(-8 * scale_v / 1.5, -1), Vector2(16 * scale_v / 1.5, 3)), Color(0, 0, 0, 0.35))
	for i in shown:
		var type: String = types[i]
		var d: Dictionary = GameData.ENEMIES[type]
		var kind: String = d.get("sprite", type)
		var tex := PixelArt.enemy(kind)
		var tint: Color = mob.tint if mob.boss != "" else d.get("tint", Color.WHITE)
		var off := Vector2((i - (shown - 1) / 2.0) * 9.0, (i % 2) * 3.0 if shown > 1 else 0.0)
		var bob := absf(sin(clock * 5.0 + i * 2.0 + mob.pos.x * 0.1)) * -1.5 if mob.state == "chase" else 0.0
		var flip := -1.0 if hero.pos.x < mob.pos.x else 1.0
		var size := tex.get_size()
		draw_set_transform(mob.pos + off + Vector2(0, bob), 0.0, Vector2(scale_v * flip, scale_v))
		draw_texture(tex, Vector2(-size.x / 2.0, -size.y + 1), tint)
		draw_set_transform(Vector2.ZERO)
	if mob.elite or mob.boss != "":
		draw_circle(mob.pos + Vector2(0, -8), 14.0 if mob.boss == "" else 24.0, Color(1, 0.4, 0.2, 0.14))
	if mob.state == "chase":
		draw_string_outline(font, mob.pos + Vector2(-5, -22 - (18 if mob.boss != "" else 0)), "!", HORIZONTAL_ALIGNMENT_CENTER, 10, 14, 4, Color.BLACK)
		draw_string(font, mob.pos + Vector2(-5, -22 - (18 if mob.boss != "" else 0)), "!", HORIZONTAL_ALIGNMENT_CENTER, 10, 14, Color("ff4a3a"))
	if mob.boss != "":
		var nm: String = WorldData.BOSSES[mob.boss].name
		draw_string_outline(font, mob.pos + Vector2(-50, -46), nm, HORIZONTAL_ALIGNMENT_CENTER, 100, 9, 4, Color.BLACK)
		draw_string(font, mob.pos + Vector2(-50, -46), nm, HORIZONTAL_ALIGNMENT_CENTER, 100, 9, Color("ff9a30"))
	elif hero.pos.distance_to(mob.pos) < 70.0:
		var label: String = GameData.ENEMIES[types[0]].name + ("" if types.size() == 1 else " +%d" % (types.size() - 1)) + (" (champion)" if mob.elite else "")
		draw_string_outline(font, mob.pos + Vector2(-50, 12), label, HORIZONTAL_ALIGNMENT_CENTER, 100, 8, 3, Color.BLACK)
		draw_string(font, mob.pos + Vector2(-50, 12), label, HORIZONTAL_ALIGNMENT_CENTER, 100, 8, Color("ffcf7a") if mob.elite else Color("d8c8b8"))


func _draw_hero() -> void:
	draw_rect(Rect2(hero.pos + Vector2(-5, -1), Vector2(10, 3)), Color(0, 0, 0, 0.4))
	var t: float = hero.anim
	var bob := sin(t * 14.0) * 1.0 if hero.moving else sin(t * 2.5) * 0.4
	PixelArt.draw_hero(self, (hero.pos + Vector2(0, bob)).round(), 1.0, hero.facing, 0.3)


# ===========================================================================
# MOBS: groups of foes wandering the roads
# ===========================================================================

func _spawn_mobs() -> void:
	mobs.clear()
	for zid in WorldData.ZONES:
		var z: Dictionary = WorldData.ZONES[zid]
		var wanted: int = z.packs
		var tries := 0
		var made := 0
		while made < wanted and tries < 400:
			tries += 1
			var tile := Vector2i(randi_range(1, WorldData.W - 2), randi_range(1, WorldData.H - 2))
			if WorldData.zone_at(tile) != zid or _blocked_tile(tile.x, tile.y) or tiles[tile.y * WorldData.W + tile.x] in [WorldData.PLAZA, WorldData.BRIDGE]:
				continue
			if tile.distance_to(Vector2(WorldData.PLAYER_START)) < 12.0:
				continue
			var near_npc := false
			for id in WorldData.NPCS:
				if tile.distance_to(Vector2(WorldData.NPCS[id].tile)) < 7.0:
					near_npc = true
			if near_npc:
				continue
			mobs.append(_make_mob(zid, _tile_center(tile)))
			made += 1


func _make_mob(zid: String, pos: Vector2) -> Dictionary:
	var z: Dictionary = WorldData.ZONES[zid]
	var foes: Array = z.foes
	var first: String = foes.pick_random()
	var types: Array = [first]
	var extra := randi_range(1, 2 + int(z.stage) / 2)
	for i in extra:
		types.append(first if randf() < 0.6 else foes.pick_random())
	return {"pos": pos, "home": pos, "types": types, "elite": randf() < 0.12 + 0.02 * z.stage, "zone": zid, "alive": true,
		"state": "idle", "dir": Vector2.ZERO, "wait": randf() * 3.0, "respawn": 0.0, "boss": "", "tint": Color.WHITE}


## Quest bosses stand in the world while their quest is active and unfinished.
func _refresh_bosses() -> void:
	for id in WorldData.BOSSES:
		var b: Dictionary = WorldData.BOSSES[id]
		var existing := -1
		for i in mobs.size():
			if mobs[i].boss == id:
				existing = i
		var wanted: bool = int(Home.quests.get(b.quest, 0)) == 1 and not Home.flags.get("boss_" + id, false)
		if wanted and existing < 0:
			var pos := _tile_center(b.tile)
			var mob := {"pos": pos, "home": pos, "types": [b.type], "elite": true, "zone": b.zone, "alive": true, "state": "idle", "dir": Vector2.ZERO,
				"wait": 0.0, "respawn": 0.0, "boss": id, "tint": b.tint}
			mobs.append(mob)
		elif not wanted and existing >= 0:
			mobs.remove_at(existing)


func _mobs_step(delta: float) -> void:
	for mob in mobs:
		if not mob.alive:
			mob.respawn -= delta
			if mob.respawn <= 0.0 and hero.pos.distance_to(mob.home) > 150.0:
				mob.alive = true
				mob.pos = mob.home
				mob.state = "idle"
				var fresh := _make_mob(mob.zone, mob.home)
				mob.types = fresh.types
				mob.elite = fresh.elite
			continue
		var to_hero: Vector2 = hero.pos - mob.pos
		var dist := to_hero.length()
		var safe: bool = WorldData.ZONES[zone].safe
		var aggro := 60.0 if mob.boss == "" else 80.0
		if mob.state == "idle" and dist < aggro and not safe and active:
			mob.state = "chase"
			Sfx.play("alert")
		elif mob.state == "chase" and (dist > aggro * 2.0 or safe or mob.pos.distance_to(mob.home) > 190.0):
			mob.state = "idle"
		if mob.state == "chase":
			if mob.boss == "":
				var speed := 24.0
				var d0: Dictionary = GameData.ENEMIES[mob.types[0]]
				speed = clampf(float(d0.speed) * 1.1, 18.0, 34.0)
				mob.pos = _step_to(mob.pos, to_hero.normalized() * speed * delta, 4.0)
			if dist < (10.0 if mob.boss == "" else 18.0) and hero.invuln <= 0.0:
				_start_fight(mob)
				return
		else:
			mob.wait -= delta
			if mob.wait <= 0.0:
				mob.wait = randf_range(1.5, 4.0)
				mob.dir = Vector2.from_angle(randf() * TAU) if randf() < 0.6 and mob.boss == "" else Vector2.ZERO
			if mob.dir != Vector2.ZERO:
				var np := _step_to(mob.pos, mob.dir * 9.0 * delta, 4.0)
				if np.distance_to(mob.home) > 60.0 or np == mob.pos:
					mob.dir = Vector2.ZERO
				else:
					mob.pos = np


# ===========================================================================
# INTERACTING
# ===========================================================================

func _find_interaction() -> void:
	current_interact = {}
	var best := 22.0
	for id in WorldData.NPCS:
		var d: float = hero.pos.distance_to(_npc_pos(id))
		if d < best:
			best = d
			current_interact = {"kind": "npc", "id": id, "text": "Talk to %s" % WorldData.NPCS[id].name}
	for b in WorldData.BUILDINGS:
		var door := _tile_center(WorldData.building_door(b))
		var d: float = hero.pos.distance_to(door)
		if d < minf(best, 18.0):
			best = d
			current_interact = {"kind": "building", "loc": b.loc, "text": "Enter the %s" % b.name}
	var gate := _tile_center(Vector2i(36, 10))
	if hero.pos.distance_to(gate) < 22.0 and hero.pos.distance_to(gate) < best:
		best = hero.pos.distance_to(gate)
		current_interact = {"kind": "gate", "text": "Go down the Weeping Stair"}
	for poi in WorldData.POIS:
		var d: float = hero.pos.distance_to(_tile_center(poi.tile))
		if d < minf(best, 20.0):
			if poi.kind == "chest" and Home.flags.get("chest_" + poi.id, false):
				continue
			best = d
			current_interact = {"kind": "poi", "poi": poi, "text": {"fire": "Rest at " + str(poi.get("name", "the fire")), "chest": "Open the chest", "sign": "Read the sign"}[poi.kind]}
	prompt_label.text = ("E   " + current_interact.text) if not current_interact.is_empty() else ""


func _interact() -> void:
	if current_interact.is_empty():
		return
	match current_interact.kind:
		"npc":
			target = null
			Sfx.play("click")
			_open_dialog(WorldStory.talk(current_interact.id))
		"building":
			Sfx.play("door")
			_open_location(current_interact.loc)
		"gate":
			Sfx.play("door")
			_open_location("gate")
		"poi":
			_use_poi(current_interact.poi)


func _use_poi(poi: Dictionary) -> void:
	match poi.kind:
		"fire":
			Run.hp = Run.stats.max_hp
			Home.world_hp = 1.0
			Sfx.play("pickup")
			_toast("You rest. Your wounds close.", Color("6fe07f"))
			Home.save()
		"sign":
			_open_dialog(WorldStory._n("", poi.text, [WorldStory._c("Move on.")]))
		"chest":
			Home.flags["chest_" + poi.id] = true
			var st: int = WorldData.ZONES[poi.zone].stage + 1
			var lines := []
			var gold := randi_range(15, 30) + 10 * st
			Home.gold += gold
			lines.append("%d gold" % gold)
			for i in (2 if randf() < 0.5 else 1):
				var item := ItemFactory.roll_item(st, 1.5)
				lines.append(_give_item(item))
			Sfx.play("pickup")
			_toast("Chest: " + ", ".join(lines), Color("ffe27a"))
			Home.save()


## Put an item in your bags, or sell it if there is no room. Returns a short description.
func _give_item(item: Dictionary) -> String:
	var item_name := ItemFactory.display_name(item)
	if Home.stow(item):
		return "[color=#%s]%s[/color]" % [ItemFactory.rarity_color(item).to_html(false), item_name]
	var price := Home.sell_price(item)
	Home.gold += price
	return "%s (bags full: sold for %dg)" % [item_name, price]


func _open_location(loc: String) -> void:
	suspend()
	m.open_place(loc)


func _open_gear() -> void:
	if active:
		_open_location("stash")


func _toggle_journal() -> void:
	if talking or in_fight:
		return
	journal_panel.visible = not journal_panel.visible
	if journal_panel.visible:
		journal_text.text = _journal_text()
		Sfx.play("click")


func _journal_text() -> String:
	var t := "[b][color=#e0a43a]Journal[/color][/b]    Level %d\n\n" % Home.world_level()
	t += "[b]Quests[/b]\n"
	var any := false
	for id in WorldData.QUESTS:
		var st := int(Home.quests.get(id, 0))
		if st == 0:
			continue
		any = true
		var q: Dictionary = WorldData.QUESTS[id]
		var tag := "[color=#6fe07f]done[/color]" if st == 3 else ("[color=#6fe07f]ready to hand in[/color]" if st == 2 else "[color=#e0a43a]active[/color]")
		t += "[b]%s[/b] (%s)\n[color=#a8a090]%s[/color]\n" % [q.name, tag, q.summary]
	if not any:
		t += "[color=#8a8070]None yet. Find Elder Aldric by the Town Hall.[/color]\n"
	var names := {"synod": "The Synod of the Ninth Ember", "court": "The Ashen Court", "wardens": "The Gravewardens",
		"choir": "The Choir", "companies": "The Free Companies"}
	var feelings := {-3: "hate you", -2: "distrust you", -1: "are wary of you", 1: "think well of you", 2: "trust you", 3: "would follow you"}
	var lines := ""
	for f in names:
		var r := int(Home.rep.get(f, 0))
		if r != 0:
			lines += "%s %s.\n" % [names[f], feelings[r]]
	if lines != "":
		t += "\n[b]How people see you[/b]\n" + lines
	t += "\n[color=#8a8070]Controls: W A S D or arrows to walk, click to walk there, E to talk or enter, I for gear, J for this journal, M to mute. Foes that notice you will chase you. Touching them starts a fight.[/color]"
	return t


# ===========================================================================
# DIALOGUE
# ===========================================================================

func _open_dialog(node: Dictionary) -> void:
	if node.is_empty():
		return
	talking = true
	paused = false
	pause_panel.visible = false
	target = null
	hero.vel = Vector2.ZERO
	_node = node
	_open_age = 0.0
	# Throw the old buttons away at once. (queue_free alone leaves them in the box until the end of
	# the frame, which made the box too tall and sat it in the wrong place.)
	for c in dialog_choices.get_children():
		dialog_choices.remove_child(c)
		c.queue_free()
	dialog_panel.visible = false                       # stay hidden until it is laid out and placed
	dialog_who.text = Dream.warp_name(node.who)
	dialog_who.visible = node.who != ""
	dialog_text.text = Dream.warp(node.text, node.who)
	dialog_text.visible_characters = 0
	_reveal = 0.0
	_reveal_done = false
	dialog_choices.modulate.a = 0.0
	var choices: Array = node.choices
	if choices.is_empty():
		choices = [{"label": "Close", "next": null, "do": []}]
		_choice_rows = []
	else:
		_choice_rows = choices
	for i in choices.size():
		var ch: Dictionary = choices[i]
		var b := Button.new()
		var ok := true
		if ch.has("need_gold") and Home.gold < int(ch.need_gold):
			ok = false
		b.text = "%d.  %s%s" % [i + 1, ch.label, "" if ok else "   (not enough gold)"]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = not ok
		b.focus_mode = Control.FOCUS_NONE
		var idx := i
		b.pressed.connect(func(): _press_choice(idx))
		dialog_choices.add_child(b)
	var border := Dream.border_color()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.05, 0.09, 0.94)
	style.set_border_width_all(2)
	style.border_color = border
	style.set_content_margin_all(10)
	dialog_panel.add_theme_stylebox_override("panel", style)
	dialog_panel.size = Vector2(740, 0)
	_place_dialog.call_deferred()


## Sit the box at the bottom of the screen whatever its height, then show it.
func _place_dialog() -> void:
	if not talking:
		return
	dialog_panel.size = Vector2(740, 0)
	dialog_panel.position = Vector2(110, 530.0 - dialog_panel.size.y)
	dialog_panel.visible = true


## Words appear a little at a time. The deeper the dream, the slower they drag.
func _step_reveal(delta: float) -> void:
	if _reveal_done:
		return
	_reveal += delta * Dream.type_speed()
	var total := dialog_text.get_total_character_count()
	if _reveal >= total:
		_finish_reveal()
	else:
		dialog_text.visible_characters = int(_reveal)


func _finish_reveal() -> void:
	_reveal_done = true
	dialog_text.visible_characters = -1
	dialog_choices.modulate.a = 1.0


func _press_choice(i: int) -> void:
	if not _reveal_done or _open_age < 0.15:
		_finish_reveal()
		return
	if _choice_rows.is_empty():
		_close_dialog()
	else:
		_pick(i)


## Keys while someone is talking. The first press only finishes the line; the next one chooses.
func _dialog_key(keycode: int) -> void:
	if not _reveal_done:
		if keycode in [KEY_E, KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_1, KEY_2, KEY_3, KEY_4]:
			_finish_reveal()
		return
	if _open_age < 0.15:
		return
	var idx := -1
	match keycode:
		KEY_1: idx = 0
		KEY_2: idx = 1
		KEY_3: idx = 2
		KEY_4: idx = 3
		KEY_E, KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
			# With one way forward, any of these takes it. With several, you must choose with 1 to 4.
			idx = 0 if _choice_rows.size() <= 1 else -1
		KEY_ESCAPE:
			if _choice_rows.size() <= 1:
				idx = 0
	if idx >= 0:
		_press_choice(idx)


func _pick(i: int) -> void:
	if not talking or i >= _choice_rows.size():
		return
	var ch: Dictionary = _choice_rows[i]
	if ch.has("need_gold") and Home.gold < int(ch.need_gold):
		return
	Sfx.play("click")
	_choice_rows = []                                  # a second press cannot pick again while this one runs
	for action in ch.get("do", []):
		_do(action)
	var next = ch.get("next", null)
	if next is Dictionary:
		_open_dialog(next)
	elif talking:
		_close_dialog()


func _close_dialog() -> void:
	if not talking:
		return
	talking = false
	dialog_panel.visible = false
	_choice_rows = []
	Home.save()
	_update_hud(true)


## Run one dialogue action (see world_story.gd for the list).
func _do(action: Array) -> void:
	match action[0]:
		"flag":
			Home.flags[action[1]] = true
		"quest":
			_start_quest(action[1])
		"done":
			_finish_quest(action[1])
		"align":
			# Who you are becoming is background. Nothing is shown; it changes how people treat you.
			Home.align[action[1]] = int(Home.align.get(action[1], 0)) + int(action[2])
		"rep":
			Home.rep[action[1]] = clampi(int(Home.rep.get(action[1], 0)) + int(action[2]), -3, 3)
			var names := {"synod": "The Synod", "court": "The Ashen Court", "wardens": "The Gravewardens", "choir": "The Choir", "companies": "The Free Companies"}
			_toast("%s %s of you." % [names[action[1]], "think better" if action[2] > 0 else "think worse"], Color("c8a0e8"))
		"gold":
			Home.gold = maxi(0, Home.gold + int(action[1]))
		"item":
			_toast("Received: " + _give_item(ItemFactory.roll_item(1 + int(WorldData.ZONES[zone].stage), 1.0, int(action[1]))), Color("ffe27a"))
		"heal":
			Run.hp = Run.stats.max_hp
		"gate":
			_close_dialog()
			_open_location("gate")


# ===========================================================================
# QUESTS
# ===========================================================================

func _start_quest(id: String) -> void:
	if int(Home.quests.get(id, 0)) != 0:
		return
	Home.quests[id] = 1
	var prog := []
	for o in WorldData.QUESTS[id].obj:
		prog.append(0)
	Home.quest_prog[id] = prog
	Sfx.play("quest")
	_toast("New quest: " + WorldData.QUESTS[id].name, Color("ffe27a"))
	_check_quests()
	_refresh_bosses()


func _finish_quest(id: String) -> void:
	if int(Home.quests.get(id, 0)) >= 3:
		return
	Home.quests[id] = 3
	Dream.add(Dream.PER_QUEST)
	var q: Dictionary = WorldData.QUESTS[id]
	var r: Dictionary = q.reward
	var lines := []
	if r.get("gold", 0) > 0:
		Home.gold += int(r.gold)
		lines.append("%d gold" % r.gold)
	if r.get("item", -1) >= 0:
		var item := ItemFactory.roll_item(1 + int(WorldData.ZONES[zone].stage), 1.5, int(r.item))
		lines.append(_give_item(item))
	if r.get("xp", 0) > 0:
		if Home.gain_world_xp(int(r.xp)):
			_toast("LEVEL UP: you are level %d" % Home.world_level(), Color("6fe07f"))
			Sfx.play("levelup")
	Sfx.play("quest")
	_toast("Quest complete: %s. %s" % [q.name, ", ".join(lines)], Color("6fe07f"))
	Run.refresh()
	Home.save()


## Objectives that check themselves (depth) and moving a quest to "ready" when all objectives are met.
func _check_quests() -> void:
	for id in WorldData.QUESTS:
		if int(Home.quests.get(id, 0)) != 1:
			continue
		var q: Dictionary = WorldData.QUESTS[id]
		var prog: Array = Home.quest_prog.get(id, [])
		while prog.size() < q.obj.size():
			prog.append(0)
		var all := true
		for i in q.obj.size():
			var o: Dictionary = q.obj[i]
			if o.kind == "depth":
				prog[i] = 1 if Home.best_stage >= int(o.stage) else 0
			var need := int(o.get("n", 1))
			if int(prog[i]) < need:
				all = false
		Home.quest_prog[id] = prog
		if all:
			Home.quests[id] = 2
			Sfx.play("quest")
			_toast("Quest ready: return to %s" % WorldData.NPCS[q.giver].name, Color("6fe07f"))


func _quest_kill(zid: String, count: int) -> void:
	for id in WorldData.QUESTS:
		if int(Home.quests.get(id, 0)) != 1:
			continue
		var q: Dictionary = WorldData.QUESTS[id]
		var prog: Array = Home.quest_prog.get(id, [])
		while prog.size() < q.obj.size():
			prog.append(0)
		for i in q.obj.size():
			if q.obj[i].kind == "kill" and q.obj[i].zone == zid:
				prog[i] = mini(int(prog[i]) + count, int(q.obj[i].n))
		Home.quest_prog[id] = prog


# ===========================================================================
# FIGHTS
# ===========================================================================

func _start_fight(mob: Dictionary) -> void:
	if in_fight:
		return
	in_fight = true
	var z: Dictionary = WorldData.ZONES[mob.zone]
	var opts := {"pack": mob.types.duplicate(), "label": z.name if mob.boss == "" else WorldData.BOSSES[mob.boss].name,
		"floor": {"moor": "ash", "chapel": "ruin", "stair": "", "greywood": "grass", "fields": "grass"}.get(mob.zone, "")}
	var stage: int = z.stage
	if mob.elite and mob.boss == "":
		opts.elites = [mob.types[0]]
		opts.pack = mob.types.slice(1)
		stage += 1
	if mob.boss != "":
		var b: Dictionary = WorldData.BOSSES[mob.boss]
		opts.boss = {"type": b.type, "name": b.name, "tint": b.tint, "hp_mult": b.hp, "adds": b.adds}
		opts.pack = [b.adds, b.adds, b.adds]
		stage += 1
	suspend()
	Run.stage = stage
	Run.danger_index = 0
	Sfx.play("alert")
	m.start_field_battle(opts, func(won: bool, battle) -> void: _fight_done(won, battle, mob))


func _fight_done(won: bool, battle, mob: Dictionary) -> void:
	visible = true
	hud.visible = true
	set_process(true)
	active = true
	in_fight = false
	Run.stage = 0
	var hp_frac: float = clampf(Run.hp / Run.stats.max_hp, 0.0, 1.0)     # (remembered before level-ups and refreshes)
	var gold: int = battle.gold_earned
	var z: Dictionary = WorldData.ZONES[mob.zone]
	var drops: Array = Run.new_loot.duplicate()
	Run.new_loot.clear()
	# Bank the skill xp earned in the fight.
	for id in Run.grind_xp:
		if Home.add_xp(id, Run.grind_xp[id]):
			_toast("%s skill is now level %d" % [GameData.grind().skills[id].name, Home.skill_level(id)], Color("6fe07f"))
	Run.grind_xp = {}
	if not won:
		_defeated()
		return
	mob.alive = false
	mob.respawn = 100.0
	mob.state = "idle"
	var reward: int = gold + 2 * (mob.types.size() + 1) + 5 * int(z.stage)
	if mob.boss != "":
		reward *= 3
		Home.flags["boss_" + mob.boss] = true
		_refresh_bosses()
		_boss_cleanup(mob.boss)
	Home.gold += reward
	var lines := ["+%d gold" % reward]
	var xp_gain: int = battle.world_xp
	if mob.boss != "":
		xp_gain += 40
	if Home.gain_world_xp(xp_gain):
		_toast("LEVEL UP: you are level %d (more health and damage)" % Home.world_level(), Color("6fe07f"))
		Sfx.play("levelup")
		hp_frac = 1.0
	lines.append("+%d xp" % xp_gain)
	for item in drops:
		lines.append(_give_item(item))
	_toast("Victory: " + ", ".join(lines), Color("ffe27a"))
	# Quest progress.
	var kills := 0
	for t in battle.kills_by_type:
		kills += int(battle.kills_by_type[t])
	_quest_kill(mob.zone, kills)
	if mob.boss != "":
		var qid: String = WorldData.BOSSES[mob.boss].quest
		var q: Dictionary = WorldData.QUESTS[qid]
		var prog: Array = Home.quest_prog.get(qid, [])
		while prog.size() < q.obj.size():
			prog.append(0)
		for i in q.obj.size():
			if q.obj[i].kind == "boss" and q.obj[i].id == mob.boss:
				prog[i] = 1
		Home.quest_prog[qid] = prog
	_check_quests()
	Run.clear_run()
	Home.world_hp = maxf(0.05, hp_frac)
	Run.hp = Run.stats.max_hp * Home.world_hp
	hero.invuln = 1.5
	Home.save()
	Sfx.music(WorldData.ZONES[zone].music)


func _boss_cleanup(id: String) -> void:
	for i in range(mobs.size() - 1, -1, -1):
		if mobs[i].boss == id:
			mobs.remove_at(i)


## You fell in the world: wake in the square, a little poorer. The village remembers.
func _defeated() -> void:
	Home.deaths += 1
	Dream.add(Dream.PER_FALL)
	var lost := int(Home.gold * 0.15)
	Home.gold -= lost
	Home.world_hp = 1.0
	Run.clear_run()
	hero.pos = _tile_center(WorldData.PLAYER_START)
	hero.vel = Vector2.ZERO
	hero.invuln = 2.0
	zone = "town"
	for mob in mobs:
		if mob.state == "chase":
			mob.state = "idle"
	_update_cam(true)
	Sfx.music("town")
	Home.save()
	var line := WorldStory.blame_line()
	_open_dialog(WorldStory._n("", "Darkness. Then the smell of the well, and a hand dragging you by the collar. You wake in the square, %d gold lighter.\n\n\"%s\" says someone you do not see." % [lost, line],
		[WorldStory._c("Get up.")]))


## Remove the world (used when you wipe your character).
func teardown() -> void:
	hud.queue_free()
	queue_free()
