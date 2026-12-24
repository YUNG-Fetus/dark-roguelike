class_name HiRes
extends RefCounted
## Turns a small letter-drawn sprite into a finer one with four times the pixels
## (twice as many across and down) and real lighting.
##
## What it does, in order:
##   1. Smooths the blocky edges (EPX: diagonals stay diagonal instead of staircasing).
##   2. Thins the black outline from a whole old pixel to a hairline, and tints it
##      with the colour it surrounds so outlines are not flat black.
##   3. Lights every patch of colour from the top left: bright rim on the top and left
##      edges, shadow with a dithered fall-off on the bottom and right edges.
##   4. Adds grain, a gentle darkening toward the feet, cool shadows, warm highlights
##      and slightly muted colours (the dark, dusty look of Loop Hero).
## Nothing here needs any art files: the same code upgrades every sprite in the game.

const RES := 2
const OUTLINE := Color("150f1a")
const LIGHT := Color(1.0, 0.93, 0.78)
const SHADE := Color(0.10, 0.07, 0.22)


static func _opaque(c: Color) -> bool:
	return c.a > 0.5


static func _same(a: Color, b: Color) -> bool:
	if a.a < 0.5 and b.a < 0.5:
		return true
	return a.a >= 0.5 and b.a >= 0.5 and a.is_equal_approx(b)


## EPX / Scale2x: doubles the size and rounds off the staircase corners.
static func epx(src: Image) -> Image:
	var w := src.get_width()
	var h := src.get_height()
	var out := Image.create_empty(w * 2, h * 2, false, Image.FORMAT_RGBA8)
	var none := Color(0, 0, 0, 0)
	for y in h:
		for x in w:
			var p := src.get_pixel(x, y)
			var a := src.get_pixel(x, y - 1) if y > 0 else none
			var b := src.get_pixel(x + 1, y) if x < w - 1 else none
			var c := src.get_pixel(x - 1, y) if x > 0 else none
			var d := src.get_pixel(x, y + 1) if y < h - 1 else none
			var p1 := p
			var p2 := p
			var p3 := p
			var p4 := p
			if _same(c, a) and not _same(c, d) and not _same(a, b):
				p1 = a
			if _same(a, b) and not _same(a, c) and not _same(b, d):
				p2 = b
			if _same(d, c) and not _same(d, b) and not _same(c, a):
				p3 = c
			if _same(b, d) and not _same(b, a) and not _same(d, c):
				p4 = d
			out.set_pixel(x * 2, y * 2, p1)
			out.set_pixel(x * 2 + 1, y * 2, p2)
			out.set_pixel(x * 2, y * 2 + 1, p3)
			out.set_pixel(x * 2 + 1, y * 2 + 1, p4)
	return out


static func _hash(x: int, y: int) -> int:
	var n := (x * 374761393 + y * 668265263) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return n ^ (n >> 16)


## How many pixels (up to cap) you can walk in a direction while staying in the same colour patch.
static func _run(px: PackedColorArray, w: int, h: int, x: int, y: int, dx: int, dy: int, cap: int) -> int:
	var c := px[y * w + x]
	var n := 0
	var cx := x + dx
	var cy := y + dy
	while n < cap and cx >= 0 and cy >= 0 and cx < w and cy < h and _same(px[cy * w + cx], c):
		n += 1
		cx += dx
		cy += dy
	return n


static func enhance(src: Image, grain := 1.0) -> Image:
	var big := epx(src)
	var w := big.get_width()
	var h := big.get_height()
	var px := PackedColorArray()
	px.resize(w * h)
	for y in h:
		for x in w:
			px[y * w + x] = big.get_pixel(x, y)
	var is_line := func(c: Color) -> bool:
		return _opaque(c) and c.is_equal_approx(OUTLINE)

	# --- 1. distance from the empty space around the sprite (Chebyshev, capped) ---
	var dist := PackedInt32Array()
	dist.resize(w * h)
	for i in w * h:
		dist[i] = 0 if not _opaque(px[i]) else 99
	for pass_i in 3:
		for y in h:
			for x in w:
				var i := y * w + x
				if dist[i] == 0:
					continue
				var best := dist[i]
				for oy in range(-1, 2):
					for ox in range(-1, 2):
						var nx := x + ox
						var ny := y + oy
						var dd := 1 if (nx < 0 or ny < 0 or nx >= w or ny >= h) else dist[ny * w + nx] + 1
						best = mini(best, dd)
				dist[i] = best

	# --- 2. thin the outline: the inner half of a two-pixel-thick outline takes the body colour ---
	var thin := px.duplicate()
	for y in h:
		for x in w:
			var i := y * w + x
			if not is_line.call(px[i]) or dist[i] != 2:
				continue
			for o in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1)]:
				var nx: int = x + o.x
				var ny: int = y + o.y
				if nx < 0 or ny < 0 or nx >= w or ny >= h:
					continue
				var n := px[ny * w + nx]
				if _opaque(n) and not is_line.call(n):
					thin[i] = n
					break
	px = thin

	# --- 3. light and shade every patch of colour ---
	var out := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var i := y * w + x
			var c := px[i]
			if not _opaque(c):
				continue
			if is_line.call(c):
				# Outline: take a hint of the colour next to it so the edge is not dead black.
				var near := Color(0, 0, 0, 0)
				for o in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1)]:
					var nx: int = x + o.x
					var ny: int = y + o.y
					if nx >= 0 and ny >= 0 and nx < w and ny < h:
						var n := px[ny * w + nx]
						if _opaque(n) and not is_line.call(n):
							near = n
							break
				var oc := OUTLINE
				if near.a > 0.0:
					oc = OUTLINE.lerp(near.darkened(0.6), 0.45)
				out.set_pixel(x, y, oc)
				continue
			var tl := mini(_run(px, w, h, x, y, -1, 0, 3), _run(px, w, h, x, y, 0, -1, 3))
			var br := mini(_run(px, w, h, x, y, 1, 0, 3), _run(px, w, h, x, y, 0, 1, 3))
			var checker := (x + y) % 2 == 0
			var lit := 0.0
			var dark := 0.0
			if tl == 0:
				lit = 0.26
			elif tl == 1 and checker:
				lit = 0.10
			if br == 0:
				dark = 0.34
			elif br == 1:
				dark = 0.20 if checker else 0.09
			elif br == 2 and checker:
				dark = 0.07
			# Both edges close together = a thin patch: no net shading, so thin limbs do not turn into stripes.
			if tl == 0 and br == 0:
				lit = 0.0
				dark = 0.0
			var shaded := c
			if lit > dark:
				shaded = c.lerp(LIGHT, lit - dark)
			elif dark > lit:
				shaded = c.lerp(SHADE, dark - lit)
			# Grain: a few random lighter and darker specks, steadier than TV static.
			if grain > 0.0:
				var hv := _hash(x, y) % 23
				if hv == 0:
					shaded = shaded.darkened(0.12 * grain)
				elif hv == 1:
					shaded = shaded.lightened(0.09 * grain)
			# The lower body sits in its own shadow.
			shaded = shaded.darkened(0.14 * float(y) / float(h))
			out.set_pixel(x, y, _grade(shaded))
	return out


## The colour look of the whole game: muted, slightly cool in the dark, never pure white.
static func _grade(c: Color) -> Color:
	var gray := c.get_luminance()
	var m := Color(lerpf(gray, c.r, 0.88), lerpf(gray, c.g, 0.88), lerpf(gray, c.b, 0.88), c.a)
	return Color(minf(m.r, 0.97), minf(m.g, 0.97), minf(m.b, 0.97), c.a)


static func whiten(img: Image) -> Image:
	var out := img.duplicate() as Image
	for y in out.get_height():
		for x in out.get_width():
			var c := out.get_pixel(x, y)
			if c.a > 0.0:
				out.set_pixel(x, y, Color(1, 1, 1, c.a))
	return out
