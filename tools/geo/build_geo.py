#!/usr/bin/env python3
"""Generator geografii mapy strategicznej (Python 3, tylko stdlib).

Czyta rzeczywiste współrzędne (szer./dł.) z tools/geo/geo_data.py, rzutuje je na układ mapy
(x = wschód, z = południe, 1 jednostka ~ 10 km) i zapisuje:
  - data/map.json     (granice, morza, wyspy, jeziora, rzeki, groble, bagna, lasy, gościńce)
  - data/locations.json (x/z wszystkich miejsc; nowe miejsca dopisuje, istniejące zostawia)

Uruchomienie z katalogu głównego repozytorium:  python3 tools/geo/build_geo.py
Opcje: --check (tylko kontrola, bez zapisu), --preview plik.png (podgląd, wymaga Pillow).
Rzut: równoodległościowy wokół 52°N, Lwów (49.84N 24.03E) = (0.2, 7.3).
"""
import json, math, os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import geo_data as G

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
KM = 11.132            # 111.32 km / 10 km na jednostkę
COS = math.cos(math.radians(52.0))
BOUNDS = {"min_x": -125, "max_x": 105, "min_z": -95, "max_z": 72}


def proj(lat, lon):
	x = (lon - 24.03) * COS * KM + 0.2
	z = (49.84 - lat) * KM + 7.3
	return round(x, 1), round(z, 1)


def poly(pts):
	return [list(proj(a, b)) for a, b in pts]


# --- formatowanie JSON: krótkie tablice liczb w jednej linii ---
def _flat(o):
	if isinstance(o, list):
		return all(isinstance(e, (int, float)) for e in o) or all(isinstance(e, list) and _flat(e) for e in o) and len(json.dumps(o)) < 140
	return False


def fmt(o, ind=0):
	pad = "  " * ind
	if isinstance(o, dict):
		if not o:
			return "{}"
		items = [f'{pad}  {json.dumps(k, ensure_ascii=False)}: {fmt(v, ind + 1)}' for k, v in o.items()]
		return "{\n" + ",\n".join(items) + f"\n{pad}}}"
	if isinstance(o, list):
		if not o:
			return "[]"
		if all(isinstance(e, (int, float)) for e in o):
			return json.dumps(o)
		if all(not isinstance(e, (dict, list)) or (isinstance(e, list) and all(isinstance(q, (int, float, str)) for q in e)) for e in o) and sum(len(json.dumps(e, ensure_ascii=False)) for e in o) < 200:
			return json.dumps(o, ensure_ascii=False)
		items = [f"{pad}  {fmt(e, ind + 1)}" for e in o]
		return "[\n" + ",\n".join(items) + f"\n{pad}]"
	return json.dumps(o, ensure_ascii=False)


def seg_intersect(a, b, c, d):
	def o(p, q, r):
		return (q[0] - p[0]) * (r[1] - p[1]) - (q[1] - p[1]) * (r[0] - p[0])
	return o(a, b, c) * o(a, b, d) < 0 and o(c, d, a) * o(c, d, b) < 0


def self_intersections(pts):
	n = len(pts)
	bad = []
	for i in range(n):
		for j in range(i + 2, n):
			if i == 0 and j == n - 1:
				continue
			if seg_intersect(pts[i], pts[(i + 1) % n], pts[j], pts[(j + 1) % n]):
				bad.append((i, j))
	return bad


def point_in_poly(p, pts):
	x, y = p
	inside = False
	n = len(pts)
	for i in range(n):
		a, b = pts[i], pts[(i + 1) % n]
		if (a[1] > y) != (b[1] > y) and x < a[0] + (y - a[1]) / (b[1] - a[1]) * (b[0] - a[0]):
			inside = not inside
	return inside


def dist_seg(p, a, b):
	ax, ay = a; bx, by = b; px, py = p
	dx, dy = bx - ax, by - ay
	t = 0 if dx == dy == 0 else max(0, min(1, ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy)))
	return math.hypot(px - ax - t * dx, py - ay - t * dy)


def edge_dist(p, pts):
	return min(dist_seg(p, pts[i], pts[(i + 1) % len(pts)]) for i in range(len(pts)))


def build():
	seas = [poly(G.BALTIC), poly(G.BLACK)]
	isles = [poly(v) for v in G.ISLES.values()]
	lakes = [poly(v) for v in G.LAKES.values()]
	marshes = [poly(v) for v in G.MARSHES.values()]
	causeways = {}
	cw_list = []
	for name, pts in G.CAUSEWAYS.items():
		line = poly(pts)
		causeways[name] = line
		cw_list.append({"name": name, "width": 3.2, "points": line})
	rivers = [{"name": n, "width": w, "points": poly(p)} for n, w, p in G.RIVERS]
	zones = []
	for _n, lat, lon, r, k in G.FOREST_ZONES:
		x, z = proj(lat, lon)
		zones.append([x, z, round(r * KM, 1), k])
	links = []
	for link in G.ROADS:
		out = []
		for e in link:
			if isinstance(e, str):
				out.append(e)
			elif e[0] == "cw":
				out.extend(causeways[e[1]])
			else:
				out.append(list(proj(*e)))
		links.append(out)
	return seas, isles, lakes, marshes, cw_list, rivers, zones, links


def write_map(path):
	seas, isles, lakes, marshes, cws, rivers, zones, links = build()
	with open(path, encoding="utf-8") as f:
		old = json.load(f)
	roads = old.get("roads", {})
	data = {
		"version": 2,
		"_comment": "Geografia mapy strategicznej w jednostkach mapy (x = wschód, z = południe), 1 jednostka ~ 10 km. WYGENEROWANE przez tools/geo/build_geo.py z dane geograficznych (tools/geo/geo_data.py): nie edytuj ręcznie. Ląd = cała mapa minus morza i jeziora plus wyspy i groble.",
		"bounds": BOUNDS,
		"camera": {"max_distance": 135.0},
		"terrain": {"flat_from_z": -30, "flat_span": 25, "flat_mult": 0.35, "cold_from_z": -20, "cold_to_z": -75,
			"steppe_from_z": -2, "pine_north_z": -30, "battle_steppe_from_z": 22},
		"seas": seas,
		"isles": isles,
		"lakes": lakes,
		"marshes": marshes,
		"causeways": cws,
		"rivers": rivers,
		"forests": {
			"seed": 1648, "clusters": 85, "trees_per_cluster": [6, 18], "cluster_radius": [1.2, 3.2],
			"north_bias": 0.85, "keep_away_from_locations": 3.0,
			"zones": zones, "zone_radius": [1.0, 2.6],
		},
		"roads": {
			"_comment": "Gościńce między miejscowościami: id miejsc i punkty [x, z]. Na drodze oddział idzie szybciej (speed_mult).",
			"speed_mult": roads.get("speed_mult", 1.35), "width": roads.get("width", 0.5), "near": roads.get("near", 0.9),
			"links": links,
		},
	}
	with open(path, "w", encoding="utf-8") as f:
		f.write(fmt(data) + "\n")
	return data


def write_locations(path):
	with open(path, encoding="utf-8") as f:
		data = json.load(f)
	data["_comment"] = "Pozycje liczone z szerokości i długości geograficznej przez tools/geo/build_geo.py (x = (dł. - 24.03) * cos52° * 11.132 + 0.2; z = (49.84 - szer.) * 11.132 + 7.3); 1 jednostka mapy ~ 10 km."
	locs = data["locations"]
	by_id = {l["id"]: l for l in locs}
	for lid, (lat, lon) in G.LATLON.items():
		x, z = proj(lat, lon)
		by_id[lid]["x"], by_id[lid]["z"] = x, z
	for lid, name, typ, fac, lat, lon in G.NEW_LOCATIONS:
		x, z = proj(lat, lon)
		if lid in by_id:
			by_id[lid].update({"x": x, "z": z})
		else:
			e = {"id": lid, "name": name, "type": typ, "faction": fac, "x": x, "z": z}
			locs.append(e)
			by_id[lid] = e
	with open(path, "w", encoding="utf-8") as f:
		f.write('{\n  "version": 1,\n  "_comment": %s,\n  "locations": [\n' % json.dumps(data["_comment"], ensure_ascii=False))
		f.write(",\n".join("    " + json.dumps(l, ensure_ascii=False) for l in locs))
		f.write("\n  ]\n}\n")
	return locs


def check(locs, seas, isles, lakes):
	ok = True
	for s in seas:
		bad = self_intersections(s)
		if bad:
			print("UWAGA: wielokąt morza przecina się:", bad[:5]); ok = False
	for l in locs:
		p = (l["x"], l["z"])
		wet = any(point_in_poly(p, s) for s in seas + lakes) and not any(point_in_poly(p, i) for i in isles)
		if wet:
			print("W WODZIE:", l["id"]); ok = False; continue
		d = min(edge_dist(p, s) for s in seas + lakes)
		if d < 1.6 and not any(point_in_poly(p, i) for i in isles):
			print("przy brzegu (%.1f):" % d, l["id"]); ok = False
		for i in isles:
			if point_in_poly(p, i) and edge_dist(p, i) < 1.6:
				print("przy brzegu wyspy (%.1f):" % edge_dist(p, i), l["id"])
	return ok


def preview(path, data, locs):
	from PIL import Image, ImageDraw
	S = 5
	b = BOUNDS
	W, H = (b["max_x"] - b["min_x"] + 80) * S, (b["max_z"] - b["min_z"] + 80) * S
	img = Image.new("RGB", (int(W), int(H)), (110, 150, 90))
	d = ImageDraw.Draw(img)
	def T(p):
		return ((p[0] - b["min_x"] + 40) * S, (p[1] - b["min_z"] + 40) * S)
	for s in data["seas"] + data["lakes"]:
		d.polygon([T(p) for p in s], fill=(60, 110, 170))
	for s in data["isles"]:
		d.polygon([T(p) for p in s], fill=(110, 150, 90))
	for s in data["marshes"]:
		d.polygon([T(p) for p in s], outline=(60, 90, 40))
	for r in data["rivers"]:
		d.line([T(p) for p in r["points"]], fill=(90, 150, 220), width=2)
	for c in data["causeways"]:
		d.line([T(p) for p in c["points"]], fill=(150, 110, 60), width=4)
	for l in data["roads"]["links"]:
		pts = []
		for e in l:
			if isinstance(e, str):
				q = next(x for x in locs if x["id"] == e); pts.append(T((q["x"], q["z"])))
			else:
				pts.append(T(e))
		d.line(pts, fill=(200, 170, 90), width=1)
	for l in locs:
		x, y = T((l["x"], l["z"]))
		d.ellipse((x - 3, y - 3, x + 3, y + 3), fill=(200, 30, 30))
		d.text((x + 4, y - 4), l["name"], fill=(0, 0, 0))
	d.rectangle((T((b["min_x"], b["min_z"])), T((b["max_x"], b["max_z"]))), outline=(255, 255, 0))
	img.save(path)


def main():
	args = sys.argv[1:]
	map_path = os.path.join(ROOT, "data", "map.json")
	loc_path = os.path.join(ROOT, "data", "locations.json")
	if "--check" in args:
		data = json.load(open(map_path, encoding="utf-8"))
		locs = json.load(open(loc_path, encoding="utf-8"))["locations"]
	else:
		data = write_map(map_path)
		locs = write_locations(loc_path)
	ok = check(locs, data["seas"], data["isles"], data["lakes"])
	print("miejsc: %d, rzek: %d, dróg: %d, kontrola: %s" % (len(locs), len(data["rivers"]), len(data["roads"]["links"]), "OK" if ok else "UWAGI"))
	if "--preview" in args:
		preview(args[args.index("--preview") + 1], data, locs)


if __name__ == "__main__":
	main()
