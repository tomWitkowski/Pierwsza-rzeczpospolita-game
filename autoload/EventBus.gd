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

# --- kariera (logic/Career.gd) ---
## Awans: rank = nowy numer rangi; pokazuje uroczystość awansu.
signal career_promoted(rank: int, rank_name: String)
## Patron wezwał do wojska: summons = { kind, loc, deadline, ... }.
signal career_summons(summons: Dictionary)
## Napad na lenno gracza.
signal career_fief_raided(loc_id: String)

# --- oblężenia (logic/SiegeRules.gd) ---
## Miasto zmieniło właściciela po oblężeniu; by_player = zdobył je gracz (szturm albo poddanie).
signal town_captured(loc_id: String, by_player: bool)

## Walka bohatera (logic/HeroCombat.gd, BattleSim): trafienie wroga przez bohatera.
## kind: "lance", "saber", "shot", "trample". target_pos w świecie 3D (x, wysokość, y).
signal hero_hit(target_pos: Vector3, damage: float, killed: bool, kind: String)
## Bohater (albo jego koń) oberwał.
signal hero_hurt(damage: float)
## Kopia pękła po uderzeniu; bohater sam sięga po szablę.
signal hero_lance_broke
## Koń bohatera padł – dalej walczy pieszo.
signal hero_unhorsed
## Pojedynek przed bitwą: wyzwanie przyjęte / koniec (won = bohater zwyciężył).
signal duel_started(enemy_name: String)
signal duel_finished(won: bool)

## Kampania 1648-51: w gs.campaign.pending czeka nowa karta rozdziału/oferta/zakończenie (ChapterCard ją pokaże).
signal chapter_card_queued
