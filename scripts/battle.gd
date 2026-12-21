extends Node2D
## One auto-battle. The hero fights on their own; the player just watches.
##
## How it is put together:
##   * The arena is 320x180 "arena pixels". The Battle node is scaled 3x in
##     battle.tscn, so it fills the 960x540 screen and the pixels look chunky.
##   * Everything (hero, enemies, arrows, blood) is a plain Dictionary in an
##     Array. Every frame _process() moves things, then _draw() paints them.
##   * The child "Overlay" node is scaled back down to 1x so text stays sharp.
##     We draw the HUD and damage numbers on it in _draw_overlay().
##
## SCRIPTED MOMENTS (the grimdark part):
##   * Execution:  when the hero is much stronger than the fight (or one hit
##     kills with lots to spare) the enemy is beheaded: slow motion, the head
##     flies off, blood fountains from the neck and the body drops.
##   * Stagger:    when the hero is outmatched, a heavy hit knocks them back,
##     makes them reel and sprays blood.
##   * Defeat:     at 0 HP the hero collapses, the dead close in, the screen
##     goes red then black.
## All of these are placeholders. Real animation frames come later
## (see ART_WISHLIST.md).

## Emitted once the fight is over. main.gd listens for this.
signal finished(won: bool)

const ARENA := Vector2(320, 180)
const HERO_HOME := Vector2(60, 100)
const BLOOD := [Color("8a0f0f"), Color("b01818"), Color("5a0808"), Color("c42020")]

## Matchup thresholds. Above OVERPOWERED kills often become executions,
## below OUTMATCHED hits often stagger the hero. GUESSES: tune by feel.
## Enemy sprites are drawn this much bigger so they stand next to the 24px hero.
const ENEMY_SCALE := 1.6
## Foes that have no head to cut off.
const NECKLESS := ["bat", "crow", "rat", "spider", "wraith", "banshee", "imp", "wolf"]

const OVERPOWERED := 1.6
const OUTMATCHED := 0.7

var kind := "battle"          # "battle", "elite", "guardian", "boss", or "field" (a fight out in the overworld)
var opts := {}                # for "field" fights: {"pack": [enemy ids], "boss": {...}, "label": "..."} (see world.gd)
var field := false
var kills_by_type := {}       # enemy id -> how many fell this fight (the overworld reads this for quests)
var world_xp := 0             # xp earned in a "field" fight
var queue: Array = []         # enemies still waiting to spawn
var enemies: Array = []
var shots: Array = []         # hero arrows and bolts
var enemy_shots: Array = []
var particles: Array = []     # sparks, blood drops, bone dust
var decals: Array = []        # blood on the floor (stays for the whole fight)
var corpses: Array = []       # headless bodies
var heads: Array = []         # flying (then resting) heads
var effects: Array = []       # rings, sword slashes, loot beams, lightning
var texts: Array = []         # floating damage numbers

var hero := {}
var stats := {}
var matchup := 1.0
var game_speed := 1.0
var paused := false
var spawn_timer := 0.0
var gold_earned := 0
var drops := 0
var shake := 0.0
var shake_clock := 0.0
var slowmo := 0.0             # seconds of slow motion left
var slowmo_cooldown := 0.0

# --- class features (see "CLASS FEATURES" below and data/classes.json) ---
var cfx := {}                 # the class numbers that apply this fight: signature + Dream Gift
var allies: Array = []        # the Strider's hound(s), the Bonewarden's risen
var patches: Array = []       # the Bloomseer's flower patches
var kills_fight := 0
var layon_used := false       # Oathsworn: Lay on Hands works once per fight
var pulse_cd := 0.0           # Oathsworn at high seep: holy pulse timer
var forge_heat := 0.0         # Reaver at high seep: extra damage from kills
var boon_dmg := 0.0           # Hexblade at high seep: the patron's boon for this fight
var boon_speed := 0.0
var boon_steal := 0.0
var stagger_cooldown := 0.0
var red_flash := 0.0
var defeat_time := -1.0       # >= 0 while the defeat scene plays
var win_time := -1.0          # >= 0 while we linger after winning
var banner_text := ""
var banner_color := Color.WHITE
var banner_life := 0.0
var over := false

var floor_texture: Texture2D
var vignette: Texture2D
@onready var overlay: Node2D = $Overlay


## Called by main.gd right after the battle is added to the scene.
func start(battle_kind: String, options := {}) -> void:
	kind = battle_kind
	opts = options
	field = kind == "field"
	Run.refresh()
	stats = Run.stats
	var st := Run.stage

	# Build the list of enemies for this fight: bigger packs the deeper you go.
	var count := 8 + 5 * st
	if kind == "elite":
		count = 10 + 2 * st
	elif kind == "guardian":
		count = 10 + 2 * st
	elif kind == "boss":
		count = 30
	if field:
		count = 0
		for t in opts.get("pack", []):
			queue.append({"type": t})
		for t in opts.get("elites", []):
			queue.append({"type": t, "elite": true})
		if opts.has("boss"):
			var b: Dictionary = opts.boss
			queue.push_front({"type": b.get("type", "boss"), "elite": true, "boss": true, "world_boss": true, "name": b.get("name", "Warden"),
				"tint": b.get("tint", Color.WHITE), "hp_mult": b.get("hp_mult", 0.35), "adds": b.get("adds", "skeleton")})
	for i in count:
		queue.append({"type": _pick_type(st)})
	if kind == "elite":
		for i in 2 + st / 4:
			queue.append({"type": ["brute", "skeleton", "cultist"].pick_random(), "elite": true})
	if kind == "guardian":
		queue.push_front({"type": "boss", "elite": true, "boss": true, "guardian": true})
	if kind == "boss":
		queue.push_front({"type": "boss", "elite": true, "boss": true})

	hero = {"pos": HERO_HOME, "cooldown": 0.0, "swing": 0.3, "facing": 1.0, "orbit": 0.0,
		"nova": 0.0, "riposte": 0.0, "invuln": 0.0, "stun": 0.0, "tilt": 0.0, "knock": Vector2.ZERO, "anim": 0.0, "moving": false, "vel": Vector2.ZERO, "backing": false, "slow": 0.0}
	_class_start()
	matchup = _calc_matchup()
	if matchup >= OVERPOWERED:
		_banner("They are no match for you", Color("e0a43a"))
	elif matchup <= OUTMATCHED:
		_banner("You are outmatched", Color("ff4a3a"))
	floor_texture = _make_floor()
	vignette = _make_vignette()
	overlay.draw.connect(_draw_overlay)
	Sfx.music("battle" if field else "crypt")


## Which kind of foe the next one in the pack is. New kinds join as you go deeper.
func _pick_type(st: int) -> String:
	var weights := GameData.enemy_pool(st)
	var total := 0.0
	for w in weights.values():
		total += w
	var r := randf() * total
	for t in weights:
		r -= weights[t]
		if r <= 0.0:
			return t
	return "skeleton"


## Foes also toughen up a little with every hero level, so loot and levels never run away with the game.
func _level_hp() -> float:
	return 1.0 + 0.03 * (Run.level - 1)

func _level_dmg() -> float:
	return 1.0 + 0.012 * (Run.level - 1)


## How strong the hero is compared to this fight. 1.0 = even.
## Offense = how fast we kill a normal skeleton, defense = how many skeleton
## hits we can take. GUESS: rough formula, tune it once the game is fun.
func _calc_matchup() -> float:
	var st := Run.stage
	var offense: float = stats.dps / (10.0 * GameData.stage_hp(st) * _level_hp())
	var defense: float = stats.toughness / (5.0 * GameData.stage_dmg(st) * _level_dmg())
	var power := sqrt(offense * defense) / 3.6
	match kind:
		"elite": power /= 1.4
		"guardian": power /= 1.8
		"boss": power /= 2.2
	return power


func matchup_label() -> String:
	if matchup >= OVERPOWERED:
		return "Overpowered"
	if matchup <= OUTMATCHED:
		return "Outmatched"
	return "Even fight"


# ===========================================================================
# MAIN LOOP
# ===========================================================================

func _unhandled_input(event: InputEvent) -> void:
	# Keys 1 to 4 set the battle speed (1x, 2x, 4x, 8x). Space or P pauses. Clicking cycles speed.
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1: game_speed = 1.0
			KEY_2: game_speed = 2.0
			KEY_3: game_speed = 4.0
			KEY_4: game_speed = 8.0
			KEY_SPACE, KEY_P: paused = not paused
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		game_speed = 1.0 if game_speed >= 8.0 else game_speed * 2.0


func _process(delta: float) -> void:
	if over:
		return
	delta = minf(delta, 0.05)   # one slow frame must not make everything lurch forward
	if paused:
		overlay.queue_redraw()
		return
	var dt_total := delta * game_speed
	if slowmo > 0.0:
		slowmo -= delta
		dt_total *= 0.25
	slowmo_cooldown -= delta
	red_flash = max(0.0, red_flash - delta)
	banner_life -= delta
	shake = max(0.0, shake - delta)
	# Screen shake: nudge the whole battle a little.
	shake_clock += delta
	var shake_amp := minf(1.0, shake * 5.0) * 3.0
	position = (Vector2(sin(shake_clock * 83.0), cos(shake_clock * 67.0)) * shake_amp).round() if shake > 0.0 else Vector2.ZERO
	# At high speeds one frame covers a lot of game time. Split it into small
	# steps (at most 0.05s each) so movement and hits stay accurate.
	var steps := maxi(1, ceili(dt_total / 0.05))
	for i in steps:
		_simulate(dt_total / steps, delta / steps)
		if over:
			break
	queue_redraw()
	overlay.queue_redraw()


## One small step of the battle. "dt" is game time, "real_dt" is real time.
func _simulate(dt: float, real_dt: float) -> void:
	stagger_cooldown -= dt
	hero.anim += dt
	if defeat_time >= 0.0:
		_defeat_step(dt, real_dt)
	else:
		_spawn_step(dt)
		_hero_step(dt)
		_shots_step(dt)
		_skills_step(dt)
		_class_step(dt)
		_enemies_step(dt)
		_deaths_step()
		_check_win(real_dt)
	_effects_step(dt)


func _check_win(delta: float) -> void:
	if queue.is_empty() and enemies.is_empty():
		if win_time < 0.0:
			win_time = 0.0
			_banner("Victory", Color("6fe07f"))
		win_time += delta
		if win_time > 1.2:   # linger a moment so you can admire the mess
			over = true
			finished.emit(true)


# ===========================================================================
# SPAWNING
# ===========================================================================

func _spawn_step(dt: float) -> void:
	spawn_timer -= dt
	if queue.is_empty() or spawn_timer > 0.0 or enemies.size() >= 14 + Run.stage / 2:
		return
	spawn_timer = max(0.35, 0.8 - 0.03 * Run.stage)
	_spawn_enemy()
	if Run.stage >= 4 and not queue.is_empty():
		_spawn_enemy()


func _spawn_enemy() -> void:
	var o: Dictionary = queue.pop_front()
	var d: Dictionary = GameData.ENEMIES[o.type]
	var is_boss: bool = o.get("boss", false)
	if not o.has("elite") and Run.stage >= 2 and not field and randf() < 0.03 + 0.008 * Run.stage:   # now and then a champion turns up in a plain fight
		o.elite = true
	# Enemies walk in from the right, top or bottom edge.
	var pos := Vector2(ARENA.x + 8, randf() * ARENA.y)
	match randi() % 3:
		1: pos = Vector2(randf() * ARENA.x, -8)
		2: pos = Vector2(randf() * ARENA.x, ARENA.y + 8)
	if is_boss:
		pos = Vector2(ARENA.x - 30, ARENA.y / 2)
	_make_enemy(o, pos)
	for i in int(d.get("group", 1)) - 1:     # some foes come in packs (rats, wolves)
		_make_enemy({"type": o.type}, pos + Vector2(randf_range(-9, 9), randf_range(-9, 9)))


func _make_enemy(o: Dictionary, pos: Vector2) -> Dictionary:
	var d: Dictionary = GameData.ENEMIES[o.type]
	var st := Run.stage
	var is_boss: bool = o.get("boss", false)
	var champion: bool = o.get("elite", false) and not is_boss
	var danger: Dictionary = Home.danger(Run.danger_index)
	var hp: float = d.hp * GameData.stage_hp(st) * _level_hp() * (3.0 if champion else 1.0) * (0.4 if o.get("guardian", false) else 1.0) * danger.enemy_hp * Run.seep_enemy_hp()
	hp *= o.get("hp_mult", 1.0)
	var e := {
		"type": o.type, "pos": pos, "hp": hp, "max_hp": hp,
		"radius": d.radius * ENEMY_SCALE * (1.3 if champion else 1.0),
		"elite": o.get("elite", false), "boss": is_boss, "guardian": o.get("guardian", false),
		"dmg_mult": GameData.stage_dmg(st) * _level_dmg() * (1.3 if champion else 1.0) * danger.enemy_dmg,
		"burn": 0.0, "chill": 0.0, "poison": 0.0, "curse": 0.0, "flash": 0.0, "cooldown": randf(), "orbit_cd": 0.0,
		"phase": randf() * 6.0, "atk_t": 0.0, "summon": 5.0, "entered": false, "last_hit": 0.0,
		"fear": 0.0, "sneaked": false, "vel": Vector2.ZERO, "face": -1.0, "mutated": Run.seep_mode() == "high",
		"dash": 0.0, "dash_cd": randf_range(1.0, 3.5), "dash_dir": Vector2.ZERO, "wind": 0.0, "blink_cd": randf_range(2.0, 4.0),
		"special_cd": randf_range(2.0, 5.0), "fuse": -1.0, "strafe": 1.0 if randf() < 0.5 else -1.0,
		"name": o.get("name", d.get("name", "")), "tint": o.get("tint", d.get("tint", Color.WHITE)), "adds": o.get("adds", "skeleton"),
		"world_boss": o.get("world_boss", false),
	}
	enemies.append(e)
	if is_boss:
		Sfx.play("boom")
	return e


# ===========================================================================
# HERO
# ===========================================================================

func _hero_step(dt: float) -> void:
	var h := hero
	if stats.regen > 0.0:
		_heal(stats.regen * dt)
	h.invuln -= dt
	h.slow = maxf(0.0, h.slow - dt)
	h.riposte = max(0.0, h.riposte - dt)
	h.swing = lerp(float(h.swing), 0.3, min(1.0, dt * 10.0))
	h.pos += h.knock * dt
	h.knock = h.knock.lerp(Vector2.ZERO, min(1.0, dt * 6.0))
	if h.stun > 0.0:            # staggered: cannot move or attack
		h.stun -= dt
		return
	h.tilt = lerp(float(h.tilt), 0.0, min(1.0, dt * 6.0))

	# Simple AI: walk to the closest enemy until it is in range.
	# Ranged heroes (bow, staff) KITE: when anything gets close they run to open ground and keep shooting.
	var target := _nearest(h.pos)
	var dist := INF
	var move: Vector2 = HERO_HOME - h.pos
	var ranged: bool = not (stats.weapon_type in GameData.MELEE)
	if not target.is_empty():
		dist = h.pos.distance_to(target.pos)
		if absf(target.pos.x - h.pos.x) > 3.0:      # do not flip back and forth when level with the target
			h.facing = 1.0 if target.pos.x >= h.pos.x else -1.0
		move = Vector2.ZERO
		if ranged:
			var danger_gap := _closest_gap(h.pos)
			var flee_at := maxf(46.0, stats.range * 0.55)
			if h.backing and danger_gap > flee_at * 1.5:
				h.backing = false
			elif not h.backing and danger_gap < flee_at:
				h.backing = true
			if h.backing:
				move = _kite_dir()
			elif dist > stats.range * 0.9:
				move = target.pos - h.pos
		elif dist > stats.range + target.radius - 2.0:
			move = target.pos - h.pos
	else:
		h.backing = false
	var speed: float = stats.move_speed * (0.55 if h.slow > 0.0 else 1.0) * (1.12 if h.backing else 1.0)   # (webbed: slowed. Running for your life: a little quicker)
	var want: Vector2 = move.normalized() * speed if move.length() > 2.0 else Vector2.ZERO
	h.vel = h.vel.lerp(want, min(1.0, dt * 14.0))   # ease into and out of a walk instead of snapping
	h.moving = h.vel.length() > stats.move_speed * 0.15
	h.pos += h.vel * dt
	h.pos = h.pos.clamp(Vector2(10, 28), Vector2(ARENA.x - 10, ARENA.y - 4))

	h.cooldown -= dt
	if not target.is_empty() and h.cooldown <= 0.0 and dist <= stats.range + target.radius + 3.0:
		h.cooldown = stats.cooldown / ((1.3 if _raging() else 1.0) * (1.0 + boon_speed))
		h.swing = -1.3
		_attack(target)


## Distance from a point to the closest enemy body (so ranged heroes know when to run).
func _closest_gap(pos: Vector2) -> float:
	var best := INF
	for e in enemies:
		if e.hp > 0.0:
			best = minf(best, pos.distance_to(e.pos) - e.radius)
	return best


## Where a ranged hero should run: tries 16 directions and picks the one that ends farthest from
## every foe, away from the walls (so the hero circles around the arena instead of getting cornered).
func _kite_dir() -> Vector2:
	var best := Vector2.ZERO
	var best_score := -INF
	var step: float = stats.move_speed * 0.7
	var heading: Vector2 = hero.vel.normalized() if hero.vel.length() > 3.0 else Vector2.ZERO
	for i in 16:
		var d := Vector2.from_angle(i * TAU / 16.0)
		var p: Vector2 = hero.pos + d * step
		var score := 0.0
		var nearest := INF
		for e in enemies:
			if e.hp <= 0.0:
				continue
			var gap: float = p.distance_to(e.pos + e.vel * 0.4) - e.radius
			nearest = minf(nearest, gap)
			if gap < 40.0:
				score -= (40.0 - gap) * 0.6
		score += minf(nearest, 70.0)
		var wall := minf(minf(p.x - 10.0, ARENA.x - 10.0 - p.x), minf(p.y - 28.0, ARENA.y - 4.0 - p.y))
		if wall < 24.0:
			score -= (24.0 - wall) * 2.2
		if wall < 0.0:
			score -= 60.0
		score += d.dot(heading) * 5.0
		if score > best_score:
			best_score = score
			best = d
	return best


func _attack(target: Dictionary) -> void:
	var type: String = stats.weapon_type
	Sfx.play("swing" if type in GameData.MELEE else ("magic" if type == "staff" else "shoot"))
	if type in GameData.MELEE:
		var is_axe := type == "axe"
		effects.append({"kind": "slash", "pos": hero.pos + Vector2(hero.facing * 8, -10),
			"facing": hero.facing, "life": 0.12, "big": is_axe})
		# Hit the closest enemies in reach. The axe hits everything in reach.
		var in_reach := enemies.filter(func(e): return e.pos.distance_to(hero.pos) < stats.range + e.radius + 2.0)
		in_reach.sort_custom(func(a, b): return a.pos.distance_squared_to(hero.pos) < b.pos.distance_squared_to(hero.pos))
		var hits := 0
		for e in in_reach:
			if not is_axe and hits >= stats.targets:
				break
			_strike(e)
			hits += 1
	else:
		var is_staff := type == "staff"
		var aim: float = (target.pos - hero.pos).angle()
		for i in stats.targets:
			var angle: float = aim + (i - (stats.targets - 1) / 2.0) * 0.18
			shots.append({"pos": hero.pos, "vel": Vector2.from_angle(angle) * (115.0 if is_staff else 155.0),
				"life": 1.2, "angle": angle, "staff": is_staff, "hit": []})
			# Ashwright at high seep: spells mutate into an odd extra copy with a random effect.
			if cfx.get("spell_mutate", 0.0) > 0.0 and randf() < cfx.spell_mutate:
				var odd: String = ["burn", "chill", "poison"].pick_random()
				var odd_angle: float = angle + randf_range(-0.4, 0.4)
				shots.append({"pos": hero.pos, "vel": Vector2.from_angle(odd_angle) * 110.0, "life": 1.2,
					"angle": odd_angle, "staff": is_staff, "hit": [], "mut": odd})


## One hero hit on one enemy, with crits, burning, chilling and lifesteal.
func _strike(e: Dictionary, mult := 1.0) -> void:
	var dmg: float = stats.attack * stats.mult * mult * (1.0 + stats.dmg_pct) * randf_range(0.92, 1.08)
	if stats.shatter > 0.0 and e.chill > 0.0:       # Rimebite: chilled foes take more
		dmg *= 1.0 + stats.shatter
	if stats.execute > 0.0 and e.hp < e.max_hp * 0.3:   # Headsman: finish the wounded
		dmg *= 1.0 + stats.execute
	if stats.opener > 0.0 and e.hp >= e.max_hp * 0.9:   # Shadow: the first blow
		dmg *= 1.0 + stats.opener
	if stats.bane > 0.0 and e.elite:                    # Holy: smite champions and bosses
		dmg *= 1.0 + stats.bane
	if stats.berserk > 0.0:                             # Beast: rage as HP drops
		dmg *= 1.0 + stats.berserk * (1.0 - clamp(Run.hp / stats.max_hp, 0.0, 1.0))
	dmg *= 1.0 + boon_dmg + forge_heat                      # Hexblade boon, Reaver forge heat
	var force_crit := false
	if cfx.get("sneak", 0.0) > 0.0 and not e.sneaked:       # Cutthroat: Sneak Attack on the first hit
		e.sneaked = true
		dmg *= cfx.sneak
		_float_text(e.pos + Vector2(0, -20), "SNEAK", Color("c890ff"))
		if cfx.get("sneak_gap", 0.0) > 0.0:                 # high seep: step through the gap, a shadow strikes too
			hero.pos = (e.pos + Vector2(-hero.facing * (e.radius + 6.0), 0)).clamp(Vector2(10, 28), Vector2(ARENA.x - 10, ARENA.y - 4))
			effects.append({"kind": "ring", "pos": hero.pos, "radius": 12.0, "life": 0.25, "duration": 0.25, "color": Color("8a6ac0")})
			_hurt(e, dmg * 0.5, Color("8a6ac0"))
	if hero.riposte > 0.0:                                   # Sellsword: Riposte
		force_crit = true
		hero.riposte = 0.0
		_float_text(e.pos + Vector2(0, -20), "RIPOSTE", Color("ffe060"))
	var color := Color.WHITE
	if force_crit or randf() < stats.crit:
		dmg *= 1.0 + stats.crit_dmg
		color = Color("ffe060")
		if stats.crit_heal > 0.0:
			_heal(stats.crit_heal)
		if stats.powers.has("crit_burst"):
			_burst(e.pos, dmg * 0.4)
	_hurt(e, dmg, color)
	Run.train("blade" if stats.weapon_type in GameData.MELEE else "volley", 1.0)
	if stats.burn > 0:
		e.burn = 2.5
	if stats.burn > 0:
		Run.train("fire", 0.5)
	if stats.chill > 0:
		e.chill = 2.0
		Run.train("frost", 0.5)
	if stats.poison > 0:
		e.poison = 3.5
		Run.train("poison", 0.5)
	if stats.hex > 0.0:
		e.curse = 4.0
		Run.train("curse", 0.5)
	if stats.arc > 0.0 and randf() < stats.arc:         # Lightning: arc to a nearby foe
		var other := _nearest(e.pos, e)
		if not other.is_empty() and e.pos.distance_to(other.pos) < 55.0:
			Run.train("lightning", 1.5)
			effects.append({"kind": "line", "pos": e.pos, "to": other.pos, "life": 0.12, "color": Color("ffe14a")})
			_hurt(other, dmg * 0.5, Color("ffe14a"))
	if stats.lifesteal + boon_steal > 0.0:
		_heal(dmg * (stats.lifesteal + boon_steal))
		Run.train("blood", 0.3)
	if stats.opener > 0.0 and e.hp >= e.max_hp * 0.9:
		Run.train("shadow", 1.0)
	if stats.bane > 0.0 and e.elite:
		Run.train("holy", 1.5)
	if stats.berserk > 0.0 and Run.hp < stats.max_hp * 0.7:
		Run.train("beast", 1.0)
	if stats.hit_burst > 0.0:                       # Cinder Heart and friends
		_burst(e.pos, dmg * stats.hit_burst)
	_spray(e.pos + Vector2(0, -e.radius), 3, 30.0, e.pos.y)


func _hurt(e: Dictionary, dmg: float, color := Color.WHITE) -> void:
	if e.curse > 0.0:
		dmg *= 1.0 + stats.hex
	var armor: float = GameData.ENEMIES[e.type].get("armor", 0.0)
	if armor > 0.0:                      # armoured foes shrug off part of every hit
		dmg *= 1.0 - armor
		if dmg > 0.0 and randf() < 0.3:
			_sparks(e.pos + Vector2(0, -8), Color("e8e4d0"), 2, 40.0)
			Sfx.play("crit", 1.6, -8.0)
	e.hp -= dmg
	e.flash = 0.08
	e.last_hit = dmg
	Sfx.play("crit" if color == Color("ffe060") else "hit")
	_float_text(e.pos + Vector2(0, -e.radius * 2 - 4), str(roundi(dmg)), color)


func _heal(amount: float) -> void:
	Run.hp = min(stats.max_hp, Run.hp + amount)


## A fiery explosion that hurts everything nearby.
func _burst(pos: Vector2, dmg: float) -> void:
	effects.append({"kind": "ring", "pos": pos, "radius": 22.0, "life": 0.25, "duration": 0.25, "color": Color("ff8a3a")})
	_sparks(pos, Color("ff8a3a"), 10, 60.0)
	for e in enemies:
		if e.pos.distance_to(pos) < 24.0:
			_hurt(e, dmg, Color("ff9a5a"))


func _hit_hero(dmg: float, source := {}) -> void:
	if hero.invuln > 0.0 or defeat_time >= 0.0:
		return
	if randf() < stats.dodge:                       # dodge chance from swift skills
		hero.invuln = 0.15
		Run.train("swift", 3.0)
		_float_text(hero.pos + Vector2(0, -28), "DODGE", Color("c890ff"))
		return
	hero.invuln = 0.25
	dmg *= 1.0 - stats.armor / (stats.armor + 45.0)
	Run.hp -= dmg
	Sfx.play("hurt")
	if cfx.get("riposte", 0.0) > 0.0:
		hero.riposte = cfx.riposte                  # Sellsword: the next blow is a riposte
	if cfx.get("layon", 0.0) > 0.0 and not layon_used and Run.hp > 0.0 and Run.hp < stats.max_hp * 0.3:
		layon_used = true                           # Oathsworn: Lay on Hands
		_heal(stats.max_hp * cfx.layon)
		_float_text(hero.pos + Vector2(0, -44), "LAY ON HANDS", Color("ffe27a"), 10)
		effects.append({"kind": "ring", "pos": hero.pos, "radius": 20.0, "life": 0.4, "duration": 0.4, "color": Color("ffe27a")})
	Run.train("ward", dmg * 0.4)
	shake = max(shake, 0.1)
	_spray(hero.pos + Vector2(0, -12), 6, 50.0, hero.pos.y)
	_float_text(hero.pos + Vector2(0, -28), "-%d" % roundi(dmg), Color("ff5a4a"))
	if stats.thorns > 0.0 and not source.is_empty():
		_hurt(source, 6.0 * stats.thorns * (1.0 + 0.25 * Run.stage), Color("b0ffb0"))
	if Run.hp <= 0.0:
		_begin_defeat()
		return
	# SCRIPTED MOMENT: stagger when a hit is heavy or the fight is lopsided.
	var heavy: bool = dmg >= stats.max_hp * 0.12
	if stagger_cooldown <= 0.0 and not _raging() and (heavy or (matchup <= OUTMATCHED and randf() < 0.35)):
		_stagger(source)


func _stagger(source: Dictionary) -> void:
	stagger_cooldown = 3.5
	hero.stun = 0.6
	hero.tilt = -0.6
	var away := Vector2(-hero.facing, 0)
	if not source.is_empty():
		away = (hero.pos - source.pos).normalized()
	hero.knock = away * 110.0
	slowmo = 0.3
	red_flash = 0.35
	shake = 0.25
	_spray(hero.pos + Vector2(0, -12), 22, 90.0, hero.pos.y, away)
	_float_text(hero.pos + Vector2(0, -36), "STAGGERED", Color("ff3030"), 12)


# ===========================================================================
# PROJECTILES AND SKILLS
# ===========================================================================

func _shots_step(dt: float) -> void:
	for s in shots:
		s.pos += s.vel * dt
		s.life -= dt
		if not Rect2(Vector2.ZERO, ARENA).has_point(s.pos):
			s.life = 0.0
		for e in enemies:
			if s.life <= 0.0 or e.hp <= 0.0 or s.hit.has(e):
				continue
			if e.pos.distance_to(s.pos) < e.radius + 3.0:
				s.hit.append(e)
				_strike(e)
				if s.has("mut"):
					match s.mut:
						"burn": e.burn = 2.5
						"chill": e.chill = 2.0
						_: e.poison = 3.0
				if s.staff:    # staff bolts splash
					effects.append({"kind": "ring", "pos": s.pos, "radius": 16.0, "life": 0.2, "duration": 0.2, "color": Color("b080ff")})
					for other in enemies:
						if not is_same(other, e) and other.pos.distance_to(s.pos) < 18.0:
							_hurt(other, stats.attack * stats.mult * 0.5 * (1.0 + stats.dmg_pct), Color("c0a0ff"))
				if stats.powers.has("chain"):
					_chain_lightning(e, s)
				if not stats.powers.has("pierce"):
					s.life = 0.0
	shots = shots.filter(func(s): return s.life > 0.0)

	for s in enemy_shots:
		s.pos += s.vel * dt
		s.life -= dt
		if s.pos.distance_to(hero.pos + Vector2(0, -8)) < 7.0:
			s.life = 0.0
			if s.get("web", false):
				hero.slow = 2.5
				_float_text(hero.pos + Vector2(0, -34), "WEBBED", Color("c8c8d8"), 9)
			_hit_hero(s.damage)
	enemy_shots = enemy_shots.filter(func(s): return s.life > 0.0)


func _chain_lightning(from: Dictionary, shot: Dictionary) -> void:
	for i in 2:
		var next := _nearest(from.pos, from)
		if next.is_empty() or from.pos.distance_to(next.pos) > 50.0 or shot.hit.has(next):
			return
		effects.append({"kind": "line", "pos": from.pos, "to": next.pos, "life": 0.12, "color": Color("9fd0ff")})
		_hurt(next, stats.attack * stats.mult * 0.5 * (1.0 + stats.dmg_pct), Color("9fd0ff"))
		shot.hit.append(next)
		from = next


func _skills_step(dt: float) -> void:
	# Warding Blades: blades orbit the hero and cut whatever they touch.
	if stats.orbit_blades > 0:
		hero.orbit += dt * 3.2
		var radius := 24.0 if stats.orbit_heal > 0.0 else 19.0
		for i in stats.orbit_blades:
			var blade: Vector2 = hero.pos + Vector2(0, -8) + Vector2.from_angle(hero.orbit + i * TAU / stats.orbit_blades) * radius
			for e in enemies:
				if e.orbit_cd <= 0.0 and e.pos.distance_to(blade) < e.radius + 4.0:
					e.orbit_cd = 0.45
					_hurt(e, stats.attack * (0.9 if stats.orbit_heal > 0.0 else 0.6) * (1.0 + stats.dmg_pct), Color("9fd0ff"))
					if stats.orbit_heal > 0.0:
						_heal(stats.orbit_heal)
	# Winter's Grasp: a frost nova every 4 seconds.
	if stats.nova > 0.0:
		hero.nova += dt
		if hero.nova >= 4.0:
			hero.nova = 0.0
			effects.append({"kind": "ring", "pos": hero.pos, "radius": 50.0, "life": 0.5, "duration": 0.5, "color": Color("8fd8ff")})
			for e in enemies:
				if e.pos.distance_to(hero.pos) < 50.0:
					_hurt(e, stats.attack * 1.5 * stats.nova * (1.0 + stats.dmg_pct), Color("8fd8ff"))
					e.chill = 3.0


# ===========================================================================
# ENEMIES
# ===========================================================================

func _enemies_step(dt: float) -> void:
	for e in enemies.duplicate():
		if e.hp <= 0.0:
			continue
		var d: Dictionary = GameData.ENEMIES[e.type]
		var ai: String = d.get("ai", "")
		e.orbit_cd -= dt
		e.atk_t = max(0.0, e.atk_t - dt)
		e.flash -= dt
		e.phase += dt * 6.0
		e.cooldown -= dt
		var speed: float = d.speed
		if e.chill > 0.0:
			e.chill -= dt
			speed *= max(0.3, 1.0 - 0.2 * max(1, stats.chill))

		var to_hero: Vector2 = hero.pos - e.pos
		var dist := to_hero.length()
		var dir := to_hero.normalized()
		if e.fear > 0.0:                      # frightened by a spectral hound: run away
			e.fear -= dt
			dir = -dir
		if ai == "flutter":   # bats and crows flutter
			dir += Vector2(cos(e.phase), sin(e.phase * 1.3)) * 0.5
		var shoot_range: float = d.get("shoot_range", 0.0)
		var keep_away: float = 0.0
		match ai:
			"archer", "web":
				keep_away = shoot_range
			"summoner":
				keep_away = 85.0
			"wail":
				keep_away = 55.0
		if shoot_range > 0.0 and e.entered and ai != "":
			pass
		if (shoot_range > 0.0 or keep_away > 0.0) and e.entered and e.fear <= 0.0:      # (until they walk into the arena they just advance, so none can hide outside it)
			var ref := maxf(shoot_range, keep_away)
			if dist < ref * 0.55:
				dir = -dir          # too close, back off
				if ai == "archer" and _closest_wall(e.pos) < 20.0:   # cornered archers sidestep instead of freezing
					dir = dir.rotated(0.9 * e.strafe)
			elif dist < ref * 0.9:
				dir = dir.rotated(PI / 2.0 * e.strafe) * 0.5 if ai == "archer" else Vector2.ZERO
		# Special behaviours, one per kind of foe.
		match ai:
			"charger":        # ghouls and wolves wind up, then lunge
				if e.dash > 0.0:
					e.dash -= dt
					dir = e.dash_dir
					speed *= 4.2
				elif e.wind > 0.0:
					e.wind -= dt
					dir = Vector2.ZERO
					e.flash = 0.03
					if e.wind <= 0.0:
						e.dash = 0.4
						e.dash_dir = to_hero.normalized()
				else:
					e.dash_cd -= dt
					if e.dash_cd <= 0.0 and dist < 85.0 and dist > 22.0 and e.entered:
						e.dash_cd = randf_range(2.8, 4.5)
						e.wind = 0.35
			"blink":          # wraiths vanish and reappear next to you
				e.blink_cd -= dt
				if e.blink_cd <= 0.0 and e.entered:
					e.blink_cd = randf_range(3.5, 5.5)
					_sparks(e.pos + Vector2(0, -6), Color("c8dcf0"), 8, 30.0)
					var ang := randf() * TAU
					e.pos = (hero.pos + Vector2.from_angle(ang) * 26.0).clamp(Vector2(10, 18), Vector2(ARENA.x - 10, ARENA.y - 6))
					_sparks(e.pos + Vector2(0, -6), Color("c8dcf0"), 8, 30.0)
					e.cooldown = maxf(e.cooldown, 0.35)
			"bomber":         # imps run in and blow up
				speed *= 1.0 + (0.5 if dist < 50.0 else 0.0)
				if e.fuse >= 0.0:
					e.fuse -= dt
					dir = Vector2.ZERO
					e.flash = 0.03 if int(e.fuse * 20.0) % 2 == 0 else 0.0
					if e.fuse <= 0.0:
						_imp_blast(e)
						continue
				elif dist < e.radius + 14.0:
					e.fuse = 0.45
			"summoner":
				e.special_cd -= dt
				if e.special_cd <= 0.0 and e.entered and _count_minions() < 8:
					e.special_cd = randf_range(6.0, 8.0)
					e.atk_t = 0.3
					for i in 2:
						var m := _make_enemy({"type": "skeleton", "hp_mult": 0.8}, e.pos + Vector2(randf_range(-10, 10), randf_range(-8, 8)))
						m.entered = e.entered
						m.minion = true
					_sparks(e.pos + Vector2(0, -6), Color("b060d0"), 12, 35.0)
					Sfx.play("magic", 0.8)
			"wail":
				e.special_cd -= dt
				if e.special_cd <= 0.0 and dist < 60.0 and e.entered:
					e.special_cd = randf_range(5.0, 7.0)
					e.atk_t = 0.3
					effects.append({"kind": "ring", "pos": e.pos, "radius": 60.0, "life": 0.5, "duration": 0.5, "color": Color("c8dcf0")})
					Sfx.play("wail")
					if dist < 52.0:
						_hit_hero(d.damage * e.dmg_mult * 0.6, e)
						if hero.stun <= 0.0 and defeat_time < 0.0:
							hero.stun = 0.5
							_float_text(hero.pos + Vector2(0, -34), "TERRIFIED", Color("c8dcf0"), 9)
							if defeat_time >= 0.0:
								return
		if e.boss:
			_boss_ai(e, dt, to_hero)
		var want: Vector2 = dir * speed if (dist > e.radius + 4.0 or dir != Vector2.ZERO) else Vector2.ZERO
		e.vel = e.vel.lerp(want, min(1.0, dt * (10.0 if e.dash <= 0.0 else 40.0)))   # smooth turns: no twitching when they change their mind
		e.pos += e.vel * dt
		if absf(e.pos.x - hero.pos.x) > 4.0:
			e.face = -1.0 if e.pos.x > hero.pos.x else 1.0
		# Once inside the arena, stay inside it.
		if Rect2(8, 10, ARENA.x - 16, ARENA.y - 14).has_point(e.pos):
			e.entered = true
		if e.entered:
			e.pos = e.pos.clamp(Vector2(8, 10), Vector2(ARENA.x - 8, ARENA.y - 4))

		if e.poison > 0.0:
			e.poison -= dt
			e.hp -= (2.0 + stats.attack * 0.3) * stats.poison * dt
			if randf() < 0.1:
				_sparks(e.pos + Vector2(0, -4), Color("8ae04a"), 1, 12.0)
		if e.curse > 0.0:
			e.curse -= dt
		if e.burn > 0.0:
			e.burn -= dt
			e.hp -= (3.0 + 3.0 * stats.burn) * (1.0 + 0.2 * Run.stage) * dt
			if randf() < 0.15:
				_sparks(e.pos + Vector2(0, -4), Color("ff7a2a"), 1, 15.0)

		if shoot_range > 0.0:
			if e.cooldown <= 0.0 and dist < shoot_range + 20.0:
				e.cooldown = d.get("shot_cd", 2.0) * randf_range(0.9, 1.15)
				e.atk_t = 0.2
				var aim := to_hero.normalized()
				var shot_speed: float = d.get("shot_speed", 70.0)
				var shot := {"pos": e.pos + Vector2(0, -6), "vel": aim * shot_speed, "life": 3.0, "damage": d.damage * e.dmg_mult}
				if ai == "web":
					shot.web = true
					shot.damage *= 0.5
				enemy_shots.append(shot)
				Sfx.play("bolt" if ai != "archer" else "shoot", 0.8)
		elif d.damage > 0.0 and ai != "bomber" and ai != "wail" and dist < e.radius + 6.0 and e.cooldown <= 0.0:
			e.cooldown = 0.9
			e.atk_t = 0.2
			_hit_hero(d.damage * e.dmg_mult, e)
			if defeat_time >= 0.0:
				return

	_separate_bodies(dt)


## A world boss (or the Hollow Knight) keeps calling help.
func _boss_ai(e: Dictionary, dt: float, to_hero: Vector2) -> void:
	e.summon -= dt
	if e.summon <= 0.0 and (enemies.size() + queue.size() < 7 or not e.world_boss):
		e.summon = 6.0
		var adds: String = e.adds if e.world_boss else "skeleton"
		queue.push_front({"type": adds})
		queue.push_front({"type": adds})
	# Every so often the boss slams the ground: a ring that hurts if you are close.
	e.special_cd -= dt
	if e.special_cd <= 0.0:
		e.special_cd = 7.0
		e.atk_t = 0.35
		effects.append({"kind": "ring", "pos": e.pos, "radius": 46.0, "life": 0.45, "duration": 0.45, "color": Color("ff5a3a")})
		Sfx.play("boom")
		shake = maxf(shake, 0.15)
		if to_hero.length() < 46.0:
			_hit_hero(GameData.ENEMIES[e.type].damage * e.dmg_mult * (0.6 if e.world_boss else 0.9), e)


func _imp_blast(e: Dictionary) -> void:
	e.hp = 0.0
	e.suicide = true
	effects.append({"kind": "ring", "pos": e.pos, "radius": 28.0, "life": 0.3, "duration": 0.3, "color": Color("ff8a3a")})
	_sparks(e.pos + Vector2(0, -4), Color("ff8a3a"), 16, 70.0)
	Sfx.play("boom", 1.4)
	if e.pos.distance_to(hero.pos) < 28.0:
		_hit_hero(GameData.ENEMIES[e.type].damage * e.dmg_mult, e)
	for o in enemies:           # the blast hurts other foes a little too
		if o.hp > 0.0 and not is_same(o, e) and o.pos.distance_to(e.pos) < 22.0:
			o.hp -= 6.0 * e.dmg_mult


func _count_minions() -> int:
	var n := 0
	for e in enemies:
		if e.get("minion", false) and e.hp > 0.0:
			n += 1
	return n


func _closest_wall(pos: Vector2) -> float:
	return minf(minf(pos.x - 8.0, ARENA.x - 8.0 - pos.x), minf(pos.y - 10.0, ARENA.y - 4.0 - pos.y))


## Nobody walks through anybody: foes are pushed apart, and out of the hero. (Wraiths drift through others.)
func _separate_bodies(dt: float) -> void:
	for i in enemies.size():
		for j in range(i + 1, enemies.size()):
			var a: Dictionary = enemies[i]
			var b: Dictionary = enemies[j]
			var gap: Vector2 = b.pos - a.pos
			var min_gap: float = a.radius + b.radius - 2.0
			var l := gap.length()
			if l < 0.01:
				gap = Vector2.from_angle(randf() * TAU)
				l = 0.01
			if l < min_gap:
				var push := gap / l * (min_gap - l) / 2.0 * minf(1.0, dt * 20.0)
				a.pos -= push
				b.pos += push
	# The hero is solid too: foes are shoved back out of the hero's body, and the hero gives a little.
	for e in enemies:
		var gap: Vector2 = e.pos - hero.pos
		var min_gap: float = e.radius * 0.8 + 4.0
		var l := gap.length()
		if l < 0.01:
			gap = Vector2.RIGHT
			l = 0.01
		if l < min_gap and e.dash <= 0.0 and GameData.ENEMIES[e.type].get("ai", "") != "bomber":
			var push := gap / l * (min_gap - l)
			e.pos += push * 0.75
			hero.pos -= push * 0.25
	hero.pos = hero.pos.clamp(Vector2(10, 28), Vector2(ARENA.x - 10, ARENA.y - 4))
	for e in enemies:
		if e.entered:
			e.pos = e.pos.clamp(Vector2(8, 10), Vector2(ARENA.x - 8, ARENA.y - 4))


func _deaths_step() -> void:
	# Explosions from kills can kill more enemies, so keep going until none are left.
	var dead := enemies.filter(func(e): return e.hp <= 0.0 and not e.has("dead"))
	while not dead.is_empty():
		for e in dead:
			e.dead = true
			_kill(e)
		dead = enemies.filter(func(e): return e.hp <= 0.0 and not e.has("dead"))
	enemies = enemies.filter(func(e): return e.hp > 0.0)


func _kill(e: Dictionary) -> void:
	Run.kills += 1
	kills_by_type[e.type] = kills_by_type.get(e.type, 0) + 1
	Sfx.play("kill", 1.0 if not e.boss else 0.6)
	if field:
		world_xp += GameData.ENEMIES[e.type].xp * (3 if e.elite else 1)
	elif Run.add_xp(GameData.ENEMIES[e.type].xp):
		_float_text(hero.pos + Vector2(0, -40), "LEVEL UP", Color("6fe07f"), 12)
		Sfx.play("levelup")
	gold_earned += 1 + (4 if e.elite else 0)
	if e.get("suicide", false):
		return
	# Grindable skills: every tag you are building trains a little on each kill.
	for tag in GameData.tags():
		var points := Run.tag_points(tag)
		if points > 0:
			Run.train(tag, float(min(points, 10)))
	Run.train("scavenging", 1.0 + (4.0 if e.elite else 0.0))
	if stats.kill_heal > 0.0:
		_heal(stats.kill_heal)
	if stats.contagion > 0.0 and e.poison > 0.0:     # poison jumps to nearby foes
		for o in enemies:
			if not is_same(o, e) and o.hp > 0.0 and o.pos.distance_to(e.pos) < 45.0:
				o.poison = 3.5
	if stats.spread > 0.0 and e.burn > 0.0:          # Wildfire: burning foes explode
		_burst(e.pos, stats.attack * (1.0 + stats.dmg_pct) * 3.0 * stats.spread)
	_class_on_kill(e)
	if randf() < stats.kill_heal_chance:
		_heal(4.0)
		_float_text(hero.pos + Vector2(0, -30), "+4", Color("6fe07f"))

	# SCRIPTED MOMENT: execution if we massively overkilled it, if we are
	# overpowered (half the time), or always for the boss.
	var overkill: bool = e.last_hit >= e.max_hp * 1.5
	if e.boss or overkill or (matchup >= OVERPOWERED and randf() < 0.5):
		_execute(e)
	else:
		_death_variant(e)

	# Loot drops.
	var count := 0
	if e.boss:
		count = 2 if e.world_boss else (3 if e.guardian else 4)
	elif e.elite:
		count = 1
	elif randf() < 0.3:
		count = 1
	for i in count:
		var luck := (2.5 if e.boss else (1.5 if e.elite else 0.0)) + Run.loot_luck()
		var item := ItemFactory.roll_item(Run.item_stage(), luck, (2 if e.world_boss else 3) if e.boss and i == 0 else -1)
		Run.train("scavenging", 6.0)
		Run.new_loot.append(item)
		drops += 1
		effects.append({"kind": "beam", "pos": e.pos + Vector2(randf_range(-6, 6), 0), "life": 0.9, "color": ItemFactory.rarity_color(item)})


## Each enemy kind dies its own way. All placeholder, built from particles and a fading corpse.
func _death_variant(e: Dictionary) -> void:
	var kind: String = _sprite(e.type)
	var scale := ENEMY_SCALE
	var from_hero: Vector2 = (e.pos - hero.pos).normalized()
	var corpse := {"texture": PixelArt.enemy(kind), "pos": e.pos, "scale": scale, "flip": e.pos.x > hero.pos.x,
		"neck": 0.0, "fountain": 0.0, "angle": 0.0, "fall_dir": signf(from_hero.x + 0.01), "fade": 5.0}
	match kind:
		"skeleton":     # falls apart into bones
			_spray(e.pos + Vector2(0, -6), 9, 70.0, e.pos.y, from_hero, [Color("d8d2bc"), Color("9c9680"), Color("e8e4d0")])
			corpse.fade = 1.5
			corpse.angle = 0.0
		"bat":          # drops and spins
			_spray(e.pos + Vector2(0, -6), 7, 40.0, e.pos.y)
			corpse.fade = 1.2
			corpse.fall_dir = 2.0
		"cultist":      # collapses in a puff of dark magic
			_sparks(e.pos + Vector2(0, -8), Color("7058a0"), 14, 55.0)
			_spray(e.pos + Vector2(0, -6), 6, 40.0, e.pos.y)
			corpse.fade = 2.0
		"wraith", "banshee":    # fades into mist
			_sparks(e.pos + Vector2(0, -8), Color("c8dcf0"), 16, 35.0)
			corpse.fade = 0.01
		"spider", "rat":
			_spray(e.pos + Vector2(0, -4), 6, 45.0, e.pos.y, from_hero, [Color("5a8a3a"), Color("3a5a2a")])
			corpse.fade = 1.5
		"knight":
			_sparks(e.pos + Vector2(0, -8), Color("b4bcc6"), 14, 50.0)
			_spray(e.pos + Vector2(0, -8), 8, 60.0, e.pos.y, from_hero)
			shake = max(shake, 0.1)
			corpse.fade = 6.0
		"brute":        # topples like a felled tree
			_spray(e.pos + Vector2(0, -8), 12, 60.0, e.pos.y, from_hero)
			shake = max(shake, 0.12)
			corpse.fade = 6.0
		_:
			_sparks(e.pos + Vector2(0, -5), Color("d8d2bc"), 8, 50.0)
	corpses.append(corpse)
	if corpses.size() > 40:
		corpses.pop_front()


## Behead an enemy: head flies, neck fountains, body drops.
func _execute(e: Dictionary) -> void:
	var sprite_kind := _sprite(e.type)
	var scale: float = ENEMY_SCALE * (2.0 if e.boss else 1.0)
	var away: Vector2 = (e.pos - hero.pos).normalized()
	if e.type in NECKLESS:
		# Bats, rats, spirits and spiders have no neck to speak of. They just burst.
		_spray(e.pos + Vector2(0, -6), 30, 90.0, e.pos.y)
		_float_text(e.pos + Vector2(0, -14), "SPLAT", Color("c42020"), 10)
	else:
		var head_rows := 5
		var sprite_h: float = PixelArt.ENEMY_ROWS[sprite_kind].size()
		var neck_height: float = (sprite_h - head_rows) * scale
		heads.append({"texture": PixelArt.enemy_head(sprite_kind, head_rows), "pos": e.pos, "height": neck_height + 2.0,
			"up_speed": randf_range(70, 110), "vel": away * randf_range(30, 60) + Vector2(0, randf_range(-10, 10)),
			"angle": 0.0, "spin": randf_range(8, 14) * sign(away.x + 0.01), "scale": scale, "bounced": false})
		corpses.append({"texture": PixelArt.enemy_body(sprite_kind, head_rows), "pos": e.pos, "scale": scale,
			"flip": e.pos.x > hero.pos.x, "neck": neck_height, "fountain": 0.8 if e.boss else 0.55, "angle": 0.0,
			"fall_dir": sign(away.x + 0.01)})
		_spray(e.pos + Vector2(0, -neck_height), 18, 80.0, e.pos.y, away)
		_float_text(e.pos + Vector2(0, -neck_height - 10), ["BEHEADED", "EXECUTED", "CLEAVED"].pick_random(), Color("c42020"), 10)
	shake = max(shake, 0.15)
	# Slow motion, but not every single kill or it gets tiring.
	if slowmo_cooldown <= 0.0 or e.boss:
		slowmo = 1.0 if e.boss else 0.35
		slowmo_cooldown = 1.5
	if e.boss:
		_banner("%s is slain" % (e.name if e.world_boss else ("The Guardian" if e.guardian else "The Hollow Knight")), Color("ff9a30"))
	# Keep memory in check on long fights.
	if heads.size() > 30:
		heads.pop_front()
	if corpses.size() > 30:
		corpses.pop_front()


# ===========================================================================
# DEFEAT SCENE
# ===========================================================================

func _begin_defeat() -> void:
	Run.hp = 0.0
	defeat_time = 0.0
	hero.stun = 999.0
	slowmo = 0.0
	red_flash = 0.6
	shake = 0.4
	_spray(hero.pos + Vector2(0, -12), 30, 100.0, hero.pos.y)
	_banner("You have fallen", Color("ff3030"))


func _defeat_step(dt: float, real_delta: float) -> void:
	defeat_time += real_delta
	# The hero topples over...
	hero.tilt = lerp(float(hero.tilt), -PI / 2.0 * hero.facing, min(1.0, real_delta * 3.0))
	# ...and the dead close in and keep hacking.
	for e in enemies:
		var to_hero: Vector2 = hero.pos - e.pos
		if to_hero.length() > e.radius + 8.0:
			e.pos += to_hero.normalized() * GameData.ENEMIES[e.type].speed * dt
		e.phase += dt * 6.0
	if fmod(defeat_time, 0.3) < real_delta:
		_spray(hero.pos + Vector2(randf_range(-6, 6), -4), 8, 60.0, hero.pos.y)
		shake = 0.08
	if defeat_time > 3.0:
		over = true
		finished.emit(false)


# ===========================================================================
# PARTICLES AND EFFECTS
# ===========================================================================

## Blood! Drops fly out, fall, and leave a stain where they land.
## ground_y is the floor line they land on. "bias" pushes the spray one way.
func _spray(pos: Vector2, count: int, speed: float, ground_y: float, bias := Vector2.ZERO, colors := BLOOD) -> void:
	for i in count:
		var vel := Vector2.from_angle(randf() * TAU) * randf() * speed + bias * speed * 0.6 + Vector2(0, -speed * 0.5)
		particles.append({"pos": pos, "vel": vel, "life": 1.5, "color": colors.pick_random(),
			"gravity": 260.0, "ground": ground_y + randf_range(-3, 3), "size": 1.0 + float(randi() % 2)})


## Sparks / bone dust: no gravity, no stain.
func _sparks(pos: Vector2, color: Color, count: int, speed: float) -> void:
	for i in count:
		particles.append({"pos": pos, "vel": Vector2.from_angle(randf() * TAU) * randf() * speed,
			"life": randf_range(0.4, 0.7), "color": color, "gravity": 0.0, "ground": INF, "size": 1.0})


func _effects_step(dt: float) -> void:
	for p in particles:
		p.life -= dt
		p.vel.y += p.gravity * dt
		p.pos += p.vel * dt
		if p.pos.y >= p.ground and p.vel.y > 0.0:
			p.life = 0.0
			decals.append({"pos": p.pos, "size": Vector2(randf_range(1, 3), 1 + randi() % 2), "color": p.color.darkened(0.25)})
	particles = particles.filter(func(p): return p.life > 0.0)
	if decals.size() > 600:
		decals = decals.slice(decals.size() - 600)

	for h in heads:
		if h.height > 0.0 or h.up_speed > 0.0:
			h.up_speed -= 240.0 * dt
			h.height += h.up_speed * dt
			h.pos += h.vel * dt
			h.angle += h.spin * dt
			if randf() < 0.5:   # drip while flying
				particles.append({"pos": h.pos + Vector2(0, -h.height), "vel": Vector2.ZERO, "life": 1.0,
					"color": BLOOD[0], "gravity": 260.0, "ground": h.pos.y, "size": 1.0})
			if h.height <= 0.0:
				h.height = 0.0
				if h.bounced:
					h.up_speed = 0.0
					h.vel = Vector2.ZERO
				else:
					h.bounced = true
					h.up_speed = 40.0
					h.vel *= 0.4
					h.spin *= 0.4

	for c in corpses:
		if c.fountain > 0.0:      # neck fountain, then the body drops
			c.fountain -= dt
			for i in 2:
				particles.append({"pos": c.pos + Vector2(randf_range(-1, 1), -c.neck), "vel": Vector2(randf_range(-25, 25), randf_range(-90, -50)),
					"life": 1.5, "color": BLOOD.pick_random(), "gravity": 260.0, "ground": c.pos.y + randf_range(-4, 4), "size": 1.0})
		else:
			c.angle = move_toward(c.angle, PI / 2.0 * c.fall_dir, dt * 8.0)   # (corpses are only pictures: nothing can bump into them)
		if c.has("fade"):
			c.fade -= dt
	corpses = corpses.filter(func(c): return not c.has("fade") or c.fade > 0.0)

	for fx in effects:
		fx.life -= dt
	effects = effects.filter(func(fx): return fx.life > 0.0)
	for t in texts:
		t.life -= dt
		t.pos.y -= 14.0 * dt
	texts = texts.filter(func(t): return t.life > 0.0)


func _float_text(pos: Vector2, text: String, color: Color, size := 8) -> void:
	texts.append({"pos": pos, "text": text, "color": color, "life": 0.7 if size <= 8 else 1.1, "size": size})


func _banner(text: String, color: Color) -> void:
	banner_text = text
	banner_color = color
	banner_life = 2.0


## Closest living enemy to a point (skipping "exclude"). {} if none.
func _nearest(pos: Vector2, exclude := {}) -> Dictionary:
	var best := {}
	var best_d := INF
	for e in enemies:
		if is_same(e, exclude) or e.hp <= 0.0:
			continue
		var d := pos.distance_to(e.pos)
		if d < best_d:
			best_d = d
			best = e
	return best


# ===========================================================================
# DRAWING (world, in arena pixels)
# ===========================================================================

func _draw() -> void:
	draw_texture(floor_texture, Vector2.ZERO)
	for d in decals:
		draw_rect(Rect2(d.pos, d.size), d.color)

	# Draw things lower on screen last so they overlap correctly ("y-sort").
	for pt in patches:
		_draw_patch(pt)
	var drawables := []
	for c in corpses:
		drawables.append([c.pos.y - 1000.0, _draw_corpse.bind(c)])   # bodies are always drawn under the living
	for h in heads:
		drawables.append([h.pos.y - (1000 if h.height <= 0.0 else 0), _draw_head.bind(h)])
	for e in enemies:
		drawables.append([e.pos.y, _draw_enemy.bind(e)])
	for a in allies:
		drawables.append([a.pos.y, _draw_ally.bind(a)])
	drawables.append([hero.pos.y, _draw_hero])
	drawables.sort_custom(func(a, b): return a[0] < b[0])
	for d in drawables:
		d[1].call()

	_draw_orbit_blades()
	for s in shots:
		draw_set_transform(s.pos + Vector2(0, -8), s.angle)
		if s.staff:
			var odd_colors := {"burn": Color("ff8a3a"), "chill": Color("8fd8ff"), "poison": Color("8ae04a")}
			draw_rect(Rect2(-3, -3, 6, 6), odd_colors.get(s.get("mut", ""), Color("b080ff")))
			draw_rect(Rect2(-1, -1, 2, 2), Color.WHITE)
		else:
			draw_rect(Rect2(-5, -0.5, 8, 1), Color("8a6a3a"))
			draw_rect(Rect2(3, -1, 3, 2), Color("dfe3ea"))
	draw_set_transform(Vector2.ZERO)
	for s in enemy_shots:
		draw_rect(Rect2(s.pos - Vector2(2, 2), Vector2(4, 4)), Color("ff4a6a"))
		draw_rect(Rect2(s.pos - Vector2(1, 1), Vector2(2, 2)), Color.WHITE)
	for p in particles:
		var c: Color = p.color
		c.a = min(1.0, p.life * 3.0)
		draw_rect(Rect2(p.pos, Vector2(p.size, p.size)), c)
	_draw_effects()
	# Darkness around the hero.
	draw_texture_rect(vignette, Rect2(hero.pos - Vector2(400, 400), Vector2(800, 800)), false)


func _draw_hero() -> void:
	draw_rect(Rect2(hero.pos + Vector2(-6, 0), Vector2(12, 2)), Color(0, 0, 0, 0.4))
	if hero.invuln > 0.0 and int(hero.invuln * 40.0) % 2 == 1 and defeat_time < 0.0:
		return   # blink when hit
	# Animation: breathe when idle, bounce and sway when walking, lunge forward on an attack.
	var t: float = hero.anim
	var bob := sin(t * 14.0) * 1.0 if hero.moving else sin(t * 3.0) * 0.5
	var sway := 0.0     # (rotating chunky pixels makes them shimmer, so no sway)
	var lunge: float = clamp(-hero.swing, 0.0, 1.3) * 2.5 * hero.facing
	var tint := Color(1.0, 0.55, 0.55) if hero.invuln > 0.15 else Color.WHITE   # red flash when hurt
	PixelArt.draw_hero(self, _snap(hero.pos + Vector2(lunge, bob)), 1.0, hero.facing, hero.swing, hero.tilt * hero.facing + sway, tint)


## Snap to the screen's pixel grid (3 screen pixels per arena pixel) so slow movement glides instead of stepping.
func _snap(v: Vector2) -> Vector2:
	return (v * 3.0).round() / 3.0


func _sprite(type: String) -> String:
	if type == "boss":
		return "brute"
	return String(GameData.ENEMIES[type].get("sprite", type))


func _draw_enemy(e: Dictionary) -> void:
	var sprite_kind := _sprite(e.type)
	var scale: float = ENEMY_SCALE * (2.0 if e.boss else 1.0)
	var tex := PixelArt.enemy(sprite_kind, e.flash > 0.0)
	var size := tex.get_size()
	# Animation per kind: bats flap, brutes lumber, everything bobs as it walks.
	var d_ai: String = GameData.ENEMIES[e.type].get("ai", "")
	var bob := sin(e.phase) * 2.0 - 4.0 if d_ai == "flutter" else absf(sin(e.phase * 0.5)) * -1.2
	if d_ai == "blink" or d_ai == "wail":         # ghosts float and shimmer
		bob = sin(e.phase * 0.6) * 2.0 - 3.0
	var sway := 0.0
	var away: Vector2 = (e.pos - hero.pos).normalized()
	var recoil: Vector2 = away * 1.6 * clampf(e.flash / 0.08, 0.0, 1.0)          # knocked back when hit
	var lunge: Vector2 = -away * 3.0 * clamp(e.atk_t / 0.2, 0.0, 1.0)             # leaps at you when attacking
	draw_rect(Rect2(e.pos + Vector2(-e.radius, 1), Vector2(e.radius * 2, 2)), Color(0, 0, 0, 0.4))
	if e.elite:   # glowing aura around champions and the boss
		draw_circle(e.pos + Vector2(0, -e.radius), e.radius * 1.5, Color(1, 0.25, 0.25, 0.22) if e.boss else Color(0.88, 0.64, 0.23, 0.25))
	var tint: Color = e.tint
	if d_ai == "blink" or d_ai == "wail":
		tint.a = 0.75
	if e.wind > 0.0:          # a charger winding up for its lunge glows red
		tint = Color(1.0, 0.45, 0.4)
	elif e.fuse >= 0.0:
		tint = Color(1.0, 0.8, 0.4)
	if e.burn > 0.0:
		tint = Color(1, 0.7, 0.5)
	elif e.chill > 0.0:
		tint = Color(0.6, 0.85, 1)
	elif e.poison > 0.0:
		tint = Color(0.6, 1, 0.55)
	elif e.curse > 0.0:
		tint = Color(0.9, 0.6, 1)
	elif e.mutated:            # high seep: the dream has warped this one
		tint = Color(1.0, 0.72, 1.0)
	var flip: float = e.face
	draw_set_transform(_snap(e.pos + recoil + lunge + Vector2(0, bob)), sway, Vector2(scale * flip, scale))
	draw_texture(tex, Vector2(-size.x / 2.0, -size.y + 1), tint)
	draw_set_transform(Vector2.ZERO)
	if e.hp < e.max_hp or e.elite:
		var w := 30.0 if e.boss else 14.0
		var y: float = e.pos.y - size.y * scale - 4
		draw_rect(Rect2(e.pos.x - w / 2, y, w, 2), Color.BLACK)
		draw_rect(Rect2(e.pos.x - w / 2, y, w * max(0.0, e.hp) / e.max_hp, 2), Color("e0a43a") if e.elite else Color("c0392b"))



func _draw_corpse(c: Dictionary) -> void:
	var tex: Texture2D = c.texture
	var size := tex.get_size()
	draw_set_transform(c.pos, c.angle, Vector2(c.scale * (-1.0 if c.flip else 1.0), c.scale))
	var alpha: float = min(1.0, c.fade) if c.has("fade") else 1.0
	draw_texture(tex, Vector2(-size.x / 2.0, -size.y + 1), Color(0.75, 0.7, 0.7, alpha))
	draw_set_transform(Vector2.ZERO)


func _draw_head(h: Dictionary) -> void:
	var tex: Texture2D = h.texture
	var size := tex.get_size()
	draw_set_transform(h.pos + Vector2(0, -h.height - size.y * h.scale / 2.0), h.angle, Vector2(h.scale, h.scale))
	draw_texture(tex, -size / 2.0)
	draw_set_transform(Vector2.ZERO)


func _draw_orbit_blades() -> void:
	if stats.orbit_blades <= 0:
		return
	var reaver: bool = stats.orbit_heal > 0.0
	var radius := 24.0 if reaver else 19.0
	for i in stats.orbit_blades:
		var p: Vector2 = hero.pos + Vector2(0, -8) + Vector2.from_angle(hero.orbit + i * TAU / stats.orbit_blades) * radius
		draw_rect(Rect2(p - Vector2(2, 2), Vector2(5, 5)), Color("e05a6a") if reaver else Color("9fd0ff"))
		draw_rect(Rect2(p - Vector2(1, 1), Vector2(2, 2)), Color.WHITE)


func _draw_effects() -> void:
	for fx in effects:
		match fx.kind:
			"ring":
				var k: float = 1.0 - fx.life / fx.duration
				var c: Color = fx.color
				c.a = 1.0 - k
				draw_arc(fx.pos, fx.radius * k + 0.5, 0, TAU, 24, c, 1.5)
			"slash":
				var start := -1.0 if fx.facing > 0 else PI - 1.0
				draw_arc(fx.pos - Vector2(fx.facing * 8, 0), 16.0 if fx.big else 12.0, start, start + 2.0, 10, Color(1, 1, 1, fx.life * 8.0), 1.5)
			"beam":
				var c: Color = fx.color
				c.a = min(1.0, fx.life * 2.0)
				var h: float = 30.0 * (1.0 - fx.life)
				draw_rect(Rect2(fx.pos.x - 1, fx.pos.y - h, 3, h + 4), c)
				draw_rect(Rect2(fx.pos.x - 3, fx.pos.y, 7, 2), c)
			"line":
				draw_line(fx.pos + Vector2(0, -6), fx.to + Vector2(0, -6), fx.color, 1.5)


# ===========================================================================
# DRAWING (overlay, in real screen pixels so text is sharp)
# ===========================================================================

func _draw_overlay() -> void:
	var font := ThemeDB.fallback_font
	var o := overlay
	# Floating combat text.
	for t in texts:
		var c: Color = t.color
		c.a = min(1.0, t.life * 3.0)
		o.draw_string_outline(font, t.pos * 3.0 + Vector2(-40, 0), t.text, HORIZONTAL_ALIGNMENT_CENTER, 80, t.size * 2, 4, Color(0, 0, 0, c.a))
		o.draw_string(font, t.pos * 3.0 + Vector2(-40, 0), t.text, HORIZONTAL_ALIGNMENT_CENTER, 80, t.size * 2, c)

	# Red flash when badly hurt, fading to black on defeat.
	if red_flash > 0.0:
		o.draw_rect(Rect2(0, 0, 960, 540), Color(0.6, 0, 0, red_flash * 0.6))
	if defeat_time >= 0.0:
		o.draw_rect(Rect2(0, 0, 960, 540), Color(0.25, 0, 0, min(0.5, defeat_time * 0.3)))
		o.draw_rect(Rect2(0, 0, 960, 540), Color(0, 0, 0, clamp((defeat_time - 1.6) / 1.4, 0.0, 1.0)))

	for e in enemies:
		if e.world_boss:
			var at: Vector2 = e.pos * 3.0 + Vector2(-100, -e.radius * 7.0 - 34)
			o.draw_string_outline(font, at, e.name, HORIZONTAL_ALIGNMENT_CENTER, 200, 14, 5, Color.BLACK)
			o.draw_string(font, at, e.name, HORIZONTAL_ALIGNMENT_CENTER, 200, 14, Color("ff9a30"))
	# HP and XP bars.
	var hp_frac: float = clamp(Run.hp / stats.max_hp, 0.0, 1.0)
	o.draw_rect(Rect2(16, 16, 244, 20), Color.BLACK)
	o.draw_rect(Rect2(18, 18, 240 * hp_frac, 16), Color("8f1d1d"))
	o.draw_rect(Rect2(18, 18, 240 * hp_frac, 6), Color("c0392b"))
	o.draw_string(font, Vector2(24, 32), "%d / %d" % [ceili(max(Run.hp, 0.0)), roundi(stats.max_hp)], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("e8dcc8"))
	if not field:
		o.draw_rect(Rect2(16, 40, 244, 10), Color.BLACK)
		o.draw_rect(Rect2(18, 42, 240.0 * Run.xp / Run.xp_to_next, 6), Color("2f9d4c"))
	# Seep: the dream seeping into the crypt. The class Dream Gift changes below 33 and above 67.
	o.draw_rect(Rect2(16, 54, 244, 8), Color.BLACK)
	o.draw_rect(Rect2(18, 56, 240.0 * Run.seep / 100.0, 4), Color("a05ad0") if Run.seep_mode() != "high" else Color("e04ab0"))
	o.draw_string(font, Vector2(268, 62), "SEEP %d (%s)" % [roundi(Run.seep), Run.seep_mode()], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("c8a0e8"))
	var level_text := "LV %d" % Run.level if not field else "LV %d" % Home.world_level()
	if Run.pending_level_ups > 0:
		level_text += "   (+%d skill picks after battle)" % Run.pending_level_ups
	o.draw_string(font, Vector2(16, 82), level_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("e8dcc8"))

	var right: String = String(opts.get("label", "SKIRMISH")).to_upper() if field else "BOSS" if kind == "boss" else ("GUARDIAN" if kind == "guardian" else "STAGE %d / %d" % [Run.stage + 1, GameData.STAGE_COUNT])
	right += "    FOES %d    LOOT %d" % [queue.size() + enemies.size(), drops]
	o.draw_string(font, Vector2(560, 30), right, HORIZONTAL_ALIGNMENT_RIGHT, 384, 16, Color("e8dcc8"))
	var mc := Color("e0a43a") if matchup >= OVERPOWERED else (Color("ff4a3a") if matchup <= OUTMATCHED else Color("b8b0a0"))
	o.draw_string(font, Vector2(560, 52), "%s (%.1fx)" % [matchup_label(), matchup], HORIZONTAL_ALIGNMENT_RIGHT, 384, 14, mc)
	o.draw_string(font, Vector2(460, 525), "Speed x%d   [1] [2] [3] [4] or click    [Space] pause" % int(game_speed), HORIZONTAL_ALIGNMENT_RIGHT, 484, 14, Color(1, 1, 1, 0.5))
	if paused:
		o.draw_rect(Rect2(0, 0, 960, 540), Color(0, 0, 0, 0.35))
		o.draw_string_outline(font, Vector2(0, 280), "PAUSED", HORIZONTAL_ALIGNMENT_CENTER, 960, 40, 8, Color.BLACK)
		o.draw_string(font, Vector2(0, 280), "PAUSED", HORIZONTAL_ALIGNMENT_CENTER, 960, 40, Color("e8dcc8"))

	if banner_life > 0.0:
		var c := banner_color
		c.a = min(1.0, banner_life * 2.0)
		o.draw_string_outline(font, Vector2(0, 160), banner_text, HORIZONTAL_ALIGNMENT_CENTER, 960, 36, 8, Color(0, 0, 0, c.a))
		o.draw_string(font, Vector2(0, 160), banner_text, HORIZONTAL_ALIGNMENT_CENTER, 960, 36, c)


# ===========================================================================
# CLASS FEATURES
# ===========================================================================
## Every class has a signature ability that is always on, and a Dream Gift that
## changes with the seep meter (low under 33, high over 67). The numbers come
## from data/classes.json (see Run.class_effects) and arrive here as "cfx":
##   riposte  Sellsword       layon / pulse   Oathsworn      hound*   Strider
##   sneak*   Cutthroat       raise_*, ghost  Bonewarden     bloom, garden  Bloomseer
##   rage_hp, forge  Reaver   boon  Hexblade (hex itself is a normal stat)   spell_*  Ashwright

func _class_start() -> void:
	cfx = Run.stats.cfx
	if cfx.get("hound", 0.0) > 0.0:
		_add_ally("hound", hero.pos + Vector2(-10, 4), INF)
		if cfx.get("hound_spectral", 0.0) > 0.0 and Run.seep >= 100.0:   # at full seep a second hound appears
			_add_ally("hound", hero.pos + Vector2(-14, -6), INF)
	if cfx.get("boon", 0.0) > 0.0:                    # Hexblade: the patron speaks, a random boon each fight
		match randi() % 3:
			0:
				boon_dmg = 0.25
				_banner("The patron speaks: +25% damage", Color("e0a43a"))
			1:
				boon_speed = 0.20
				_banner("The patron speaks: +20% attack speed", Color("e0a43a"))
			_:
				boon_steal = 0.08
				_banner("The patron speaks: +8% lifesteal", Color("e0a43a"))


func _raging() -> bool:
	return cfx.get("rage_hp", 0.0) > 0.0 and Run.hp < stats.max_hp * cfx.rage_hp


func _add_ally(kind_name: String, pos: Vector2, life: float) -> void:
	var ghost: bool = cfx.get("ghost", 0.0) > 0.0 and kind_name == "skeleton"
	allies.append({"kind": kind_name, "pos": pos, "life": life, "cd": 0.0, "ghost": ghost, "anim": randf() * 6.0})


func _class_on_kill(e: Dictionary) -> void:
	kills_fight += 1
	if cfx.get("forge", 0.0) > 0.0:                   # Reaver at high seep: forge heat
		forge_heat = min(0.30, forge_heat + 0.02)
	var every := int(cfx.get("raise_every", 0.0))
	if every > 0 and kills_fight % every == 0:        # Bonewarden: a skeleton rises
		_add_ally("skeleton", e.pos, cfx.get("raise_life", 8.0))
		_sparks(e.pos + Vector2(0, -4), Color("b8c8ff"), 6, 25.0)
	if cfx.get("bloom", 0.0) > 0.0 and patches.size() < 14:   # Bloomseer: a flower patch
		var garden: bool = cfx.get("garden", 0.0) > 0.0
		patches.append({"pos": e.pos, "life": 7.0 if garden else 5.0, "radius": 26.0 if garden else 13.0, "garden": garden})


func _class_step(dt: float) -> void:
	# Oathsworn at high seep: a holy pulse that burns off 30 seep.
	if cfx.get("pulse", 0.0) > 0.0:
		pulse_cd -= dt
		if pulse_cd <= 0.0 and Run.seep_mode() == "high":
			pulse_cd = 3.0
			effects.append({"kind": "ring", "pos": hero.pos, "radius": 55.0, "life": 0.5, "duration": 0.5, "color": Color("ffe27a")})
			for e in enemies:
				if e.pos.distance_to(hero.pos) < 55.0:
					_hurt(e, stats.attack * 2.0 * (1.0 + stats.dmg_pct), Color("ffe27a"))
			Run.change_seep(-30.0)
			stats = Run.stats
			cfx = stats.cfx
			_float_text(hero.pos + Vector2(0, -44), "THE DREAM BURNS", Color("ffe27a"), 10)
	# Allies: hounds and the risen fight the nearest foe.
	for a in allies:
		a.life -= dt
		a.cd -= dt
		a.anim += dt * 8.0
		var t := _nearest(a.pos)
		var goal: Vector2 = hero.pos + Vector2(-12, 4)
		if not t.is_empty():
			goal = t.pos
		var to_goal: Vector2 = goal - a.pos
		var speed := 60.0 if a.kind == "hound" else 26.0
		if to_goal.length() > 7.0:
			a.pos += to_goal.normalized() * speed * dt
		if not t.is_empty() and a.cd <= 0.0 and a.pos.distance_to(t.pos) < t.radius + 9.0:
			a.cd = 0.8 if a.kind == "hound" else 1.0
			var dmg: float = stats.attack * (0.5 if a.kind == "hound" else 0.7) * (1.0 + stats.dmg_pct) * (1.0 + cfx.get("hound_bite", 0.0))
			if a.kind == "hound" and cfx.get("hound_spectral", 0.0) > 0.0:   # spectral: bites everything nearby and frightens it
				for o in enemies:
					if o.pos.distance_to(a.pos) < 16.0:
						_hurt(o, dmg * 1.2, Color("b8c8ff"))
						o.fear = 1.5
			else:
				_hurt(t, dmg * (1.3 if a.ghost else 1.0), Color("d8c8a0"))
	allies = allies.filter(func(a): return a.life > 0.0)
	# Bloomseer: flower patches slow foes and heal you; thorned gardens also hurt foes.
	for pt in patches:
		pt.life -= dt
		for e in enemies:
			if e.pos.distance_to(pt.pos) < pt.radius + e.radius * 0.5:
				e.chill = max(e.chill, 0.3)
				if pt.garden:
					e.hp -= stats.attack * 0.5 * dt
		if hero.pos.distance_to(pt.pos) < pt.radius:
			_heal(stats.max_hp * (0.025 if pt.garden else 0.012) * dt)
	patches = patches.filter(func(pt): return pt.life > 0.0)


func _draw_ally(a: Dictionary) -> void:
	var bob := sin(a.anim) * 0.8
	var alpha := 0.6 if a.ghost or cfx.get("hound_spectral", 0.0) > 0.0 and a.kind == "hound" else 1.0
	draw_rect(Rect2(a.pos + Vector2(-4, 0), Vector2(8, 2)), Color(0, 0, 0, 0.35))
	if a.kind == "hound":
		var c := Color(0.62, 0.7, 0.95, alpha) if alpha < 1.0 else Color("8a6a4a")
		var f := 1.0 if hero.pos.x >= a.pos.x else -1.0
		draw_rect(Rect2(a.pos + Vector2(-5, -6 + bob), Vector2(10, 4)), c)           # body
		draw_rect(Rect2(a.pos + Vector2(4 * f - (1 if f < 0 else 0), -8 + bob), Vector2(3, 3)), c)   # head
		draw_rect(Rect2(a.pos + Vector2(-4, -3), Vector2(2, 3)), c)                   # legs
		draw_rect(Rect2(a.pos + Vector2(2, -3), Vector2(2, 3)), c)
		draw_rect(Rect2(a.pos + Vector2(-6 * f - (1 if f > 0 else 0), -8 + bob), Vector2(2, 2)), c)  # tail
	else:
		var tex := PixelArt.enemy("skeleton")
		var tint := Color(0.7, 0.8, 1.0, 0.65) if a.ghost else Color(0.85, 0.95, 1.0)
		draw_texture_rect(tex, Rect2(a.pos + Vector2(-5, -17 + bob), Vector2(10, 11) * 1.4), false, tint)


func _draw_patch(pt: Dictionary) -> void:
	var fade: float = clamp(pt.life, 0.0, 1.0)
	var col := Color(0.35, 0.8, 0.4, 0.22 * fade) if not pt.garden else Color(0.7, 0.35, 0.8, 0.25 * fade)
	draw_circle(pt.pos, pt.radius, col)
	for i in (7 if pt.garden else 3):
		var p: Vector2 = pt.pos + Vector2.from_angle(i * 2.4 + pt.pos.x) * pt.radius * 0.6
		draw_rect(Rect2(p, Vector2(2, 2)), Color("e8a0d8") if pt.garden else Color("f0e070"))


# ===========================================================================
# GENERATED TEXTURES
# ===========================================================================

## A dark flagstone floor, with the odd crack, bone and old stain.
func _make_floor() -> Texture2D:
	var img := Image.create_empty(int(ARENA.x), int(ARENA.y), false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7 + Run.stage
	# Fights out in the world are fought on the ground of that place.
	var pal := [Color("171220"), Color("1b1525"), Color("14101c"), Color("0f0b15"), Color("0a070e")]
	match opts.get("floor", ""):
		"grass": pal = [Color("1d2c1a"), Color("22331e"), Color("182614"), Color("101a0e"), Color("0b120a")]
		"ash": pal = [Color("262220"), Color("2c2724"), Color("201c1b"), Color("161312"), Color("0e0c0b")]
		"ruin": pal = [Color("1a2028"), Color("1e2630"), Color("161b22"), Color("0f1318"), Color("080b0f")]
	for ty in range(0, int(ARENA.y), 16):
		for tx in range(0, int(ARENA.x), 16):
			var v := rng.randf()
			var base: Color = pal[0] if v < 0.5 else (pal[1] if v < 0.8 else pal[2])
			img.fill_rect(Rect2i(tx, ty, 16, 16), base)
			img.fill_rect(Rect2i(tx, ty, 16, 1), pal[3])
			img.fill_rect(Rect2i(tx, ty, 1, 16), pal[3])
			if rng.randf() < 0.12:
				img.fill_rect(Rect2i(tx + 3 + rng.randi() % 8, ty + 3 + rng.randi() % 8, 3, 2), Color("241a2e"))
			if rng.randf() < 0.05:   # an old bone
				img.fill_rect(Rect2i(tx + 4 + rng.randi() % 6, ty + 6 + rng.randi() % 6, 4, 1), Color("4a4438"))
			if rng.randf() < 0.06:   # an old stain
				img.fill_rect(Rect2i(tx + 2 + rng.randi() % 8, ty + 2 + rng.randi() % 8, 5, 3), Color("2a0c12"))
	# Dark border walls.
	img.fill_rect(Rect2i(0, 0, int(ARENA.x), 8), pal[4])
	img.fill_rect(Rect2i(0, int(ARENA.y) - 3, int(ARENA.x), 3), pal[4])
	return ImageTexture.create_from_image(img)


## A soft black circle-edge that we centre on the hero.
func _make_vignette() -> Texture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.15, 0.6, 1.0])
	gradient.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0.75), Color(0, 0, 0, 0.8)])
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 128
	tex.height = 128
	return tex
