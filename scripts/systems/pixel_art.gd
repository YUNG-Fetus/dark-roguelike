class_name PixelArt
extends RefCounted
## Placeholder pixel art, drawn from text.
##
## Each sprite is a list of strings. Every letter is one pixel and maps to a
## colour in a palette; "." is transparent. This lets us have art before
## anyone opens an image editor. Later you can swap these for real .png files
## in assets/sprites/ (see README).

const OUTLINE := Color("150f1a")

const ENEMY_PALETTE := {
	"k": OUTLINE, "w": Color("d8d2bc"), "W": Color("9c9680"), "r": Color("e0322a"),
	"p": Color("4b3a6b"), "P": Color("7058a0"), "g": Color("5d6b4a"), "G": Color("3d4a31"),
	"b": Color("7a5232"), "B": Color("4a331c"), "o": Color("e0802a"), "y": Color("ffcf4a"),
	"c": Color("7fe0f0"), "C": Color("3a8ea0"), "d": Color("5a5a68"), "D": Color("3a3a48"),
	"s": Color("b4bcc6"), "S": Color("7a828c"), "h": Color("7c746a"), "H": Color("544e46"),
	"e": Color("c8dcf0"), "E": Color("90a8c8"), "m": Color("5a2a5a"), "M": Color("8a4a8a"),
	"f": Color("d09070"), "t": Color("a8332a"),
}

const ENEMY_ROWS := {
	"skeleton": ["...kkkk...", "..kwwwwk..", ".kwrwwrwk.", ".kwwwwwwk.", "..kkwwkk..", "...kwwk...",
		".kkwWWwkk.", ".k.kwwk.k.", "...kwwk...", "..kw..wk..", "..kk..kk.."],
	"bat": ["k..........k", "kp...kk...pk", "kPp.kppk.pPk", "kPpppppppPpk", ".kpprppr.pk.",
		"..kkpppkkk..", "....k..k...."],
	"brute": ["....kkkkkk....", "...kggggggk...", "..kgGggggGgk..", ".kgggrggrgggk.", ".kgggggggggk..",
		"kkgGgkkkkgGgkk", "kgggkggggkgggk", "kggGkggggkGggk", ".kggkGGGGkggk.", "..kgggggggk...",
		"..kggk..kggk..", "..kkk....kkk.."],
	"archer": ["...kkkk....", "..kwwwwk.B.", ".kwrwwrwkBb", ".kwwwwwwkB.", "..kkwwkk.Bb", "...kwwk..B.",
		".kkwWWwkkB.", ".k.kwwk.kb.", "...kwwk....", "..kw..wk...", "..kk..kk..."],
	"ghoul": ["....kkkk....", "...kddddk...", "..kdrddrdk..", "..kddwwddk..", "...kddddk...", ".kkdDDDDdkk.",
		"kdddDDDDdddk", "kd.kdDDdk.dk", "kd.kddddk.dk", "k..kd..dk..k", "...kdk.kdk..", "...kk...kk.."],
	"rat": [".k....k.", "kdk..kdk", "kddkkddk", "kdrddrdk", ".kdddddkk", "..kdddddkk", "..k.k.k.k."],
	"hound": ["...........k", "..kk.....kkk", ".khhk...khhk", "khhhhkkkhhhhk", "khrhhhhhhhhhk", "kkhhhhhhhhHk.", ".khhhHHHHhhk.", "..khhk..khhk.", "..kkk...kkk.."],
	"wraith": ["...kkkk...", "..keeeek..", ".keceecek.", ".keeeeeek.", "kkeeeeeekk", "keeEeeEeek", ".keeEeeeEk", ".kkeeeeekk", "..keEeeek.", "...keekk..", "....kk...."],
	"necromancer": ["..kkkk..y.", ".kmmmmk.ky", ".kmwwmk.k.", ".kmrrmkkk.", "kmmmmmmk..", "kmMmmMmk..", "kmmMMmmk..", ".kmmmmmk..", ".kMmmmMk..", ".kmmkkmmk.", "..kk..kk.."],
	"knight": ["...kkkk...", "..kssssk..", ".ksSkkSsk.", ".kssrrssk.", "kkssssssk.", "ksSssssSsk", "ksskssksSk", "ksSkssksSk", "kkSkssksSk", ".kSsskssk.", "..kssksk..", "..kkk.kkk."],
	"imp": ["..y..y..", "..yooy..", ".kooook.", "koroorook", "kooooook", ".kootook", "..kooook", "..koo.ook", "..kk..kk."],
	"spider": ["k..k...k..k", ".k.kkkkk.k.", "..kkpppkk..", "kkkpPrPrpkk", "..kpPPPPpk.", "k.kkpPPpkk.k", "k..kppppk..k", ".k.kkppkk.k.", "k..k.kk.k..k"],
	"banshee": ["...kkkk...", "..keeeek..", ".keeeeeek.", ".kekrrekk.", ".keeooeek.", "..keeeek..", ".keeEeeEk.", "keeEeeeEek", ".keEeeeEk.", "..kEe.eEk.", "...k...k.."],
	"bandit": ["...kkkk...", "..kBBBBk..", ".kBfrfrBk.", ".kBffffBk.", "..kkffkk..", ".kbbbbbbk.", "kfkbbbbkfk", "kf.kbbk.fk", "...kbbk...", "..kb..bk..", "..kk..kk.."],
	"cultist": ["...kkkk...", "..kPPPPk..", ".kPpppPpk.", ".kPprrpPk.", ".kPPppPPk.", "kPPpPPpPPk",
		"kPppPPppPk", ".kPPPPPPk.", "..kPppPk..", "..kk..kk.."],
}

## The hero is a 16x24 sprite built from LAYERS stacked on top of each other,
## from the skin outwards, like real kit:
##   cloak (behind) -> body -> CLOTHING (shirt, trousers, socks, hood, mask, gloves)
##   -> ARMOR (chest, greaves, boots, pauldrons, vambrace, gauntlets, gorget, tassets, helm)
##   -> OUTER (tabard) -> jewelry dots (rings, bracelets, amulet, chain).
## A layer is only drawn when that position has an item, and its colour comes
## from the item's rarity, so new gear shows up on the hero right away.
## Each layer below is a few rows of letters; "X" is the item's main colour and
## "x" its dark shade (so every layer reuses the same letters). Rows are 16 wide and
## line up with BODY_ROWS. Later these become separate .png layers (see ART_WISHLIST.md).
const HERO_W := 16
const HERO_H := 24

const BODY_ROWS := ["................", "......kkkk......", ".....kssssk.....", "....kssssssk....",
	"....ksEssEsk....", "....kssssssk....", ".....kssssk.....", "....kkksskkk....",
	"...kuuuuuuuuk...", "..kuuuuuuuuuuk..", "..ksuuuuuuuusk..", "..ksuuuuuuuusk..",
	"..ksuuuuuuuusk..", "..ksklllllllsk..", "..kskuuuuuuksk..", ".....kpppppk....",
	".....kppkppk....", ".....kppkppk....", ".....kppkppk....", ".....kppkppk....",
	".....kbbkbbk....", ".....kbbkbbk....", "....kbbbkbbbk...", "....kkkk.kkkk..."]

const CAPE_ROWS := ["", "", "", "", "", "", "", "",
	"...kCCCCCCCCk...", "..kCCCCCCCCCCk..", "..kCCCCCCCCCCk..", "..kCCCCCCCCCCk..",
	"..kCCCCCCCCCCk..", "..kCCCCCCCCCCk..", "..kCcCCCCCCcCk..", "..kCcCCCCCCcCk..",
	"..kCcCCCCCCcCk..", "..kCcCCCCCCcCk..", "..kcCcCCCCcCck..", "..kcCc....cCck..",
	"..kkck....kckk..", "...k........k..."]

## Layers: kind -> rows. Letters X / x = the item's colours, k = outline, s/E are left alone.
const LAYERS := {
	# clothing
	"shirt": ["", "", "", "", "", "", "", "", "...kXXXXXXXXk...", "..kXXXXXXXXXXk..", "..kXXXXXXXXXXk..",
		"..kXXXXXXXXXXk..", "", "", "..kskXXXXXXksk.."],
	"trousers": ["", "", "", "", "", "", "", "", "", "", "", "", "", "", "", ".....kXXXXXk....",
		".....kXXkXXk....", ".....kXXkXXk....", ".....kXXkXXk...."],
	"socks": ["", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", ".....kXXkXXk....",
		".....kXXkXXk...."],
	"hood": ["", "", ".....kXXXXk.....", "....kXssssXk....", "....kXEssEXk....", "....kXssssXk...."],
	"mask": ["", "", "", "", "", "....kXXXXXXk....", ".....kXXXXk....."],
	"belt": ["", "", "", "", "", "", "", "", "", "", "", "", "", "..kskXXXXXXXsk.."],
	"gloves": ["", "", "", "", "", "", "", "", "", "", "", "", "...X........X...", "...X........X...", "...X........X..."],
	# armor
	"chest": ["", "", "", "", "", "", "", "",
		"..kkXXXXXXXXkk..", ".kXXXxXXXXxXXXk.", ".kXXkXXxxXXkXXk.", "..kskXXxxXXksk..",
		"..kskXXXXXXksk..", "", "..kskxXXXXxksk.."],
	"gorget": ["", "", "", "", "", "", "", "....kXXXXXXk...."],
	"pauldron_l": ["", "", "", "", "", "", "", "", "...XX...........", "..XXX..........."],
	"pauldron_r": ["", "", "", "", "", "", "", "", "...........XX...", "...........XXX.."],
	"vambrace_l": ["", "", "", "", "", "", "", "", "", "", "...X............", "...X............"],
	"vambrace_r": ["", "", "", "", "", "", "", "", "", "", "............X...", "............X..."],
	"gauntlets": ["", "", "", "", "", "", "", "", "", "", "", "..kX........Xk..", "..kX........Xk..", "..kX........Xk..", "..kX........Xk.."],
	"tassets": ["", "", "", "", "", "", "", "", "", "", "", "", "", "", ".....XXXXXX.....", "......XXXXX....."],
	"greaves": ["", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", ".....kXXkXXk....",
		".....kXXkXXk....", ".....kXXkXXk....", ".....kXXkXXk...."],
	"boots": ["", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
		".....kXXkXXk....", ".....kXXkXXk....", "....kXXXkXXXk...", "....kkkk.kkkk..."],
	# outer
	"tabard": ["", "", "", "", "", "", "", "", "", "......kXXk......", "......XXXX......", "......XxxX......",
		"......XXXX......", "......XxxX......", "......XXXX......", "......XXXX......", "......kXXk......"],
}
## Helm shapes: a simple cap for Common, a closed great-helm for better ones.
const CAP_ROWS := ["", "......kkkk......", ".....kXXXXk.....", "....kXxxxxXk...."]
const GREAT_HELM_ROWS := ["", "......kkkk......", ".....kXXXXk.....", "....kXXXXXXk....",
	"....kxEkkExk....", "....kXXxxXXk....", ".....kXXXXk....."]
const HORN_ROWS := ["", "..o...kkkk...o..", "...ookXXXXkoo..."]
const CROWN_ROWS := [".....y.yy.y.....", ".....yyyyyy....."]

## Colours by tier. Tier 0 = nothing worn, 1..4 = Common..Legendary: [light shade, dark shade].
## One table for metal armor and one for cloth, so a Common shirt looks like rags and a Common helm like iron.
const METAL := [["000000", "000000"], ["7a6a58", "56483a"], ["8a98a8", "6a7684"], ["6a6a8a", "48486a"], ["e0a43a", "b07a22"]]
const CLOTH := [["000000", "000000"], ["6b5a45", "524434"], ["3a5f9a", "2b4776"], ["7b3fa0", "592e78"], ["d6a53a", "a37a22"]]
const CLOTH_KINDS := ["shirt", "trousers", "socks", "hood", "mask", "belt", "gloves", "tabard", "cloak"]
## Cape colours (light shade, dark shade, eye glow) for each oath.
const CAPE_COLORS := {
	"Wanderer": ["8a3030", "6a2222", "1a1420"],
	"Shadowbound": ["43285a", "2a1838", "ff3030"],
	"Lightbearer": ["e4ecf8", "8fa3c4", "7fd0ff"],
}

static var _cache := {}


## Turn rows of letters into a texture. If "solid" is set, every pixel uses
## that colour (we use white for the "just got hit" flash).
static func make_texture(rows: Array, palette: Dictionary, solid := Color(0, 0, 0, 0)) -> ImageTexture:
	var width := 0
	for row in rows:
		width = max(width, row.length())
	var image := Image.create_empty(width, rows.size(), false, Image.FORMAT_RGBA8)
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			var ch := row[x]
			if ch == "." or not palette.has(ch):
				continue
			image.set_pixel(x, y, palette[ch])
	var fine := HiRes.enhance(image)
	if solid.a > 0:
		fine = HiRes.whiten(fine)
	return ImageTexture.create_from_image(fine)


## Sprites are stored with RES times the pixels but are drawn at their old on-screen size.
const RES := HiRes.RES


## Size of a sprite texture in world pixels (not texture pixels).
static func logical_size(tex: Texture2D) -> Vector2:
	return tex.get_size() / float(RES)


## Draw a sprite with its top-left corner at "at" (in the canvas's current transform).
static func draw_tex(canvas: CanvasItem, tex: Texture2D, at: Vector2, tint := Color.WHITE) -> void:
	canvas.draw_texture_rect(tex, Rect2(at, logical_size(tex)), false, tint)


## Enemy sprite (cached so we only build it once).
static func enemy(kind: String, flash := false) -> Texture2D:
	var key := "%s_%s" % [kind, flash]
	if not _cache.has(key):
		var rows: Array = ENEMY_ROWS[kind]
		_cache[key] = make_texture(rows, ENEMY_PALETTE, Color.WHITE if flash else Color(0, 0, 0, 0))
	return _cache[key]


## The palette for one gear layer at a tier.
static func _layer_palette(kind: String, tier: int) -> Dictionary:
	var table: Array = CLOTH if kind in CLOTH_KINDS else METAL
	return {"X": Color(table[tier][0]), "x": Color(table[tier][1]), "k": OUTLINE, "o": Color("d8d2bc"), "y": Color("ffcf4a")}


## Hero sprite: all the layers flattened into one texture (cached).
## "outfit" maps each worn position to a tier (see Gear.outfit): {"helm": 2, "ring_1": 3, ...}.
static func hero(outfit: Dictionary, oath: String) -> Texture2D:
	var keys := outfit.keys()
	keys.sort()
	var look := evo_look()
	var key := "hero_%s_%s_%s" % [oath, ",".join(keys.map(func(k): return "%s%d" % [k, outfit[k]])), look.key]
	if _cache.has(key):
		return _cache[key]
	var cape: Array = CAPE_COLORS[oath].duplicate()
	if look.tier >= 1:                     # evolved: the eyes burn in the colour of your latest evolution
		cape[2] = look.lead.to_html(false)
	if look.tier >= 2:                     # the cape takes on the same colour
		cape[0] = Color(cape[0]).lerp(look.lead, 0.45).to_html(false)
		cape[1] = Color(cape[1]).lerp(look.lead, 0.35).to_html(false)
	var base := {"k": OUTLINE, "s": Color("d9b38c"), "u": Color("4a3a2e"), "l": Color("2a1c12"),
		"p": Color("3a3040"), "b": Color("3a2a1c"), "C": Color(cape[0]), "c": Color(cape[1]), "E": Color(cape[2])}
	var image := Image.create_empty(HERO_W, HERO_H, false, Image.FORMAT_RGBA8)
	# Cloak behind the body (an item colours it; without one you get your oath's cape).
	if outfit.has("cloak"):
		var cloak: Dictionary = _layer_palette("cloak", outfit.cloak)
		_paint_layer(image, CAPE_ROWS, {"k": OUTLINE, "C": cloak.X, "c": cloak.x})
	else:
		_paint_layer(image, CAPE_ROWS, base)
	_paint_layer(image, BODY_ROWS, base)
	# Clothing, then armor, then the outer layer (the order matters: later layers cover earlier ones).
	for kind in ["trousers", "shirt", "socks", "belt", "gloves", "mask", "hood",
			"greaves", "boots", "tassets", "chest", "gauntlets", "vambrace_l", "vambrace_r",
			"pauldron_l", "pauldron_r", "gorget", "tabard"]:
		if outfit.has(kind):
			var pal := _layer_palette(kind, outfit[kind])
			pal["E"] = Color(cape[2])          # keep the eyes visible through hoods and helms
			_paint_layer(image, LAYERS[kind], pal)
	var helm_tier: int = outfit.get("helm", 0)
	if helm_tier > 0:
		var hp := _layer_palette("helm", helm_tier)
		hp["E"] = Color(cape[2])
		_paint_layer(image, CAP_ROWS if helm_tier == 1 else GREAT_HELM_ROWS, hp)
		if helm_tier == 3:
			_paint_layer(image, HORN_ROWS, hp)
		elif helm_tier == 4:
			_paint_layer(image, CROWN_ROWS, hp)
	# Jewelry: tiny dots. Rings on the hands (dark red when you wear more than four: Ring Strain),
	# bracelets at the wrists, an amulet on the chest and a chain at the neck.
	var rings := 0
	var bracelets := 0
	for pos in outfit:
		var kind := Gear.kind_of(pos)
		rings += 1 if kind == "ring" else 0
		bracelets += 1 if kind == "bracelet" else 0
	if rings > 0:
		var c := Color("ffcf4a") if rings <= 4 else Color("7a1a1a")
		image.set_pixel(3, 14, c)
		image.set_pixel(12, 14, c)
	if bracelets > 0:
		image.set_pixel(3, 11, Color("c8d0d8"))
		image.set_pixel(12, 11, Color("c8d0d8"))
	if outfit.has("amulet"):
		image.set_pixel(7, 9, Color(METAL[outfit.amulet][0]).lightened(0.3))
		image.set_pixel(8, 10, Color(METAL[outfit.amulet][0]).lightened(0.3))
	if outfit.has("chain_1") or outfit.has("chain_2"):
		for x in [6, 9]:
			image.set_pixel(x, 8, Color("c8d0d8"))
	_paint_evolution(image, look)
	_cache[key] = ImageTexture.create_from_image(HiRes.enhance(image))
	return _cache[key]


## What the evolutions you have picked look like: the colour of each (by its tag), the highest tier and how many.
static func evo_look() -> Dictionary:
	var picked := []
	for id in Run.evolutions:
		var ev: Dictionary = GameData.evolutions().get(id, {})
		if ev.is_empty():
			continue
		var tag: String = ev.tags.keys()[0] if ev.get("tags", {}).size() > 0 else "blade"
		picked.append([int(ev.tier), GameData.tag_color(tag)])
	picked.sort_custom(func(a, b): return a[0] < b[0])
	if picked.is_empty():
		return {"key": "plain", "tier": 0, "count": 0, "lead": Color.WHITE, "colors": []}
	var colors: Array = picked.map(func(p): return p[1])
	var lead: Color = colors[colors.size() - 1]
	var tier: int = picked[picked.size() - 1][0]
	return {"key": "evo%d_%d_%s" % [picked.size(), tier, lead.to_html(false)], "tier": tier, "count": picked.size(), "lead": lead, "colors": colors}


## Evolutions change the body itself: a glowing gem at first, then spikes on the shoulders, then a crown of flame.
static func _paint_evolution(image: Image, look: Dictionary) -> void:
	if look.tier <= 0:
		return
	var c: Color = look.lead
	var light := c.lightened(0.35)
	var dark := c.darkened(0.4)
	# Tier 1: a gem on the chest and glowing belt buckle.
	for p in [Vector2i(7, 10), Vector2i(8, 10), Vector2i(7, 11), Vector2i(8, 11)]:
		image.set_pixel(p.x, p.y, light if p.y == 10 else c)
	if look.tier >= 2 or look.count >= 2:       # Tier 2: spikes on the shoulders and colour in the cape trim
		for p in [Vector2i(2, 7), Vector2i(1, 8), Vector2i(2, 8), Vector2i(13, 7), Vector2i(14, 8), Vector2i(13, 8)]:
			image.set_pixel(p.x, p.y, c)
		for y in range(14, 20):
			image.set_pixel(2, y, dark)
			image.set_pixel(13, y, dark)
	if look.tier >= 3 or look.count >= 3:       # Tier 3: a crown of flame above the head, and glowing hands
		for p in [Vector2i(5, 0), Vector2i(7, 0), Vector2i(8, 0), Vector2i(10, 0), Vector2i(6, 1), Vector2i(9, 1), Vector2i(4, 1), Vector2i(11, 1)]:
			image.set_pixel(p.x, p.y, light if p.y == 0 else c)
		for p in [Vector2i(3, 14), Vector2i(12, 14)]:
			image.set_pixel(p.x, p.y, light)


## A villager: the hero's body in other clothes. "look" = {tunic, pants, cape (or ""), hood (bool)} as hex colours.
static func npc(look: Dictionary) -> Texture2D:
	var key := "npc_" + str(look)
	if _cache.has(key):
		return _cache[key]
	var tunic := Color(look.tunic)
	var cape_hex: String = look.get("cape", "")
	var base := {"k": OUTLINE, "s": Color("d9b38c"), "u": tunic, "l": tunic.darkened(0.45), "p": Color(look.pants), "b": Color("3a2a1c"), "E": Color("1a1420")}
	var image := Image.create_empty(HERO_W, HERO_H, false, Image.FORMAT_RGBA8)
	if cape_hex != "":
		var c := Color(cape_hex)
		_paint_layer(image, CAPE_ROWS, {"k": OUTLINE, "C": c, "c": c.darkened(0.3)})
	_paint_layer(image, BODY_ROWS, base)
	if look.get("hood", false):
		var hc := Color(cape_hex) if cape_hex != "" else tunic
		_paint_layer(image, LAYERS.hood, {"k": OUTLINE, "X": hc, "x": hc.darkened(0.3), "s": Color("d9b38c"), "E": Color("1a1420")})
	_cache[key] = ImageTexture.create_from_image(HiRes.enhance(image))
	return _cache[key]


## Paint one layer of letter-rows on top of an image ("." = leave as is).
static func _paint_layer(image: Image, rows: Array, palette: Dictionary) -> void:
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			if palette.has(row[x]) and x < HERO_W and y < HERO_H:
				image.set_pixel(x, y, palette[row[x]])


## A copy of the top "rows" rows of an enemy sprite: its head, for decapitations.
static func enemy_head(kind: String, rows: int) -> Texture2D:
	var key := "head_%s_%d" % [kind, rows]
	if not _cache.has(key):
		var all: Array = ENEMY_ROWS[kind]
		_cache[key] = make_texture(all.slice(0, rows), ENEMY_PALETTE)
	return _cache[key]


## Same, but without the head: the body left standing after an execution.
static func enemy_body(kind: String, rows: int) -> Texture2D:
	var key := "body_%s_%d" % [kind, rows]
	if not _cache.has(key):
		var all: Array = ENEMY_ROWS[kind].duplicate()
		for i in rows:
			all[i] = ""
		_cache[key] = make_texture(all, ENEMY_PALETTE)
	return _cache[key]


## Draw the hero and their weapon onto any CanvasItem (used by the battle and
## by the portrait in the side panel). "pos" is the hero's feet.
## "swing" rotates the weapon so attacks look like attacks.
static func draw_hero(canvas: CanvasItem, pos: Vector2, scale: float, facing: float, swing: float,
		tilt := 0.0, tint := Color.WHITE, phase := -1.0, moving := false) -> void:
	var tex := hero(Gear.outfit(Run.gear), Run.oath_name())
	var look := evo_look()
	if look.tier > 0:
		_draw_evolution_aura(canvas, pos, scale, look)
	# "tilt" leans the whole hero (used when they are staggered or fall).
	canvas.draw_set_transform(pos, tilt, Vector2(scale * facing, scale))
	_draw_hero_body(canvas, tex, tint, phase, moving)
	# Weapon: its own little sprite, rotated around the hero's hand.
	var weapon: Dictionary = Run.gear.get("weapon", {})
	var kind: String = weapon.get("type", "sword")
	var color := Color("aab0b8") if weapon.is_empty() or weapon.rarity == 0 else ItemFactory.rarity_color(weapon)
	var hand := pos + Vector2(5 * facing, -10).rotated(tilt) * scale
	canvas.draw_set_transform(hand, swing * facing + tilt, Vector2(scale * facing, scale))
	_draw_prop(canvas, WEAPON_ROWS.get(kind, WEAPON_ROWS.staff), color, tint)
	_draw_offhand(canvas, pos, scale, facing, tilt, tint)
	canvas.draw_set_transform(Vector2.ZERO)


## The hero is drawn in three parts so they can move on their own: the torso breathes (and heaves when
## walking), and each leg lifts and swings in turn.
static func _draw_hero_body(canvas: CanvasItem, tex: Texture2D, tint: Color, phase: float, moving: bool) -> void:
	if phase < 0.0:
		canvas.draw_texture_rect(tex, Rect2(-HERO_W / 2.0, -HERO_H, HERO_W, HERO_H), false, tint)
		return
	var split := 15.0                       # the row where the hips are
	var w2 := float(tex.get_width())
	var h2 := float(tex.get_height())
	var sp := split * RES
	var stride := sin(phase * 14.0) if moving else 0.0
	var squash := 1.0 + (0.05 * absf(stride) - 0.015 if moving else 0.03 * sin(phase * 3.0))
	var torso := split * squash
	canvas.draw_texture_rect_region(tex, Rect2(-HERO_W / 2.0 + (stride * 0.3 if moving else 0.0), -HERO_H + split - torso, HERO_W, torso),
		Rect2(0, 0, w2, sp), tint)
	for side in 2:
		var ph := stride * (1.0 if side == 0 else -1.0) if moving else 0.0
		var lift := maxf(0.0, ph) * 1.0
		var dx := ph * 0.5
		canvas.draw_texture_rect_region(tex, Rect2(-HERO_W / 2.0 + side * HERO_W / 2.0 + dx, -HERO_H + split - lift, HERO_W / 2.0, HERO_H - split),
			Rect2(side * w2 / 2.0, sp, w2 / 2.0, h2 - sp), tint)


## Weapons and off-hand items: small sprites with the same letters as everything else.
## "X"/"x" are the item's rarity colour (light, dark), "b" wood, "s" steel, "y" gold.
## The first entry is where the hand holds it (column, row).
const WEAPON_ROWS := {
	"sword": [Vector2(3, 14), "...k...", "..kXk..", "..kXk..", "..kXxk.", "..kXxk.", "..kXxk.", "..kXxk.", "..kXxk.",
		"..kXxk.", "..kXxk.", "..kXxk.", ".kkkkkk", ".kyyyyk", "...kbk.", "...kbk.", "...kbk.", "...kkk."],
	"axe": [Vector2(4, 12), "...kkkk.", "..kXXXXk", "..kXXXxk", "..kXXxxk", "..kXXxk.", "...kkbk.", "....kbk.", "....kbk.",
		"....kbk.", "....kbk.", "....kbk.", "....kbk.", "....kbk.", "....kbk.", "....kkk."],
	"bow": [Vector2(4, 6), "sbk...", "s.bk..", "s..bk.", "s..bk.", "s...bk", "s...bk", "s...bk", "s...bk", "s..bk.",
		"s..bk.", "s.bk..", "sbk..."],
	"staff": [Vector2(2, 13), ".kkk.", "kXXXk", "kXxXk", ".kkk.", ".kbk.", ".kbk.", ".kbk.", ".kbk.", ".kbk.", ".kbk.",
		".kbk.", ".kbk.", ".kbk.", ".kbk.", ".kbk.", ".kbk.", ".kkk."],
}
const OFFHAND_ROWS := {
	"shield": [Vector2(3, 4), ".kkkkk.", "kXXXXXk", "kXxxxXk", "kXxyxXk", "kXxxxXk", "kXXXXXk", ".kXXXk.", "..kXk..", "...k..."],
	"quiver": [Vector2(2, 6), ".w.w.", ".k.k.", "kbbbk", "kbbBk", "kbbbk", "kbBbk", "kbbbk", "kbbbk", "kbbBk", ".kbk.", "..k.."],
	"spellbook": [Vector2(3, 4), "kkkkkkk", "kXXXXXk", "kXxyxXk", "kXyyyXk", "kXxyxXk", "kXXXXXk", "kwwwwwk", "kkkkkkk"],
	"lantern": [Vector2(2, 3), ".kkk.", "k.k.k", "kwwwk", "kwoyk", "kwoyk", "kwwwk", ".kkk."],
	"other": [Vector2(2, 2), ".kkk.", "kXXXk", "kXxXk", "kXXXk", ".kkk."],
}


## Draw one prop sprite with its hand-hold at the origin of the current transform.
static func _draw_prop(canvas: CanvasItem, entry: Array, color: Color, tint: Color) -> void:
	var key := "prop_%s_%s" % [str(entry).md5_text().substr(0, 10), color.to_html(false)]
	if not _cache.has(key):
		var rows: Array = entry.slice(1)
		var pal := {"k": OUTLINE, "X": color, "x": color.darkened(0.35), "b": Color("6b4a2a"), "B": Color("4a331c"),
			"s": Color("c8ccd4"), "y": Color("d8b04a"), "w": Color("dfe3ea"), "o": Color("ff7a2a")}
		_cache[key] = make_texture(rows, pal)
	var tex: Texture2D = _cache[key]
	var hold: Vector2 = entry[0]
	canvas.draw_texture_rect(tex, Rect2(-hold, logical_size(tex)), false, tint)


## A glow behind the hero and sparks circling them: stronger and more colourful the further you have evolved.
static func _draw_evolution_aura(canvas: CanvasItem, pos: Vector2, scale: float, look: Dictionary) -> void:
	var time := Time.get_ticks_msec() / 1000.0
	var c: Color = look.lead
	var pulse := 0.85 + 0.15 * sin(time * 3.0)
	canvas.draw_set_transform(pos, 0.0, Vector2.ONE)
	for ring in 3:
		var a: float = (0.05 + 0.05 * look.tier) * (1.0 - ring * 0.28) * pulse
		canvas.draw_circle(Vector2(0, -11 * scale), (9.0 + ring * 4.0 + look.tier * 2.0) * scale, Color(c.r, c.g, c.b, a))
	var colors: Array = look.colors
	var motes := mini(colors.size() * 2 + 1, 9)
	for i in motes:
		var ang := time * (1.2 + 0.2 * (i % 3)) + i * TAU / motes
		var m: Color = colors[i % colors.size()]
		var radius := (11.0 + (i % 3) * 3.0) * scale
		var at := Vector2(cos(ang) * radius, -11.0 * scale + sin(ang) * radius * 0.6)
		canvas.draw_rect(Rect2(at - Vector2(0.5, 0.5) * scale, Vector2(scale, scale)), m.lightened(0.3))
	canvas.draw_set_transform(Vector2.ZERO)


## The off-hand item (shield, quiver, spellbook, ...) held in the other hand.
static func _draw_offhand(canvas: CanvasItem, pos: Vector2, scale: float, facing: float, tilt: float, tint: Color) -> void:
	var off: Dictionary = Run.gear.get("offhand", {})
	if off.is_empty():
		return
	var color := ItemFactory.rarity_color(off)
	var hand := pos + Vector2(-6 * facing, -9).rotated(tilt) * scale
	canvas.draw_set_transform(hand, tilt, Vector2(scale * facing, scale))
	_draw_prop(canvas, OFFHAND_ROWS.get(off.type, OFFHAND_ROWS.other), color, tint)
