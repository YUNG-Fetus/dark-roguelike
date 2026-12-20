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
}

const ENEMY_ROWS := {
	"skeleton": ["...kkkk...", "..kwwwwk..", ".kwrwwrwk.", ".kwwwwwwk.", "..kkwwkk..", "...kwwk...",
		".kkwWWwkk.", ".k.kwwk.k.", "...kwwk...", "..kw..wk..", "..kk..kk.."],
	"bat": ["k..........k", "kp...kk...pk", "kPp.kppk.pPk", "kPpppppppPpk", ".kpprppr.pk.",
		"..kkpppkkk..", "....k..k...."],
	"brute": ["....kkkkkk....", "...kggggggk...", "..kgGggggGgk..", ".kgggrggrgggk.", ".kgggggggggk..",
		"kkgGgkkkkgGgkk", "kgggkggggkgggk", "kggGkggggkGggk", ".kggkGGGGkggk.", "..kgggggggk...",
		"..kggk..kggk..", "..kkk....kkk.."],
	"cultist": ["...kkkk...", "..kPPPPk..", ".kPpppPpk.", ".kPprrpPk.", ".kPPppPPk.", "kPPpPPpPPk",
		"kPppPPppPk", ".kPPPPPPk.", "..kPppPk..", "..kk..kk.."],
}

## The hero is a 16x24 sprite built from LAYERS stacked on top of each other:
##   cape (behind) -> body -> armor -> helm -> weapon (drawn last)
## Each gear layer is only drawn when that slot has an item, and its colours
## come from the item's rarity, so new gear shows up on the hero right away.
## Later these become separate .png layers made in Aseprite (see ART_WISHLIST.md).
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

const ARMOR_ROWS := ["", "", "", "", "", "", "", "",
	"..kkAAAAAAAAkk..", ".kAAAaAAAAaAAAk.", ".kAAkAAaaAAkAAk.", "..kskAAaaAAksk..",
	"..kskAAAAAAksk..", "", "..kskaAAAAaksk.."]

## Helm shapes: a simple cap for Common, a closed great-helm for better ones.
const CAP_ROWS := ["", "......kkkk......", ".....kHHHHk.....", "....kHhhhhHk...."]
const GREAT_HELM_ROWS := ["", "......kkkk......", ".....kHHHHk.....", "....kHHHHHHk....",
	"....khEkkEhk....", "....kHHhhHHk....", ".....kHHHHk....."]
const HORN_ROWS := ["", "..o...kkkk...o..", "...ookHHHHkoo..."]
const CROWN_ROWS := [".....y.yy.y.....", ".....yyyyyy....."]

## Helm and armor colours by gear rarity (index 0 = nothing equipped).
const HELM_COLORS := [["3a2a1c", "2a1c12"], ["7a5a35", "5a4025"], ["8a98a8", "6a7684"],
	["6a6a8a", "48486a"], ["e0a43a", "b07a22"]]
const ARMOR_COLORS := [["5b4a3a", "43362a"], ["6b5a45", "524434"], ["3a5f9a", "2b4776"],
	["7b3fa0", "592e78"], ["d6a53a", "a37a22"]]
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
			image.set_pixel(x, y, solid if solid.a > 0 else palette[ch])
	return ImageTexture.create_from_image(image)


## Enemy sprite (cached so we only build it once).
static func enemy(kind: String, flash := false) -> Texture2D:
	var key := "%s_%s" % [kind, flash]
	if not _cache.has(key):
		var rows: Array = ENEMY_ROWS[kind]
		_cache[key] = make_texture(rows, ENEMY_PALETTE, Color.WHITE if flash else Color(0, 0, 0, 0))
	return _cache[key]


## Hero sprite: all the layers flattened into one texture (cached).
## helm_tier / armor_tier: 0 = empty slot, 1..4 = Common..Legendary.
static func hero(helm_tier: int, armor_tier: int, oath: String) -> Texture2D:
	var key := "hero_%d_%d_%s" % [helm_tier, armor_tier, oath]
	if _cache.has(key):
		return _cache[key]
	var cape: Array = CAPE_COLORS[oath]
	var palette := {
		"k": OUTLINE, "s": Color("d9b38c"), "u": Color("4a3a2e"), "l": Color("2a1c12"),
		"p": Color("3a3040"), "b": Color("3a2a1c"), "o": Color("d8d2bc"), "y": Color("ffcf4a"),
		"C": Color(cape[0]), "c": Color(cape[1]), "E": Color(cape[2]),
		"H": Color(HELM_COLORS[helm_tier][0]), "h": Color(HELM_COLORS[helm_tier][1]),
		"A": Color(ARMOR_COLORS[armor_tier][0]), "a": Color(ARMOR_COLORS[armor_tier][1]),
	}
	var image := Image.create_empty(HERO_W, HERO_H, false, Image.FORMAT_RGBA8)
	_paint_layer(image, CAPE_ROWS, palette)
	_paint_layer(image, BODY_ROWS, palette)
	if armor_tier > 0:
		_paint_layer(image, ARMOR_ROWS, palette)
	if helm_tier == 1:
		_paint_layer(image, CAP_ROWS, palette)
	elif helm_tier >= 2:
		_paint_layer(image, GREAT_HELM_ROWS, palette)
	if helm_tier == 3:
		_paint_layer(image, HORN_ROWS, palette)
	elif helm_tier == 4:
		_paint_layer(image, CROWN_ROWS, palette)
	_cache[key] = ImageTexture.create_from_image(image)
	return _cache[key]


## Paint one layer of letter-rows on top of an image ("." = leave as is).
static func _paint_layer(image: Image, rows: Array, palette: Dictionary) -> void:
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			if palette.has(row[x]):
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
		tilt := 0.0, tint := Color.WHITE) -> void:
	var tex := hero(Run.gear_tier("helm"), Run.gear_tier("armor"), Run.oath_name())
	# "tilt" leans the whole hero (used when they are staggered or fall).
	canvas.draw_set_transform(pos, tilt, Vector2(scale * facing, scale))
	canvas.draw_texture(tex, Vector2(-HERO_W / 2.0, -HERO_H), tint)
	# Weapon: drawn from little rectangles, rotated around the hero's hand.
	var weapon: Dictionary = Run.gear.get("weapon", {})
	var kind: String = weapon.get("type", "sword")
	var color := Color("aab0b8") if weapon.is_empty() or weapon.rarity == 0 else ItemFactory.rarity_color(weapon)
	var wood := Color("6b4a2a")
	var hand := pos + Vector2(5 * facing, -10).rotated(tilt) * scale
	canvas.draw_set_transform(hand, swing * facing + tilt, Vector2(scale * facing, scale))
	match kind:
		"sword":
			canvas.draw_rect(Rect2(-0.5, -13, 2, 12), color)
			canvas.draw_rect(Rect2(-2, -1, 5, 1), OUTLINE)
			canvas.draw_rect(Rect2(0, 0, 1, 3), wood)
		"axe":
			canvas.draw_rect(Rect2(0, -13, 1, 16), wood)
			canvas.draw_rect(Rect2(1, -13, 4, 5), color)
			canvas.draw_rect(Rect2(4, -14, 1, 7), color.darkened(0.3))
		"bow":
			for p in [Vector2(2, -9), Vector2(3, -8), Vector2(4, -7), Vector2(4, -6), Vector2(4, -5),
					Vector2(4, -4), Vector2(4, -3), Vector2(3, -2), Vector2(2, -1)]:
				canvas.draw_rect(Rect2(p, Vector2.ONE), wood)
			canvas.draw_rect(Rect2(1, -8, 1, 7), color)
		_:
			canvas.draw_rect(Rect2(0, -15, 1, 18), wood)
			canvas.draw_rect(Rect2(-1, -18, 3, 3), color)
	canvas.draw_set_transform(Vector2.ZERO)
