extends GutTest
## Wzrost siły wrogów z rozwojem gry (MapAI.growth / scale_party).

const UNITS := {
	"rozbojnik": { "faction": "bandy", "tier": 1, "upgrades_to": "zbojnik" },
	"zbojnik": { "faction": "bandy", "tier": 2 },
	"watazka": { "faction": "bandy", "tier": 3 },
}
const CFG := { "per_day": 0.01, "free_men": 20, "per_man": 0.012, "per_level": 0.05, "per_fame": 0.002, "max": 2.5,
	"var_min": 0.3, "var_max": 1.3, "size_k": 0.45, "veteran_k": 0.35, "veteran_max": 0.8, "elite_chance_k": 0.3, "elite_tier_k": 1.5 }


func test_growth_rises_and_caps() -> void:
	assert_eq(MapAI.growth(0, 10, 1, 0, CFG), 0.0)
	assert_gt(MapAI.growth(60, 40, 5, 100, CFG), MapAI.growth(10, 15, 1, 0, CFG))
	assert_eq(MapAI.growth(100000, 999, 99, 99999, CFG), 2.5)


func test_scaled_parties_stronger_and_varied() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var sizes := {}
	var total := 0
	for i in 40:
		var d := { "faction": "bandy", "units": { "rozbojnik": 6 } }
		MapAI.scale_party(d, 2.0, UNITS, CFG, rng)
		var n := MapAI.size_of(d)
		total += n
		sizes[n] = true
	assert_gt(float(total) / 40.0, 6.5, "średnio więcej ludzi")
	assert_gt(sizes.size(), 3, "różne wielkości")


func test_no_growth_keeps_party() -> void:
	var d := { "faction": "bandy", "units": { "rozbojnik": 6 } }
	MapAI.scale_party(d, 0.0, UNITS, CFG, RandomNumberGenerator.new())
	assert_eq(d.units, { "rozbojnik": 6 })
