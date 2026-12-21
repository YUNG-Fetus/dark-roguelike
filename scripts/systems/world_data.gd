class_name WorldData
extends RefCounted
## Everything about the overworld that is DATA: the map, the zones, the villagers, the quests and what people say.
## scripts/world.gd reads this and does the walking, drawing and fighting.
##
## Chapter One ("The Ember Road") is the first slice of the story: you wake in Embervale with other lives'
## memories, the village blames you for what your past selves did, and four voices (the Synod, the Free Companies,
## the Ashen Court and the Choir, with the Gravewardens between them) each want something from you. Your choices
## move two dials (Mercy / Necessity and Memory / Oblivion) and your standing with each faction.

const TILE := 16
const W := 72
const H := 54

# Tile kinds.
const GRASS := 0
const ROAD := 1
const WATER := 2
const TREE := 3
const ROCK := 4
const PLAZA := 5
const ASH := 6
const BRIDGE := 7
const RUIN := 8
const DEAD := 9
const WALL := 10
const FOG := 11
const BLOCKED := [WATER, TREE, ROCK, WALL, FOG]

const PLAYER_START := Vector2i(36, 36)
const GATE_TILE := Vector2i(36, 10)       # the mouth of the Weeping Stair; stand just below it and press E

## Zones are rectangles of tiles. "stage" decides how tough the foes are (the same scale as the crypt's stages).
const ZONES := {
	"town": {"name": "Embervale", "rect": Rect2i(22, 24, 28, 22), "stage": 0, "music": "town", "safe": true, "foes": [], "packs": 0,
		"tint": Color(0, 0, 0, 0.0)},
	"greywood": {"name": "The Greywood", "rect": Rect2i(0, 16, 21, 38), "stage": 1, "music": "world", "safe": false, "packs": 9,
		"foes": ["wolf", "bandit", "rat", "wolf", "spider", "cultist"], "tint": Color(0.0, 0.1, 0.0, 0.18)},
	"moor": {"name": "Ashen Moor", "rect": Rect2i(51, 16, 21, 38), "stage": 3, "music": "world", "safe": false, "packs": 10,
		"foes": ["skeleton", "ghoul", "archer", "imp", "skeleton", "revenant"], "tint": Color(0.1, 0.05, 0.0, 0.22)},
	"chapel": {"name": "The Drowned Chapel", "rect": Rect2i(2, 1, 26, 15), "stage": 4, "music": "crypt", "safe": false, "packs": 9,
		"foes": ["drowned", "wraith", "banshee", "archer", "necromancer", "drowned"], "tint": Color(0.0, 0.05, 0.15, 0.3)},
	"stair": {"name": "The Weeping Stair", "rect": Rect2i(29, 1, 16, 13), "stage": 2, "music": "crypt", "safe": false, "packs": 4,
		"foes": ["skeleton", "bat", "cultist", "brute"], "tint": Color(0.05, 0.0, 0.1, 0.25)},
	"fields": {"name": "Embervale Fields", "rect": Rect2i(0, 0, W, H), "stage": 0, "music": "world", "safe": false, "packs": 8,
		"foes": ["crow", "rat", "bandit", "skeleton", "rat"], "tint": Color(0, 0, 0, 0.0)},
}
const ZONE_ORDER := ["town", "greywood", "moor", "chapel", "stair", "fields"]

## Buildings: "loc" is the place in data/hub.json that opens when you go in. The door is the tile below the middle of the bottom edge.
const BUILDINGS := [
	{"id": "shrine", "loc": "shrine", "name": "Shrine of Embers", "rect": Rect2i(24, 26, 5, 4), "roof": Color("6a4a8a"), "wall": Color("4a3a5a")},
	{"id": "hall", "loc": "town", "name": "Town Hall", "rect": Rect2i(33, 25, 7, 4), "roof": Color("7a3a2a"), "wall": Color("5a4a3a")},
	{"id": "forge", "loc": "forge", "name": "Forge", "rect": Rect2i(43, 26, 5, 4), "roof": Color("4a4a52"), "wall": Color("3a3a42")},
	{"id": "tavern", "loc": "tavern", "name": "Tavern", "rect": Rect2i(24, 38, 6, 4), "roof": Color("8a5a2a"), "wall": Color("5a3a22")},
	{"id": "shop", "loc": "shop", "name": "Shop", "rect": Rect2i(33, 38, 5, 4), "roof": Color("2a6a4a"), "wall": Color("3a4a3a")},
	{"id": "trainer", "loc": "trainer", "name": "Trainer", "rect": Rect2i(41, 38, 5, 4), "roof": Color("2a4a7a"), "wall": Color("3a3a5a")},
	{"id": "stash", "loc": "stash", "name": "Warehouse", "rect": Rect2i(45, 32, 4, 3), "roof": Color("6a5a3a"), "wall": Color("4a4030")},
]

## Villagers and other voices. "look" colours the sprite.
const NPCS := {
	"aldric": {"name": "Elder Aldric", "tile": Vector2i(38, 30), "look": {"tunic": "8a8a98", "pants": "4a4a58", "cape": "b8b0a0", "hood": false}, "faction": "synod"},
	"mara": {"name": "Mara Voss", "tile": Vector2i(31, 43), "look": {"tunic": "7a4a3a", "pants": "3a2a2a", "cape": "5a3a2a", "hood": false}, "faction": ""},
	"pip": {"name": "Pip", "tile": Vector2i(33, 34), "look": {"tunic": "6a7a5a", "pants": "4a3a2a", "cape": "", "hood": false}, "faction": "", "small": true},
	"gant": {"name": "Old Gant", "tile": Vector2i(8, 38), "look": {"tunic": "6a5a3a", "pants": "3a3a2a", "cape": "7a2a2a", "hood": false}, "faction": "companies"},
	"seraphine": {"name": "Seraphine", "tile": Vector2i(60, 32), "look": {"tunic": "7a2a4a", "pants": "2a1a2a", "cape": "3a1a3a", "hood": true}, "faction": "court"},
	"vael": {"name": "Sister Vael", "tile": Vector2i(56, 40), "look": {"tunic": "4a4a4a", "pants": "2a2a2a", "cape": "2a2a2e", "hood": true}, "faction": "wardens"},
	"rook": {"name": "Rook", "tile": Vector2i(15, 14), "look": {"tunic": "3a6a8a", "pants": "2a3a4a", "cape": "2a5a6a", "hood": true}, "faction": "choir"},
	"iven": {"name": "Gatekeeper Iven", "tile": Vector2i(34, 12), "look": {"tunic": "5a5a6a", "pants": "3a3a4a", "cape": "4a4a5a", "hood": false}, "faction": ""},
}

## Things to find: chests, campfires (heal you) and signs.
const POIS := [
	{"id": "fire_town", "kind": "fire", "tile": Vector2i(36, 33), "name": "The Well of Embers"},
	{"id": "fire_gant", "kind": "fire", "tile": Vector2i(9, 40), "name": "The Companies' fire"},
	{"id": "fire_moor", "kind": "fire", "tile": Vector2i(58, 36), "name": "A gravewarden's brazier"},
	{"id": "fire_chapel", "kind": "fire", "tile": Vector2i(16, 16), "name": "A choir candle"},
	{"id": "chest_f1", "kind": "chest", "tile": Vector2i(14, 44), "zone": "fields"},
	{"id": "chest_f2", "kind": "chest", "tile": Vector2i(56, 22), "zone": "fields"},
	{"id": "chest_g1", "kind": "chest", "tile": Vector2i(4, 30), "zone": "greywood"},
	{"id": "chest_g2", "kind": "chest", "tile": Vector2i(16, 44), "zone": "greywood"},
	{"id": "chest_m1", "kind": "chest", "tile": Vector2i(66, 28), "zone": "moor"},
	{"id": "chest_m2", "kind": "chest", "tile": Vector2i(68, 46), "zone": "moor"},
	{"id": "chest_c1", "kind": "chest", "tile": Vector2i(6, 5), "zone": "chapel"},
	{"id": "chest_c2", "kind": "chest", "tile": Vector2i(24, 12), "zone": "chapel"},
	{"id": "chest_s1", "kind": "chest", "tile": Vector2i(40, 4), "zone": "stair"},
	{"id": "sign_south", "kind": "sign", "tile": Vector2i(36, 50),
		"text": "The road south dissolves into grey fog. Something is dreaming on the other side. (More of the world opens in the next chapter.)"},
	{"id": "sign_wood", "kind": "sign", "tile": Vector2i(20, 34), "text": "THE GREYWOOD. Wolves, bandits, and the Free Companies' camp to the west. Keep to the road."},
	{"id": "sign_moor", "kind": "sign", "tile": Vector2i(51, 34), "text": "ASHEN MOOR. The dead do not stay buried here. The Gravewardens keep watch to the east."},
	{"id": "sign_chapel", "kind": "sign", "tile": Vector2i(14, 20), "text": "THE DROWNED CHAPEL, north. Where the Choir sings the dream to sleep. Most who go do not return unchanged."},
]

## Quests. "obj" kinds: kill (n foes in a zone), boss (a named foe in "bosses"), depth (reach a crypt stage), flag.
const QUESTS := {
	"face": {"name": "The Face They Know", "giver": "aldric",
		"summary": "Embervale doesn't trust you. Show them you can still fight: put down foes on the roads.",
		"obj": [{"kind": "kill", "zone": "fields", "n": 6, "label": "Defeat foes on the Embervale roads"}],
		"reward": {"gold": 60, "item": 1, "xp": 60}},
	"wood": {"name": "The Greywood Bargain", "giver": "gant",
		"summary": "Old Gant's Free Companies are hemmed in by wolves and a bandit captain who used to be one of theirs.",
		"obj": [{"kind": "kill", "zone": "greywood", "n": 8, "label": "Thin the wolves and bandits"},
			{"kind": "boss", "id": "sorn", "label": "Defeat Captain Sorn"}],
		"reward": {"gold": 90, "item": 1, "xp": 120}},
	"moor": {"name": "Ash and Wax", "giver": "seraphine",
		"summary": "The Ashen Court wants the Gravewardens' grave-ledger burned. First, the moor's dead must be thinned, and the Pyre-Tender who guards the ledger put down.",
		"obj": [{"kind": "kill", "zone": "moor", "n": 8, "label": "Cut down the restless dead"},
			{"kind": "boss", "id": "tender", "label": "Defeat the Pyre-Tender"}],
		"reward": {"gold": 110, "item": 2, "xp": 160}},
	"echo": {"name": "The Echo in the Chapel", "giver": "rook",
		"summary": "Something in the Drowned Chapel sings in your voice. Rook wants to know what you did there, in the lives you cannot remember.",
		"obj": [{"kind": "kill", "zone": "chapel", "n": 8, "label": "Fight through the drowned and the singing dead"},
			{"kind": "boss", "id": "echo", "label": "Face your Echo"}],
		"reward": {"gold": 150, "item": 2, "xp": 260}},
	"stair": {"name": "Down the Weeping Stair", "giver": "aldric",
		"summary": "Aldric wants you to go below, deeper than any life of yours has gone, and see what wears your face down there.",
		"obj": [{"kind": "depth", "stage": 6, "label": "Reach stage 7 of the crypt (take the Weeping Stair north of the village)"}],
		"reward": {"gold": 250, "item": 3, "xp": 400}},
}

## Quest bosses stand in the world once their quest is active. "hp" multiplies the base foe's health.
const BOSSES := {
	"sorn": {"quest": "wood", "name": "Captain Sorn", "type": "bandit", "tile": Vector2i(4, 24), "tint": Color(1.0, 0.75, 0.65), "hp": 4.5, "adds": "bandit", "zone": "greywood"},
	"tender": {"quest": "moor", "name": "The Pyre-Tender", "type": "warlock", "tile": Vector2i(67, 38), "tint": Color(1.0, 0.6, 0.35), "hp": 2.5, "adds": "imp", "zone": "moor"},
	"echo": {"quest": "echo", "name": "Your Echo", "type": "revenant", "tile": Vector2i(14, 5), "tint": Color(1.0, 0.9, 0.6), "hp": 2.0, "adds": "wraith", "zone": "chapel"},
}

# ---------------------------------------------------------------------------
# Terrain
# ---------------------------------------------------------------------------

static func zone_at(tile: Vector2i) -> String:
	for id in ZONE_ORDER:
		if ZONES[id].rect.has_point(tile):
			return id
	return "fields"


static func building_door(b: Dictionary) -> Vector2i:
	var r: Rect2i = b.rect
	return Vector2i(r.position.x + r.size.x / 2, r.position.y + r.size.y)


## The whole map as a flat array of tile kinds (index = y * W + x). The same seed always gives the same world.
static func build_tiles() -> PackedByteArray:
	var t := PackedByteArray()
	t.resize(W * H)
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	var reserved := {}       # tiles that must stay clear (roads, plaza, doors, people)

	# 1. Ground by zone.
	for y in H:
		for x in W:
			var z := zone_at(Vector2i(x, y))
			var k := GRASS
			match z:
				"moor": k = ASH if rng.randf() < 0.8 else DEAD
				"chapel": k = RUIN if rng.randf() < 0.5 else GRASS
				"stair": k = DEAD if rng.randf() < 0.3 else GRASS
			t[y * W + x] = k
	# 2. The plaza.
	for y in range(25, 45):
		for x in range(23, 49):
			t[y * W + x] = PLAZA
			reserved[Vector2i(x, y)] = true
	# 3. Roads: north to the stair, west to the wood, east to the moor, south to the bridge, north-west to the chapel.
	var paths := [
		[Vector2i(36, 24), Vector2i(36, 12)], [Vector2i(0, 34), Vector2i(23, 34)], [Vector2i(48, 34), Vector2i(71, 34)],
		[Vector2i(36, 45), Vector2i(36, 51)], [Vector2i(15, 34), Vector2i(15, 15)], [Vector2i(36, 12), Vector2i(34, 12)],
		[Vector2i(6, 34), Vector2i(8, 38)], [Vector2i(66, 34), Vector2i(67, 38)], [Vector2i(56, 34), Vector2i(58, 36)],
	]
	for p in paths:
		var a: Vector2i = p[0]
		var b: Vector2i = p[1]
		var cur := a
		while true:
			for dx in [-1, 0, 1]:
				for dy in [0, 1]:
					var c := cur + Vector2i(dx if a.x == b.x else 0, dy if a.y == b.y else 0)
					if c.x >= 0 and c.x < W and c.y >= 0 and c.y < H:
						if t[c.y * W + c.x] != PLAZA:
							t[c.y * W + c.x] = ROAD
						reserved[c] = true
			if cur == b:
				break
			cur += Vector2i(signi(b.x - cur.x), signi(b.y - cur.y))
	# 4. The river (south) with a bridge, and fog beyond it.
	for y in range(47, 50):
		for x in W:
			t[y * W + x] = WATER
	for y in range(47, 50):
		for x in range(35, 38):
			t[y * W + x] = BRIDGE
			reserved[Vector2i(x, y)] = true
	for y in range(51, H):
		for x in W:
			t[y * W + x] = FOG
	for x in range(34, 39):             # the road runs into the fog
		t[51 * W + x] = FOG
	# 5. Buildings.
	for b in BUILDINGS:
		var r: Rect2i = b.rect
		for y in range(r.position.y, r.position.y + r.size.y):
			for x in range(r.position.x, r.position.x + r.size.x):
				t[y * W + x] = WALL
		var door := building_door(b)
		reserved[door] = true
		reserved[door + Vector2i(0, 1)] = true
	# 6. The chapel: ruined walls with a gap, and flooded pools.
	for x in range(8, 21):
		for y in range(2, 5):
			if y == 2 or x == 8 or x == 20:
				t[y * W + x] = WALL if not (x in [13, 14, 15] and y == 4) else RUIN
	for rect in [Rect2i(3, 4, 4, 5), Rect2i(22, 3, 4, 4), Rect2i(5, 9, 5, 3), Rect2i(20, 9, 5, 3)]:
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				t[y * W + x] = WATER
	# 7. The Weeping Stair: a stone mouth to climb down into.
	for y in range(6, 9):
		for x in range(33, 40):
			t[y * W + x] = WALL
	for p in [Vector2i(36, 9), Vector2i(36, 10), Vector2i(35, 9), Vector2i(37, 9)]:
		reserved[p] = true
	# 8. Keep people, chests and fires clear.
	for id in NPCS:
		var tile: Vector2i = NPCS[id].tile
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				reserved[tile + Vector2i(dx, dy)] = true
	for poi in POIS:
		var tile: Vector2i = poi.tile
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				reserved[tile + Vector2i(dx, dy)] = true
	for id in BOSSES:
		var tile: Vector2i = BOSSES[id].tile
		for dx in range(-3, 4):
			for dy in range(-3, 4):
				reserved[tile + Vector2i(dx, dy)] = true
	for poi in POIS:
		if poi.kind == "chest" or poi.kind == "fire" or poi.kind == "sign":
			var tile: Vector2i = poi.tile
			if t[tile.y * W + tile.x] in BLOCKED:
				t[tile.y * W + tile.x] = GRASS
	# 9. Trees and rocks, by zone density. The map edge is a wall of trees.
	for y in H:
		for x in W:
			var tile := Vector2i(x, y)
			if t[y * W + x] in [PLAZA, ROAD, WATER, BRIDGE, WALL, FOG] or reserved.has(tile):
				continue
			var density := 0.05
			match zone_at(tile):
				"greywood": density = 0.34
				"moor": density = 0.04
				"chapel": density = 0.05
				"stair": density = 0.12
				"town": density = 0.02
			var roll := rng.randf()
			if x == 0 or y == 0 or x == W - 1 or roll < density:
				t[y * W + x] = TREE
			elif roll < density + 0.02:
				t[y * W + x] = ROCK
	return t
