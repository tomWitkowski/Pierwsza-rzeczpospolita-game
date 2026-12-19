class_name TerrainField
extends RefCounted
## Pole terenu mapy strategicznej: maska lądu i rzek (tekstura dla shaderów)
## oraz siatka wysokości (wzgórza, łagodne wybrzeże, koryta rzek poniżej wody).
## Woda leży na wysokości WATER_LEVEL; linię brzegu rysuje shader wody z gładkiej maski,
## więc zygzak z przecięcia siatki z wodą jest pod przezroczystym brzegiem niewidoczny. Wynik jest buforowany, bo menu i mapa go dzielą.

const MARGIN := 40.0          # obszar poza grywalną mapą (tło)
const MASK_RES := 3.0         # piksele maski na jednostkę mapy
const GRID := 1.0             # rozmiar komórki siatki wysokości
const WATER_LEVEL := 0.25
const SEA_FLOOR := -1.3
const RIVER_BED := 0.02
const HILL_AMP := 1.1
const LAND_BASE := 0.32
const STEPPE_FROM_Z := -2.0   # domyślnie: od tej szerokości (z) ziemia robi się płaska jak step; nadpisuje map.json terrain.steppe_from_z

static var _cache: TerrainField

var geo: MapGeo
var origin := Vector2.ZERO    # (x, z) lewego górnego rogu obszaru
var extent := Vector2.ZERO    # rozmiar obszaru w jednostkach
var mask: Image               # R = ląd, G = rzeka, B = bagno (wygładzone)
var mask_texture: ImageTexture
var nx := 0                   # liczba wierzchołków siatki w x
var nz := 0
var heights := PackedFloat32Array()
var _noise: FastNoiseLite
var _detail: FastNoiseLite


static func shared(p_geo: MapGeo, locations: Array) -> TerrainField:
	if _cache == null or _cache.geo.coastline != p_geo.coastline or _cache.geo.seas != p_geo.seas or _cache.geo.min_z != p_geo.min_z \
			or _cache.geo.max_z != p_geo.max_z or _cache.geo.min_x != p_geo.min_x or _cache.geo.max_x != p_geo.max_x or _cache.geo.isles != p_geo.isles:
		_cache = TerrainField.new(p_geo, locations)
	return _cache


func _init(p_geo: MapGeo, locations: Array) -> void:
	geo = p_geo
	origin = Vector2(geo.min_x - MARGIN, geo.min_z - MARGIN)
	extent = Vector2(geo.max_x - geo.min_x + MARGIN * 2.0, geo.max_z - geo.min_z + MARGIN * 2.0)
	_noise = FastNoiseLite.new()
	_noise.seed = 1648
	_noise.frequency = 0.045
	_noise.fractal_octaves = 3
	_detail = FastNoiseLite.new()
	_detail.seed = 77
	_detail.frequency = 0.22
	_build_mask(locations)
	_build_heights()


# --- maska ---

func _build_mask(locations: Array) -> void:
	var w := int(extent.x * MASK_RES)
	var h := int(extent.y * MASK_RES)
	var land := PackedByteArray()
	land.resize(w * h)
	if geo.coastline.is_empty():
		land.fill(255)
	else:
		for px in w:
			var x := origin.x + (px + 0.5) / MASK_RES
			var rows := clampi(int(floor((geo.coast_z(x) - origin.y) * MASK_RES - 0.5)) + 1, 0, h)
			for pz in rows:
				land[pz * w + px] = 255
	for poly in geo.peninsulas:
		_fill_polygon(land, w, h, poly, 255)
	for poly in geo.seas:
		_fill_polygon(land, w, h, poly, 0)
	for poly in geo.isles:
		_fill_polygon(land, w, h, poly, 255)
	var land_img := Image.create_from_data(w, h, false, Image.FORMAT_L8, land)
	_blur(land_img, 4)
	if not geo.causeways.is_empty():
		var bytes := land_img.get_data()
		_stamp_causeways(bytes, w, h)
		land_img = Image.create_from_data(w, h, false, Image.FORMAT_L8, bytes)

	var river := PackedByteArray()
	river.resize(w * h)
	var keep_out: Array[Vector2] = []
	for l in locations:
		keep_out.append(Vector2(l.x, l.z))
	for r in geo.rivers:
		var pts: PackedVector2Array = r.points
		for i in range(1, pts.size()):
			var a := pts[i - 1]
			var b := pts[i]
			var widen := lerpf(0.75, 1.35, float(i) / pts.size())
			var rad: float = r.width * 0.5 * widen + 0.5
			var soft := 0.9  # szerokość miękkiego brzegu w jednostkach mapy
			var reach := rad + soft
			var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2(reach, reach)
			var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2(reach, reach)
			for pz in range(maxi(0, int((lo.y - origin.y) * MASK_RES)), mini(h, int((hi.y - origin.y) * MASK_RES) + 1)):
				for px in range(maxi(0, int((lo.x - origin.x) * MASK_RES)), mini(w, int((hi.x - origin.x) * MASK_RES) + 1)):
					var p := origin + (Vector2(px, pz) + Vector2(0.5, 0.5)) / MASK_RES
					var d := Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p)
					if d > reach:
						continue
					# pod miejscami rzeka łagodnie zanika (miasto stoi na brzegu / moście)
					var fade := _fade_near(p, keep_out, 1.2, 2.8)
					var v := int(255.0 * (1.0 - smoothstep(rad - soft, reach, d)) * fade)
					var k := pz * w + px
					if v > river[k]:
						river[k] = v
	var river_img := Image.create_from_data(w, h, false, Image.FORMAT_L8, river)
	var marsh := PackedByteArray()
	marsh.resize(w * h)
	for poly in geo.marshes:
		_fill_polygon(marsh, w, h, poly, 255)
	var marsh_img := Image.create_from_data(w, h, false, Image.FORMAT_L8, marsh)
	if not geo.marshes.is_empty():
		_blur(marsh_img, 8)

	var rgba := PackedByteArray()
	rgba.resize(w * h * 4)
	var ld := land_img.get_data()
	var rd := river_img.get_data()
	var md := marsh_img.get_data()
	for i in w * h:
		rgba[i * 4] = ld[i]
		rgba[i * 4 + 1] = rd[i]
		rgba[i * 4 + 2] = md[i]
		rgba[i * 4 + 3] = 255
	mask = Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, rgba)
	mask_texture = ImageTexture.create_from_image(mask)


## Wypełnia wielokąt (współrzędne mapy) wartością v, wierszami (szybciej niż test punktu na piksel).
func _fill_polygon(buf: PackedByteArray, w: int, h: int, poly: PackedVector2Array, v: int) -> void:
	var lo := INF
	var hi := -INF
	for p in poly:
		lo = minf(lo, p.y)
		hi = maxf(hi, p.y)
	var pz0 := maxi(0, int(floor((lo - origin.y) * MASK_RES - 0.5)))
	var pz1 := mini(h - 1, int(ceil((hi - origin.y) * MASK_RES - 0.5)))
	var xs: Array[float] = []
	for pz in range(pz0, pz1 + 1):
		var z := origin.y + (pz + 0.5) / MASK_RES
		xs.clear()
		var n := poly.size()
		for i in n:
			var a := poly[i]
			var c := poly[(i + 1) % n]
			if (a.y <= z) != (c.y <= z):
				xs.append(a.x + (z - a.y) / (c.y - a.y) * (c.x - a.x))
		xs.sort()
		for k in range(0, xs.size() - 1, 2):
			var px0 := maxi(0, int(ceil((xs[k] - origin.x) * MASK_RES - 0.5)))
			var px1 := mini(w - 1, int(floor((xs[k + 1] - origin.x) * MASK_RES - 0.5)))
			for px in range(px0, px1 + 1):
				buf[pz * w + px] = v


## Groble i brody: pas lądu o miękkim brzegu, nanoszony po rozmyciu maski (inaczej by zanikł).
func _stamp_causeways(buf: PackedByteArray, w: int, h: int) -> void:
	for c in geo.causeways:
		var pts: PackedVector2Array = c.points
		var hw: float = c.width * 0.5
		for i in range(1, pts.size()):
			var a := pts[i - 1]
			var b := pts[i]
			var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2(hw + 1.0, hw + 1.0)
			var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2(hw + 1.0, hw + 1.0)
			for pz in range(maxi(0, int((lo.y - origin.y) * MASK_RES)), mini(h, int((hi.y - origin.y) * MASK_RES) + 1)):
				for px in range(maxi(0, int((lo.x - origin.x) * MASK_RES)), mini(w, int((hi.x - origin.x) * MASK_RES) + 1)):
					var p := origin + (Vector2(px, pz) + Vector2(0.5, 0.5)) / MASK_RES
					var d := Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p)
					var v := int(255.0 * (1.0 - smoothstep(hw - 0.3, hw + 0.5, d)))
					var k := pz * w + px
					if v > buf[k]:
						buf[k] = v


static func _blur(img: Image, factor: int) -> void:
	var w := img.get_width()
	var h := img.get_height()
	img.resize(maxi(1, w / factor), maxi(1, h / factor), Image.INTERPOLATE_BILINEAR)
	img.resize(w, h, Image.INTERPOLATE_CUBIC)


static func _fade_near(p: Vector2, pts: Array[Vector2], inner: float, outer: float) -> float:
	var f := 1.0
	for q in pts:
		var d := p.distance_to(q)
		if d < outer:
			f = minf(f, smoothstep(inner, outer, d))
	return f


static func _near(p: Vector2, pts: Array[Vector2], d: float) -> bool:
	for q in pts:
		if p.distance_squared_to(q) < d * d:
			return true
	return false


## Wartości maski (ląd, rzeka) w punkcie mapy, 0..1, z interpolacją dwuliniową.
func sample_mask(x: float, z: float) -> Vector2:
	var c := _sample_rgb(x, z)
	return Vector2(c.r, c.g)


## Stopień podmokłości (0..1) w punkcie mapy.
func marsh_at(x: float, z: float) -> float:
	return _sample_rgb(x, z).b


func _sample_rgb(x: float, z: float) -> Color:
	var u := (x - origin.x) * MASK_RES - 0.5
	var v := (z - origin.y) * MASK_RES - 0.5
	var w := mask.get_width()
	var h := mask.get_height()
	var x0 := clampi(int(floor(u)), 0, w - 1)
	var y0 := clampi(int(floor(v)), 0, h - 1)
	var x1 := mini(x0 + 1, w - 1)
	var y1 := mini(y0 + 1, h - 1)
	var fx := clampf(u - floor(u), 0.0, 1.0)
	var fy := clampf(v - floor(v), 0.0, 1.0)
	var c00 := mask.get_pixel(x0, y0)
	var c10 := mask.get_pixel(x1, y0)
	var c01 := mask.get_pixel(x0, y1)
	var c11 := mask.get_pixel(x1, y1)
	var top := c00.lerp(c10, fx)
	var bot := c01.lerp(c11, fx)
	return top.lerp(bot, fy)


# --- wysokości ---

func _build_heights() -> void:
	nx = int(extent.x / GRID) + 1
	nz = int(extent.y / GRID) + 1
	heights.resize(nx * nz)
	for iz in nz:
		for ix in nx:
			var x := origin.x + ix * GRID
			var z := origin.y + iz * GRID
			heights[iz * nx + ix] = _raw_height(x, z)


func _raw_height(x: float, z: float) -> float:
	var m := sample_mask(x, z)
	# więcej wzgórz na północy i w Podolu, płaski step na południu
	var tc: Dictionary = geo.terrain
	var steppe_z := float(tc.get("steppe_from_z", STEPPE_FROM_Z))
	var t := clampf((z - steppe_z) / (geo.max_z - steppe_z), 0.0, 1.0)
	var hilly := lerpf(1.0, 0.35, t)
	# pobrzeże i Dania są płaskie
	var flat_z := float(tc.get("flat_from_z", -22.0))
	var flat_k := clampf((flat_z - z) / maxf(float(tc.get("flat_span", 30.0)), 1.0), 0.0, 1.0)
	hilly *= lerpf(1.0, float(tc.get("flat_mult", 0.35)), flat_k)
	var hills := (_noise.get_noise_2d(x, z) * 0.5 + 0.5)
	hills = hills * hills * HILL_AMP * hilly + _detail.get_noise_2d(x, z) * 0.06
	var land_h := LAND_BASE + maxf(hills, 0.0)
	# dno opada łagodnie od brzegu; skarpa brzegowa jest niska (ok. 0.3),
	# więc schodki siatki nie rzucają się w oczy
	var shelf := lerpf(SEA_FLOOR, 0.02, smoothstep(0.08, 0.45, m.x))
	var h := lerpf(shelf, land_h, smoothstep(0.55, 0.8, m.x))
	return lerpf(h, RIVER_BED, smoothstep(0.04, 0.22, m.y))


## Wysokość terenu w punkcie (zgodna z siatką, którą widać na ekranie).
func height_at(x: float, z: float) -> float:
	var u := clampf((x - origin.x) / GRID, 0.0, nx - 1.001)
	var v := clampf((z - origin.y) / GRID, 0.0, nz - 1.001)
	var ix := int(u)
	var iz := int(v)
	var fx := u - ix
	var fz := v - iz
	var h00 := heights[iz * nx + ix]
	var h10 := heights[iz * nx + ix + 1]
	var h01 := heights[(iz + 1) * nx + ix]
	var h11 := heights[(iz + 1) * nx + ix + 1]
	# przekątne komórek na przemian (szachownica), jak w build_mesh()
	if (ix + iz) % 2 == 0:
		if fx >= fz:
			return h00 + (h10 - h00) * fx + (h11 - h10) * fz
		return h00 + (h11 - h01) * fx + (h01 - h00) * fz
	if fx + fz <= 1.0:
		return h00 + (h10 - h00) * fx + (h01 - h00) * fz
	return h11 + (h01 - h11) * (1.0 - fx) + (h10 - h11) * (1.0 - fz)


func is_dry(x: float, z: float) -> bool:
	var m := sample_mask(x, z)
	return m.x > 0.8 and m.y < 0.04 and height_at(x, z) > WATER_LEVEL + 0.05


## Siatka terenu: wierzchołki, normalne, UV = współrzędne świata (x, z).
func build_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	verts.resize(nx * nz)
	normals.resize(nx * nz)
	uvs.resize(nx * nz)
	for iz in nz:
		for ix in nx:
			var i := iz * nx + ix
			var x := origin.x + ix * GRID
			var z := origin.y + iz * GRID
			verts[i] = Vector3(x, heights[i], z)
			var hl := heights[iz * nx + maxi(ix - 1, 0)]
			var hr := heights[iz * nx + mini(ix + 1, nx - 1)]
			var hu := heights[maxi(iz - 1, 0) * nx + ix]
			var hd := heights[mini(iz + 1, nz - 1) * nx + ix]
			normals[i] = Vector3(hl - hr, 2.0 * GRID, hu - hd).normalized()
			uvs[i] = Vector2(x, z)
	var idx := PackedInt32Array()
	idx.resize((nx - 1) * (nz - 1) * 6)
	var k := 0
	for iz in nz - 1:
		for ix in nx - 1:
			var a := iz * nx + ix
			var b := a + 1
			var c := a + nx
			var d := c + 1
			if (ix + iz) % 2 == 0:
				idx[k] = a; idx[k + 1] = b; idx[k + 2] = d
				idx[k + 3] = a; idx[k + 4] = d; idx[k + 5] = c
			else:
				idx[k] = a; idx[k + 1] = b; idx[k + 2] = c
				idx[k + 3] = b; idx[k + 4] = d; idx[k + 5] = c
			k += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
