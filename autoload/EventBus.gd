extends Node
## Globalna szyna zdarzeń. Systemy nie znają się nawzajem,
## tylko emitują i nasłuchują sygnałów zdefiniowanych tutaj.

signal new_game_started
signal game_loaded(slot: String)
signal game_saved(slot: String)

signal day_passed(day: int)
## Upłynęło dh godzin gry (ruch oddziału, postój). Na tym chodzą bandy na mapie.
signal time_advanced(dh: float)
signal gold_changed(gold: int)
signal food_changed(food: float)
signal party_changed
signal morale_changed(morale: int)

## Komunikat dla gracza (toast na mapie). kind: info, good, warn, bad
signal notify(text: String, kind: String)

## Kontekstowa podpowiedź (id z logic/Hints.gd), pokazywana jednorazowo przez HintBanner.
signal hint_trigger(id: String)

## Wieść z kroniki (wydarzenie albo upadek miasta): { day, title, text, kicker, kind }.
signal chronicle_event(entry: Dictionary)

signal location_entered(location_id: String)
signal location_left(location_id: String)

## Koniec bitwy (ręcznej lub rozstrzygniętej szybko); raport z BattleOutcome.
signal battle_finished(report: Dictionary)
