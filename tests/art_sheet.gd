extends Node
## Dumps every enemy and the hero, enlarged, into /tmp/shots/art_sheet.png (headless is fine).
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	var kinds: Array = PixelArt.ENEMY_ROWS.keys()
	var sheet := Image.create_empty(1400, 520, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("2a2630"))
	var x := 6
	var y := 6
	for k in kinds:
		var img: Image = PixelArt.enemy(k).get_image()
		img.resize(img.get_width() * 3, img.get_height() * 3, Image.INTERPOLATE_NEAREST)
		if x + img.get_width() > 1390:
			x = 6
			y += 130
		sheet.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(x, y))
		x += img.get_width() + 10
	sheet.save_png("/tmp/shots/art_sheet.png")
	get_tree().quit()
