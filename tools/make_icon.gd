extends SceneTree
## Generuje res://icon.png (512x512): biało-czerwona chorągiew z jaskółczym ogonem.
## godot --headless --path . -s tools/make_icon.gd

func _initialize() -> void:
	var n := 512
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var bg := Color("5e1219")
	var gold := Color("d9b45a")
	var white := Color("f2ece0")
	var red := Color("c8222f")
	var pole := Color("6b4a2b")
	for y in n:
		for x in n:
			var c := bg.lerp(Color("2a0a0e"), float(y) / n * 0.6)
			# drzewce
			if x >= 112 and x < 130 and y >= 70 and y < 460:
				c = pole
			# kula na szczycie
			if Vector2(x, y).distance_to(Vector2(121, 62)) < 20:
				c = gold
			# płat: 130..440 w poziomie, 90..330 w pionie, z falą i wcięciem
			var fx := float(x - 130) / 310.0
			if fx >= 0.0 and fx <= 1.0:
				var wave := sin(fx * 5.0) * 10.0 * fx
				var top := 90.0 + wave
				var bottom := 330.0 + wave
				var mid := (top + bottom) * 0.5
				var notch_depth := 70.0
				var cut := absf(y - mid) < (fx * 310.0 - (310.0 - notch_depth)) * (120.0 / notch_depth)
				if y >= top and y < bottom and not cut:
					c = white if y < mid else red
			img.set_pixel(x, y, c)
	img.save_png("res://icon.png")
	print("zapisano icon.png")
	quit()
