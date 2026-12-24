class_name Scenery
extends RefCounted
## Painted-by-code scenery in the same lit, muted, dusty style as the sprites:
## ground tiles, trees, rocks, buildings, the gate and the arena floor.
## Everything is made once at RES times the pixels and cached.

const RES := HiRes.RES
const LDIR := Vector3(-0.5, -0.7, 0.55)

static var _cache := {}


# ---------------------------------------------------------------- helpers

static func _rnd(x: int, y: int, s: int) -> float:
	return float(HiRes._hash(x * 7 + s * 131, y * 13 + s * 17) % 1000) / 1000.0


## Smooth noise that wraps every "period" cells, so tiles join up with their neighbours.
static func _vnoise(x: float, y: float, period: int, s: int) -> float:
	var xi := int(floor(x))
	var yi := int(floor(y))
	var fx := x - xi
	var fy := y - yi
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	var a := _rnd(posmod(xi, period), posmod(yi, period), s)
	var b := _rnd(posmod(xi + 1, period), posmod(yi, period), s)
	var c := _rnd(posmod(xi, period), posmod(yi + 1, period), s)
	var d := _rnd(posmod(xi + 1, period), posmod(yi + 1, period), s)
	return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fy)


static func _px(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, c)


static func _tone(base: Color, l: float) -> Color:
	if l > 0.6:
		return base.lerp(HiRes.LIGHT, 0.24)
	if l > 0.25:
		return base.lerp(HiRes.LIGHT, 0.08)
	if l > -0.15:
		return base
	if l > -0.5:
		return base.lerp(HiRes.SHADE, 0.16)
	return base.lerp(HiRes.SHADE, 0.30)


## A lit ball of colour (leaf clump, boulder). Edge pixels get a dark outline.
static func blob(img: Image, cx: float, cy: float, rx: float, ry: float, base: Color, s: int, speck := 0.6) -> void:
	var ld := LDIR.normalized()
	var edge := pow(1.0 - 1.3 / minf(rx, ry), 2.0)
	for y in range(int(cy - ry) - 1, int(cy + ry) + 2):
		for x in range(int(cx - rx) - 1, int(cx + rx) + 2):
			var nx := (x + 0.5 - cx) / rx
			var ny := (y + 0.5 - cy) / ry
			var r2 := nx * nx + ny * ny
			if r2 > 1.0:
				continue
			var l := nx * ld.x + ny * ld.y + sqrt(1.0 - r2) * ld.z
			var c := _tone(base, l)
			if speck > 0.0:
				var h := HiRes._hash(x + s * 97, y) % 11
				if h == 0:
					c = c.darkened(0.14 * speck)
				elif h == 1:
					c = c.lightened(0.11 * speck)
			if r2 > edge:
				c = base.darkened(0.62)
			_px(img, x, y, HiRes._grade(c))


static func rect(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	for yy in range(y, y + h):
		for xx in range(x, x + w):
			_px(img, xx, yy, c)


## A thick line made of discs (branches, cracks). "w0" to "w1" is the radius along it.
static func stroke(img: Image, a: Vector2, b: Vector2, w0: float, w1: float, c: Color) -> void:
	var n := int(a.distance_to(b) * 2.0) + 1
	for i in n + 1:
		var t := float(i) / n
		var p := a.lerp(b, t)
		var r := lerpf(w0, w1, t)
		for y in range(int(p.y - r) - 1, int(p.y + r) + 2):
			for x in range(int(p.x - r) - 1, int(p.x + r) + 2):
				if Vector2(x + 0.5, y + 0.5).distance_to(p) <= r:
					_px(img, x, y, c)


static func _tex(img: Image) -> ImageTexture:
	return ImageTexture.create_from_image(img)


# ---------------------------------------------------------------- ground (tiles are 16 world pixels = 32 here)

static func ground(kind_name: String, variant: int, base: Color, frame := 0) -> ImageTexture:
	var key := "g_%s_%d_%d" % [kind_name, variant, frame]
	if _cache.has(key):
		return _cache[key]
	var n := 16 * RES
	var s := kind_name.hash() % 997 + variant * 31
	var img := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			# Two layers of soft mottling plus fine grit.
			var m := _vnoise(x / 4.0, y / 4.0, 8, s) * 0.6 + _vnoise(x / 2.0, y / 2.0, 16, s + 5) * 0.4
			var c := base.lerp(HiRes.LIGHT, (m - 0.5) * 0.30) if m > 0.5 else base.lerp(HiRes.SHADE, (0.5 - m) * 0.34)
			var g := HiRes._hash(x + s, y * 3) % 17
			if g == 0:
				c = c.darkened(0.10)
			elif g == 1:
				c = c.lightened(0.07)
			img.set_pixel(x, y, HiRes._grade(c))
	var rng := RandomNumberGenerator.new()
	rng.seed = s * 7 + 3
	match kind_name:
		"grass":
			for i in 16:   # blades: a dark root and a lighter tip
				var x := rng.randi() % n
				var y := 3 + rng.randi() % (n - 3)
				var hgt := 2 + rng.randi() % 3
				for k in hgt:
					_px(img, x, y - k, base.lightened(0.10 + 0.07 * k).lerp(Color("8aa850"), 0.25))
				_px(img, x, y + 1, base.darkened(0.3))
			if variant == 2:    # a flower
				var fx := 8 + rng.randi() % 14
				var fy := 8 + rng.randi() % 14
				for o in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
					_px(img, fx + o.x, fy + o.y, Color("d8d2a0"))
				_px(img, fx, fy, Color("d8a030"))
				_px(img, fx, fy + 2, base.darkened(0.3))
				_px(img, fx, fy + 3, base.darkened(0.3))
			elif variant == 3:   # a stone half-buried
				blob(img, 20, 20, 3.5, 2.5, Color("62626c"), s, 0.3)
		"road":
			for i in 7:
				var x := 2 + rng.randi() % (n - 5)
				var y := 2 + rng.randi() % (n - 5)
				var pb := base.lightened(0.12)
				blob(img, x + 1, y + 1, 1.8 + rng.randf() * 1.2, 1.4 + rng.randf() * 0.6, pb, s + i, 0.2)
			# Soft wheel ruts.
			for x in n:
				for ry in [10 + variant, 22 - variant]:
					var shade := 0.09 + 0.05 * sin(x * 0.4 + variant)
					img.set_pixel(x, ry, img.get_pixel(x, ry).lerp(HiRes.SHADE, shade))
		"plaza":   # cobbles: rows of stones, every other row shifted so the pattern also tiles
			var mortar := base.darkened(0.55)
			for row in 4:
				var y0 := row * 8
				var off := 0 if row % 2 == 0 else 8
				for col in 2:
					var x0 := (col * 16 + off) % n
					var jitter := (_rnd(col, row, s) - 0.5) * 0.10
					var sc := base.lightened(jitter) if jitter > 0 else base.darkened(-jitter)
					for yy in 8:
						for xx in 16:
							var px := (x0 + xx) % n
							var py := y0 + yy
							var c := img.get_pixel(px, py)
							c = c.lerp(sc, 0.55)
							if yy == 0 or xx == 0:
								c = mortar
							elif yy == 1 or xx == 1:
								c = c.lerp(HiRes.LIGHT, 0.14)
							elif yy == 7 or xx == 15:
								c = c.lerp(HiRes.SHADE, 0.12)
							img.set_pixel(px, py, c)
			if variant == 1:  # moss in the cracks
				for i in 14:
					_px(img, rng.randi() % n, (rng.randi() % 4) * 8, Color("46603a"))
			if variant == 3:  # a crack
				stroke(img, Vector2(6, 4), Vector2(20, 22), 0.5, 0.5, mortar)
		"ash":
			for i in 5:
				blob(img, rng.randi() % n, rng.randi() % n, 2.0 + rng.randf() * 2.0, 1.4 + rng.randf(), base.lightened(0.05), s + i, 0.1)
			if variant % 2 == 0:
				for i in 3:   # a dying ember
					_px(img, rng.randi() % n, rng.randi() % n, Color("a8451f"))
			stroke(img, Vector2(rng.randi() % n, 0), Vector2(rng.randi() % n, n), 0.5, 0.5, base.darkened(0.4))
		"ruin":   # big flagstones
			var mortar2 := base.darkened(0.6)
			for yy in n:
				for xx in n:
					if xx % 16 == 0 or yy % 16 == 0:
						img.set_pixel(xx, yy, mortar2)
					elif xx % 16 == 1 or yy % 16 == 1:
						img.set_pixel(xx, yy, img.get_pixel(xx, yy).lerp(HiRes.LIGHT, 0.12))
			if variant % 2 == 0:
				stroke(img, Vector2(3, 4), Vector2(13, 14), 0.5, 0.5, mortar2)
				stroke(img, Vector2(13, 14), Vector2(18, 13), 0.5, 0.5, mortar2)
			for i in 6:
				_px(img, rng.randi() % n, rng.randi() % n, Color("3f5a3a"))
		"dead":
			for i in 14:
				var x := rng.randi() % n
				var y := 3 + rng.randi() % (n - 3)
				for k in 3:
					_px(img, x + (k / 2), y - k, Color("8a7a42").darkened(0.08 * k))
		"bridge":
			for plank in 4:
				var y0 := plank * 8
				var tone := (_rnd(plank, variant, s) - 0.5) * 0.14
				for yy in 8:
					for xx in n:
						var c := img.get_pixel(xx, y0 + yy)
						c = c.lerp(base.lightened(tone) if tone > 0 else base.darkened(-tone), 0.6)
						if yy == 0:
							c = base.darkened(0.6)
						elif yy == 1:
							c = c.lerp(HiRes.LIGHT, 0.16)
						elif yy == 7:
							c = c.lerp(HiRes.SHADE, 0.14)
						if (xx + plank * 5) % 13 == 0 and yy > 1 and yy < 6:
							c = c.darkened(0.15)       # grain
						img.set_pixel(xx, y0 + yy, c)
				_px(img, 2, y0 + 3, Color("2a2018"))
				_px(img, n - 3, y0 + 3, Color("2a2018"))
		"water":
			for y in n:
				for x in n:
					var w := sin((x + frame * 5) * 0.35 + y * 0.9) * 0.5 + sin((x - frame * 3) * 0.2 - y * 0.5) * 0.5
					var c := img.get_pixel(x, y)
					if w > 0.85:
						c = c.lerp(Color("9ac8e0"), 0.35)
					elif w < -0.8:
						c = c.lerp(HiRes.SHADE, 0.2)
					img.set_pixel(x, y, c)
			for i in 3:
				var y := 3 + rng.randi() % (n - 6)
				var x := rng.randi() % (n - 8)
				for k in 6:
					_px(img, x + k + frame * 2, y, Color("b8dcec") if k % 3 != 2 else Color("7aa8c4"))
	var t := _tex(img)
	_cache[key] = t
	return t


# ---------------------------------------------------------------- trees and rocks
# Trees are 28x32 world pixels, rocks 16x14, drawn with their feet on the base point.

const TREE_W := 28
const TREE_H := 32


static func tree(style: String, variant: int) -> ImageTexture:
	var key := "t_%s_%d" % [style, variant]
	if _cache.has(key):
		return _cache[key]
	var w := TREE_W * RES
	var h := TREE_H * RES
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var s := style.hash() % 500 + variant * 53
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	var cx := w / 2.0
	var bark := Color("4e3a28")
	if style == "bare":
		bark = Color("4a3d38")
		stroke(img, Vector2(cx, h - 3), Vector2(cx + (variant - 1), h - 26), 4.0, 2.0, bark.darkened(0.6))
		stroke(img, Vector2(cx, h - 3), Vector2(cx + (variant - 1), h - 26), 3.4, 1.5, bark)
		stroke(img, Vector2(cx - 1.0, h - 3), Vector2(cx - 1.0 + (variant - 1), h - 26), 1.1, 0.6, bark.lightened(0.18))
		for i in 6:
			var by := h - 8 - i * 4.0
			var dir := -1.0 if (i + variant) % 2 == 0 else 1.0
			var tip := Vector2(cx + dir * (6.0 + rng.randf() * 7.0), by - 5.0 - rng.randf() * 6.0)
			stroke(img, Vector2(cx, by), tip, 2.3, 0.9, bark.darkened(0.6))
			stroke(img, Vector2(cx, by), tip, 1.7, 0.5, bark)
			stroke(img, tip, tip + Vector2(dir * 3.0, -3.0), 0.8, 0.3, bark.darkened(0.2))
	else:
		var dark := style == "dark"
		bark = Color("45331f") if not dark else Color("3a2c1f")
		# Trunk with bark lines, flared roots, and a lit left side.
		for y in range(h - 22, h - 2):
			var flare := 1.0 + (maxf(0.0, y - (h - 8)) * 0.35)
			for x in range(int(cx - 3.5 * flare), int(cx + 3.5 * flare)):
				var rel := (x - cx) / (3.5 * flare)
				var c := bark.lerp(HiRes.LIGHT, 0.18) if rel < -0.45 else (bark.lerp(HiRes.SHADE, 0.28) if rel > 0.35 else bark)
				if HiRes._hash(x, y / 3) % 5 == 0:
					c = c.darkened(0.15)
				if absf(rel) > 0.85:
					c = bark.darkened(0.6)
				_px(img, x, y, HiRes._grade(c))
		var leaf := Color("3f6a37") if not dark else Color("2a4a2e")
		# Back to front: dark clumps behind, bright ones on the lit side.
		var spots := [[cx - 10, 31, 10, 9, 0.78], [cx + 10, 31, 10, 9, 0.74], [cx, 26, 12, 10, 0.82], [cx - 7, 18, 9, 8, 0.95], [cx + 7, 19, 9, 8, 0.9], [cx - 1, 11, 8, 7, 1.0]]
		for sp in spots:
			var jitter := (rng.randf() - 0.5) * 2.0
			blob(img, sp[0] + jitter, sp[1] + (h - 64) * 0.0, sp[2], sp[3], leaf.lerp(Color.BLACK, 1.0 - sp[4]) if sp[4] < 1.0 else leaf.lightened(0.04), s + int(sp[1]), 1.0)
	var t := _tex(img)
	_cache[key] = t
	return t


static func rock(mossy: bool, variant: int) -> ImageTexture:
	var key := "r_%s_%d" % [mossy, variant]
	if _cache.has(key):
		return _cache[key]
	var w := 16 * RES
	var h := 14 * RES
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var s := 900 + variant * 29
	var base := Color("6a6a76")
	blob(img, 17.0, 19.0, 13.0, 8.0, base.darkened(0.12), s, 0.4)
	blob(img, 12.0, 15.0, 8.0, 7.0, base, s + 1, 0.4)
	blob(img, 21.0, 17.0, 6.0, 5.0, base.darkened(0.06), s + 2, 0.4)
	stroke(img, Vector2(10, 12), Vector2(13, 18), 0.5, 0.4, base.darkened(0.55))
	if mossy:
		for i in 12:
			var mx := 6 + HiRes._hash(i, s) % 14
			var my := 10 + HiRes._hash(s, i) % 6
			_px(img, mx, my, Color("4a6a3a"))
			_px(img, mx + 1, my, Color("5a7a44"))
	var t := _tex(img)
	_cache[key] = t
	return t


# ---------------------------------------------------------------- buildings

## Courses of stone: each stone has its own tone, a lit top edge and a shaded bottom edge.
static func _stone_wall(img: Image, x0: int, y0: int, w: int, h: int, base: Color, s: int) -> void:
	var mortar := base.darkened(0.5)
	var row := 0
	var y := y0
	while y < y0 + h:
		var ch := mini(9, y0 + h - y)
		var x := x0 - ((row * 7) % 13)
		var i := 0
		while x < x0 + w:
			var sw := 14 + int(_rnd(i, row, s) * 10.0)
			var tone := (_rnd(i + 5, row, s) - 0.5) * 0.16
			var sc := base.lightened(tone) if tone > 0 else base.darkened(-tone)
			for yy in ch:
				for xx in sw:
					var px := x + xx
					if px < x0 or px >= x0 + w:
						continue
					var c := sc
					if yy == 0 or xx == 0:
						c = mortar
					elif yy == 1 or xx == 1:
						c = sc.lerp(HiRes.LIGHT, 0.14)
					elif yy == ch - 1 or xx == sw - 1:
						c = sc.lerp(HiRes.SHADE, 0.14)
					if HiRes._hash(px, y + yy) % 13 == 0:
						c = c.darkened(0.08)
					_px(img, px, y + yy, HiRes._grade(c))
			x += sw
			i += 1
		y += ch
		row += 1


static func _shingles(img: Image, x0: int, y0: int, w: int, h: int, base: Color, s: int) -> void:
	var row := 0
	var y := y0
	while y < y0 + h:
		var rh := mini(8, y0 + h - y)
		var up := 1.0 - float(y - y0) / float(h)            # the top of the roof catches more light
		var x := x0 - (5 if row % 2 == 1 else 0)
		var i := 0
		while x < x0 + w:
			var tone := (_rnd(i, row, s) - 0.5) * 0.20 + up * 0.10
			var sc := base.lightened(tone) if tone > 0 else base.darkened(-tone)
			for yy in rh:
				for xx in 10:
					var px := x + xx
					if px < x0 or px >= x0 + w:
						continue
					var c := sc
					if yy >= rh - 2:
						c = sc.lerp(HiRes.SHADE, 0.30)
					if yy == rh - 1 and (xx == 0 or xx == 9):
						c = sc.lerp(HiRes.SHADE, 0.5)
					if yy == 0 and rh > 3:
						c = sc.lerp(HiRes.LIGHT, 0.16)
					if xx == 0:
						c = c.lerp(HiRes.SHADE, 0.25)
					if HiRes._hash(px, y + yy) % 17 == 0:
						c = c.lightened(0.06)
					_px(img, px, y + yy, HiRes._grade(c))
			x += 10
			i += 1
		y += rh
		row += 1


static func building(b: Dictionary) -> ImageTexture:
	var key := "b_" + str(b.id)
	if _cache.has(key):
		return _cache[key]
	var r: Rect2i = b.rect
	var lw := r.size.x * 16
	var lh := r.size.y * 16
	var pad_l := 3
	var pad_top := 12
	var iw := (lw + 6) * RES
	var ih := (lh + pad_top + 4) * RES
	var img := Image.create_empty(iw, ih, false, Image.FORMAT_RGBA8)
	var s: int = str(b.id).hash() % 900
	var wall: Color = b.wall
	var roof: Color = b.roof
	var top := pad_top * RES                       # image row where the roof starts
	# Wall from under the roof to the ground, with a heavier foundation.
	var wall_y := top + 14 * RES
	_stone_wall(img, pad_l * RES, wall_y, lw * RES, lh * RES - 14 * RES, wall.lightened(0.05), s)
	_stone_wall(img, pad_l * RES, top + (lh - 5) * RES, lw * RES, 5 * RES, wall.darkened(0.25), s + 3)
	# Timber frame: corner posts and a post between pairs of tiles, plus a rail along the eave.
	var wood := Color("3a2a1e")
	var posts := [0, lw - 4]
	for k in range(2 * 16, lw - 8, 2 * 16):
		posts.append(k - 2)
	for px in posts:
		for yy in range(wall_y, top + lh * RES - 2 * RES):
			for xx in 4:
				var c := wood
				if xx == 0:
					c = wood.lightened(0.16)
				elif xx == 3:
					c = wood.darkened(0.3)
				if HiRes._hash(xx, yy / 4) % 6 == 0:
					c = c.darkened(0.1)
				_px(img, pad_l * RES + int(px) + xx, yy, c)
	# Roof: shingles, a ridge, and an overhanging eave that throws a shadow on the wall.
	_shingles(img, 0, top, iw, 22 * RES, roof, s + 9)
	rect(img, 0, top, iw, 2, roof.lightened(0.2))
	rect(img, 0, top + 22 * RES, iw, 4 * RES, roof.darkened(0.42))
	rect(img, 0, top + 22 * RES, iw, 2, roof.darkened(0.2))
	for yy in 8:
		for xx in range(pad_l * RES, iw - pad_l * RES):
			var c := img.get_pixel(xx, top + 26 * RES + yy)
			if c.a > 0.0:
				img.set_pixel(xx, top + 26 * RES + yy, c.lerp(HiRes.SHADE, 0.45 - yy * 0.05))
	# Dark outline around the roof's outer edge.
	for yy in top + 26 * RES:
		if yy >= top:
			img.set_pixel(0, yy, roof.darkened(0.7))
			img.set_pixel(iw - 1, yy, roof.darkened(0.7))
	for xx in iw:
		img.set_pixel(xx, top + 26 * RES - 1, roof.darkened(0.75))
	# A chimney on bigger houses.
	if lw >= 80 or b.id == "forge":
		var cxp := iw - 22 * RES
		for yy in range(2, top + 12):
			for xx in 10:
				var c := Color("5a4a48")
				if xx == 0:
					c = c.lightened(0.12)
				elif xx >= 8:
					c = c.darkened(0.25)
				if yy % 6 == 0:
					c = c.darkened(0.25)
				_px(img, cxp + xx, yy, HiRes._grade(c))
		rect(img, cxp - 1, 2, 12, 2, Color("2a2224"))
	# Door (an arch of dark planks) and window frames.
	var door := WorldData.building_door(b)
	var door_i: int = door.x - r.position.x
	for i in r.size.x:
		var wx := pad_l * RES + i * 16 * RES
		if i == door_i:
			var dx := wx + 2 * RES
			var dy := top + (lh - 22) * RES
			rect(img, dx - 2, dy - 2, 14 * RES + 4, 22 * RES + 2, Color("57514f"))        # stone frame
			rect(img, dx - 2, dy - 2, 14 * RES + 4, 2, Color("7a736e"))
			for yy in 22 * RES:
				for xx in 14 * RES:
					var c := Color("2b2018") if (xx / 5) % 2 == 0 else Color("33261b")
					if xx % 5 == 0:
						c = c.lightened(0.08)
					if yy == 0 or xx == 0 or xx == 14 * RES - 1:
						c = Color("150f0a")
					_px(img, dx + xx, dy + yy, c)
			rect(img, dx + 2, dy + 12, 14 * RES - 4, 2, Color("1a1410"))                  # iron strap
			rect(img, dx + 14 * RES - 7, dy + 22 * RES - 20, 3, 3, Color("d0a038"))       # ring handle
		elif i % 2 == 0:
			var wx2 := wx + 3 * RES
			var wy := top + 34 * RES
			rect(img, wx2 - 3, wy - 3, 10 * RES + 6, 9 * RES + 6, Color("2b2018"))
			rect(img, wx2 - 3, wy - 3, 10 * RES + 6, 2, Color("5a4630"))
			rect(img, wx2 - 4, wy + 9 * RES + 3, 10 * RES + 8, 3, Color("6a645e"))   # sill
			rect(img, wx2, wy, 10 * RES, 9 * RES, Color("0d0a10"))
	var t := _tex(img)
	_cache[key] = t
	return t


## Where the building texture starts, relative to the building's top-left corner (world pixels).
const BUILDING_PAD := Vector2(3, 12)


static func gate() -> ImageTexture:
	if _cache.has("gate"):
		return _cache["gate"]
	var w := 7 * 16 * RES
	var h := 3 * 16 * RES
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	_stone_wall(img, 0, 0, w, h, Color("4a4654"), 77)
	# Crenellations: cut notches along the top.
	for k in range(0, w, 32):
		for yy in range(0, 12):
			for xx in range(k + 16, mini(k + 32, w)):
				img.set_pixel(xx, yy, Color(0, 0, 0, 0))
	rect(img, 0, 12, w, 2, Color("6a6676"))
	var cx := 3 * 16 * RES + 8 * RES
	var ry := 14 * RES
	for y in range(14 * RES, h):
		for x in range(cx - 14 * RES, cx + 14 * RES):
			var inside := true
			if y < 14 * RES + ry:
				var dx := x + 0.5 - cx
				var dy := y + 0.5 - (14 * RES + ry)
				inside = dx * dx + dy * dy <= ry * ry
			if inside:
				img.set_pixel(x, y, Color("0c0812"))
	# A ring of lighter stones round the archway.
	for a in range(0, 181, 9):
		var ang := deg_to_rad(180 + a)
		var p := Vector2(cx, 14 * RES + ry) + Vector2(cos(ang), sin(ang)) * (ry + 3)
		rect(img, int(p.x) - 3, int(p.y) - 3, 6, 6, Color("77727f") if a % 18 == 0 else Color("625e6c"))
	for y in range(14 * RES + ry, h):
		rect(img, cx - ry - 6, y, 6, 1, Color("625e6c"))
		rect(img, cx + ry, y, 6, 1, Color("625e6c"))
	var t := _tex(img)
	_cache["gate"] = t
	return t


# ---------------------------------------------------------------- arena floor

static func arena_floor(size: Vector2, pal: Array, seed_v: int) -> ImageTexture:
	var w := int(size.x) * RES
	var h := int(size.y) * RES
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var cell := 16 * RES
	for ty in range(0, h, cell):
		for tx in range(0, w, cell):
			var v := rng.randf()
			var base: Color = pal[0] if v < 0.5 else (pal[1] if v < 0.8 else pal[2])
			for yy in range(ty, mini(ty + cell, h)):
				for xx in range(tx, mini(tx + cell, w)):
					var m := (_vnoise(xx / 14.0, yy / 14.0, 400, seed_v) - 0.5) * 0.8
					var c := base.lightened(m * 0.25) if m > 0 else base.darkened(-m * 0.35)
					var lx := xx - tx
					var ly := yy - ty
					if lx == 0 or ly == 0:
						c = pal[3]
					elif lx == 1 or ly == 1:
						c = c.lerp(HiRes.LIGHT, 0.06)
					elif lx == cell - 1 or ly == cell - 1:
						c = c.darkened(0.12)
					if HiRes._hash(xx, yy) % 29 == 0:
						c = c.darkened(0.08)
					img.set_pixel(xx, yy, c)
			if rng.randf() < 0.10:      # a crack
				var a := Vector2(tx + 4 + rng.randi() % 20, ty + 4 + rng.randi() % 20)
				stroke(img, a, a + Vector2(rng.randf_range(-12, 12), rng.randf_range(4, 14)), 0.5, 0.5, pal[3])
			if rng.randf() < 0.12:
				blob(img, tx + 6 + rng.randi() % 20, ty + 8 + rng.randi() % 16, 3.0, 2.0, pal[1].lightened(0.1), seed_v, 0.2)
			if rng.randf() < 0.05:   # an old bone
				var bx := tx + 6 + rng.randi() % 16
				var by := ty + 12 + rng.randi() % 12
				rect(img, bx, by, 9, 2, Color("5a5242"))
				rect(img, bx - 1, by - 1, 2, 4, Color("6a6252"))
				rect(img, bx + 8, by - 1, 2, 4, Color("6a6252"))
			if rng.randf() < 0.06:   # an old stain
				blob(img, tx + 8 + rng.randi() % 14, ty + 8 + rng.randi() % 14, 5.0 + rng.randf() * 3.0, 3.0 + rng.randf() * 2.0, Color("2a0c12"), seed_v, 0.0)
	rect(img, 0, 0, w, 16, pal[4])
	rect(img, 0, h - 6, w, 6, pal[4])
	for yy in range(16, 32):      # shadow thrown by the wall
		for xx in w:
			img.set_pixel(xx, yy, img.get_pixel(xx, yy).lerp(Color.BLACK, 0.4 * (1.0 - (yy - 16) / 16.0)))
	return _tex(img)
