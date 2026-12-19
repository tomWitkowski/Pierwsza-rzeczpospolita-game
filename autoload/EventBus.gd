extends Node
## Globalna szyna zdarzeń. Systemy nie znają się nawzajem,
## tylko emitują i nasłuchują sygnałów zdefiniowanych tutaj.

signal new_game_started
signal game_loaded(slot: String)
signal game_saved(slot: String)

signal day_passed(day: int)
signal gold_changed(gold: int)
signal food_changed(food: float)
signal party_changed
signal morale_changed(morale: int)

## Komunikat dla gracza (toast na mapie). kind: info, good, warn, bad
signal notify(text: String, kind: String)

signal location_entered(location_id: String)
signal location_left(location_id: String)
