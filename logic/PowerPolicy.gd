class_name PowerPolicy
extends RefCounted
## Czysta logika oszczędzania baterii: z kontekstu gry wylicza limit klatek
## i tryb niskiego poboru procesora. Liczby pochodzą z data/power.json.

const DEFAULTS := {
	"fps_smooth": 60, "fps_saver": 30, "fps_idle_map": 15, "fps_modal": 20,
	"fps_background": 5, "fps_menu": 30, "low_proc_sleep_usec": 33000,
	"input_wake_s": 0.6, "notify_wake_s": 3.0, "poll_interval_s": 0.2,
	"scale_3d_high": 0.85, "scale_3d_low": 0.65, "msaa_high": 1,
}


static func cfg_value(cfg: Dictionary, key: String):
	return cfg.get(key, DEFAULTS[key])


## Preferowany limit "pełnej" płynności: 30 (oszczędnie) albo 60.
static func pref_fps(cfg: Dictionary, smooth: bool) -> int:
	return int(cfg_value(cfg, "fps_smooth" if smooth else "fps_saver"))


## ctx: { scene: "map"|"battle"|"menu"|"other", background: bool, modal: bool,
##        busy: bool (coś się rusza / niedawny dotyk / animacja), smooth: bool }
## Zwraca { fps: int (0 = bez limitu), low_proc: bool }.
static func decide(ctx: Dictionary, cfg: Dictionary) -> Dictionary:
	if ctx.get("background", false):
		return { "fps": int(cfg_value(cfg, "fps_background")), "low_proc": true }
	var pref := pref_fps(cfg, ctx.get("smooth", false))
	var busy: bool = ctx.get("busy", false)
	match String(ctx.get("scene", "other")):
		"battle":
			if ctx.get("modal", false) and not busy:
				return { "fps": int(cfg_value(cfg, "fps_modal")), "low_proc": true }
			return { "fps": pref, "low_proc": false }
		"map":
			if busy:
				return { "fps": pref, "low_proc": false }
			if ctx.get("modal", false):
				return { "fps": int(cfg_value(cfg, "fps_modal")), "low_proc": true }
			return { "fps": mini(int(cfg_value(cfg, "fps_idle_map")), pref), "low_proc": false }
		"menu":
			return { "fps": mini(int(cfg_value(cfg, "fps_menu")), pref), "low_proc": false }
	return { "fps": mini(int(cfg_value(cfg, "fps_menu")), pref), "low_proc": false }


## Czy minął czas "budzenia" (po wake()): now i until w sekundach.
static func is_awake(now: float, until: float) -> bool:
	return now < until


## Skalowanie 3D dla mapy zależnie od jakości.
static func scale_3d(cfg: Dictionary, quality: String) -> float:
	return float(cfg_value(cfg, "scale_3d_low" if quality == "low" else "scale_3d_high"))
