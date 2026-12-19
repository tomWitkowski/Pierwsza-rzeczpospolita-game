class_name MapClock
extends RefCounted
## Upływ czasu na mapie: czas płynie tylko w ruchu. Czysta logika.

const HOURS_PER_DAY := 24.0


## Dodaje dh godzin do (day, hours). Zwraca { day, hours, days_passed }.
static func advance(day: int, hours: float, dh: float) -> Dictionary:
	var total := hours + maxf(dh, 0.0)
	var passed := int(floor(total / HOURS_PER_DAY))
	return { "day": day + passed, "hours": total - passed * HOURS_PER_DAY, "days_passed": passed }


static func format(day: int, hours: float) -> String:
	return "Dzień %d, %02d:00" % [day, int(hours)]


## Ile godzin zajmie przejście ścieżki o danej długości.
static func travel_hours(distance: float, speed_units_per_hour: float) -> float:
	return distance / maxf(speed_units_per_hour, 0.0001)
