"""Dane geograficzne (przybliżone, ręcznie wpisane) dla tools/geo/build_geo.py.

Wszystkie współrzędne to (szerokość, długość) w stopniach. Dokładność ok. 10-20 km.
Wielokąty wody ("SEAS") wycinają ląd; "ISLES" dodają wyspy z powrotem; "LAKES" to jeziora.
"""

# --- Morza: jeden wielokąt Bałtyku z Morzem Północnym i drugi: Morze Czarne z Azowskim ---
BALTIC = [
	# daleka północny zachód (poza mapą), potem wybrzeże Norwegii na wschód
	(62.5, -2.0), (62.5, 4.8), (60.0, 5.0), (59.3, 5.35), (58.97, 5.6), (58.5, 5.9), (58.3, 6.6), (58.0, 7.05),
	(58.05, 7.6), (58.15, 8.1), (58.45, 8.7), (58.85, 9.35), (59.0, 10.0), (59.05, 10.6), (59.0, 11.1),
	# wybrzeże Szwecji na południe (Kattegat, Sund), potem Skania i Bałtyk
	(58.6, 11.15), (58.3, 11.35), (57.95, 11.6), (57.7, 11.9), (57.1, 12.2), (56.65, 12.85), (56.3, 12.45),
	(56.04, 12.72), (55.87, 12.85), (55.6, 13.0), (55.38, 12.85), (55.37, 13.15), (55.42, 13.82), (55.55, 14.35),
	(55.9, 14.3), (56.17, 14.85), (56.16, 15.6), (56.3, 16.0), (56.66, 16.37), (57.1, 16.45), (57.75, 16.65),
	(58.2, 16.7), (58.6, 16.85), (59.1, 17.9), (59.3, 18.8), (59.9, 19.0), (61.0, 17.5),
	# Zatoka Botnicka -> Finlandia, Zatoka Fińska
	(61.2, 21.4), (60.5, 21.3), (60.45, 22.25), (59.82, 23.0), (60.0, 24.4), (60.2, 25.0), (60.47, 26.9),
	(60.7, 28.7), (60.1, 29.7), (59.95, 30.3), (59.6, 28.9), (59.47, 28.0), (59.45, 26.5), (59.45, 25.0),
	(59.35, 24.0), (59.0, 23.5), (58.57, 23.5), (58.4, 24.2), (58.38, 24.5),
	# Zatoka Ryska
	(57.9, 24.35), (57.5, 24.35), (57.15, 24.3), (57.02, 24.05), (56.95, 23.7), (57.1, 23.5), (57.2, 23.2),
	(57.5, 22.85), (57.76, 22.6), (57.4, 21.55), (56.9, 21.2), (56.5, 21.0), (56.0, 21.05), (55.72, 21.08),
	# Mierzeja Kurońska (po stronie morza), Sambia, Mierzeja Wiślana
	(55.5, 21.0), (55.3, 20.95), (55.15, 20.8), (54.95, 20.45), (54.96, 20.1), (54.97, 19.95), (54.85, 19.9),
	(54.7, 19.9), (54.66, 19.9), (54.62, 19.82), (54.52, 19.62), (54.44, 19.35), (54.36, 19.0),
	# Zatoka Gdańska, wybrzeże Pomorza, Meklemburgia
	(54.4, 18.75), (54.5, 18.55), (54.62, 18.48), (54.75, 18.4), (54.83, 18.33), (54.8, 17.9), (54.76, 17.55),
	(54.58, 16.85), (54.43, 16.4), (54.27, 16.07), (54.18, 15.57), (54.08, 15.0), (54.03, 14.75), (53.93, 14.3),
	(54.05, 13.9), (54.15, 13.8), (54.3, 13.75), (54.5, 13.65), (54.68, 13.43), (54.55, 13.1), (54.43, 12.9),
	(54.4, 12.5), (54.18, 12.09), (54.15, 11.75), (53.98, 11.2), (53.96, 10.87), (54.1, 10.8), (54.37, 10.98),
	(54.5, 10.6), (54.45, 10.2), (54.47, 9.85), (54.67, 10.04), (54.85, 9.9),
	# Jutlandia: wschodni brzeg na północ (Mały Bełt, Kattegat), Skagen, zachodni brzeg na południe
	(55.1, 9.75), (55.25, 9.78), (55.35, 9.7), (55.45, 9.62), (55.55, 9.62), (55.62, 9.7), (55.72, 10.02),
	(55.9, 10.25), (56.12, 10.3), (56.2, 10.65), (56.4, 10.93), (56.5, 10.9), (56.6, 10.55), (56.75, 10.6),
	(56.95, 10.35), (57.2, 10.5), (57.44, 10.55), (57.6, 10.55), (57.75, 10.63), (57.72, 10.4), (57.62, 10.0),
	(57.45, 9.75), (57.25, 9.45), (57.12, 8.6), (56.95, 8.3), (56.7, 8.2), (56.4, 8.1), (56.0, 8.12),
	(55.6, 8.08), (55.45, 8.35), (55.3, 8.55), (55.1, 8.5), (54.95, 8.65), (54.5, 8.85), (54.3, 8.65),
	(54.15, 8.85), (53.95, 8.85), (53.87, 8.7), (53.6, 8.2), (53.4, 7.3), (53.55, 6.8), (53.45, 6.0),
	(53.4, 5.5), (53.0, 4.7),
	# wybrzeże Niderlandów i Flandrii (Teksel, Holandia, Zelandia), dalej Kanał La Manche aż poza mapę
	(52.95, 4.6), (52.6, 4.55), (52.35, 4.5), (52.1, 4.2), (51.95, 4.0), (51.75, 3.8), (51.55, 3.4),
	(51.4, 3.4), (51.3, 3.25), (51.15, 2.75), (51.05, 2.3), (50.95, 1.85), (50.7, 1.6), (50.1, 1.4),
	(49.7, 0.9), (49.45, 0.1), (49.45, -2.0),
]

BLACK = [
	(40.0, 26.0), (43.2, 27.9), (44.17, 28.65), (45.0, 29.7), (45.5, 29.9), (46.0, 30.3), (46.48, 30.75),
	(46.6, 31.1), (46.62, 31.5), (46.45, 31.75), (46.35, 31.95), (46.15, 32.7), (46.1, 33.3), (46.1, 33.65),
	(45.9, 33.55), (45.7, 33.1), (45.45, 32.7), (45.35, 32.5), (45.2, 33.35), (44.6, 33.5), (44.39, 33.74),
	(44.5, 34.17), (44.67, 34.4), (44.85, 35.0), (45.0, 35.4), (45.05, 35.9), (45.15, 36.2), (45.4, 36.5),
	(45.45, 36.3), (45.47, 35.85), (45.4, 35.5), (45.6, 35.2), (45.9, 34.95), (46.1, 34.75), (46.3, 35.0),
	(46.55, 36.0), (46.75, 36.8), (47.1, 37.55), (47.15, 38.0), (47.2, 38.9), (47.0, 39.3), (46.7, 38.4),
	(46.2, 38.2), (45.6, 37.8), (45.35, 37.5), (45.3, 37.0), (45.28, 36.8), (45.0, 37.2), (44.9, 37.3),
	(44.7, 37.8), (44.3, 38.5), (43.6, 39.7), (43.0, 41.0), (40.0, 41.0),
]

# Wyspy (ląd na morzu)
ISLES = {
	"Zelandia": [(56.12, 12.3), (56.04, 12.6), (55.9, 12.6), (55.68, 12.62), (55.55, 12.55), (55.45, 12.2),
		(55.28, 12.45), (55.2, 12.2), (55.1, 12.05), (55.0, 11.9), (55.1, 11.5), (55.17, 11.65), (55.25, 11.3),
		(55.33, 11.2), (55.5, 11.1), (55.68, 11.08), (55.85, 11.1), (55.98, 11.35), (56.0, 11.9), (56.1, 12.1)],
	"Fionia": [(55.6, 9.95), (55.62, 10.2), (55.58, 10.55), (55.5, 10.7), (55.38, 10.8), (55.3, 10.82),
		(55.15, 10.72), (55.05, 10.6), (55.0, 10.3), (55.08, 10.1), (55.2, 9.95), (55.3, 9.9), (55.42, 9.85),
		(55.5, 9.88)],
	"Lolland-Falster": [(54.88, 11.1), (54.93, 11.55), (54.85, 11.95), (54.78, 12.15), (54.58, 12.05),
		(54.6, 11.7), (54.65, 11.3), (54.75, 11.0)],
	"Mon": [(55.05, 12.2), (55.0, 12.5), (54.95, 12.55), (54.95, 12.3)],
	"Langeland": [(55.05, 10.75), (54.95, 10.9), (54.8, 10.85), (54.75, 10.7), (54.85, 10.55), (55.0, 10.6)],
	"Bornholm": [(55.28, 14.8), (55.25, 15.1), (55.1, 15.15), (55.0, 14.85), (55.1, 14.7)],
	"Olandia": [(56.2, 16.4), (56.8, 16.5), (57.3, 17.05), (57.3, 17.15), (56.6, 16.7), (56.2, 16.55)],
	"Gotlandia": [(57.0, 18.1), (57.4, 18.1), (57.9, 18.8), (57.9, 19.1), (57.4, 18.8), (57.0, 18.4)],
	"Saremy": [(57.95, 22.0), (58.2, 21.85), (58.5, 22.3), (58.6, 23.0), (58.4, 23.2), (58.2, 22.8), (58.0, 22.6)],
	"Dago": [(58.7, 22.5), (58.9, 22.6), (59.0, 22.9), (58.8, 23.0)],
}

# Jeziora i zalewy (wycinane z lądu)
LAKES = {
	"Zalew Wiślany": [(54.3, 19.4), (54.34, 19.5), (54.37, 19.62), (54.4, 19.8), (54.45, 19.95), (54.55, 20.05),
		(54.62, 19.98), (54.52, 19.8), (54.45, 19.62), (54.38, 19.45), (54.34, 19.35)],
	"Zalew Kuroński": [(54.99, 20.62), (55.15, 20.97), (55.3, 21.12), (55.5, 21.17), (55.7, 21.2), (55.5, 21.35),
		(55.3, 21.4), (55.1, 21.4), (54.98, 21.1), (54.95, 20.8)],
	"Śniardwy": [(53.7, 21.6), (53.78, 21.85), (53.82, 21.78), (53.76, 21.55)],
	"Mamry": [(54.05, 21.6), (54.15, 21.75), (54.2, 21.65), (54.12, 21.55)],
	"Narocz": [(54.8, 26.65), (54.9, 26.75), (54.88, 26.9), (54.78, 26.8)],
	"Zuiderzee": [(53.02, 5.0), (53.0, 5.35), (52.75, 5.4), (52.5, 5.35), (52.3, 5.25), (52.35, 5.0), (52.6, 4.95), (52.85, 4.9)],
}

# Bagna Polesia i inne mokradła (kanał B maski: ciemniejsza, podmokła ziemia)
MARSHES = {
	"Polesie": [(52.6, 24.5), (52.55, 27.0), (52.4, 29.5), (52.0, 30.5), (51.3, 30.2), (51.25, 28.0),
		(51.3, 25.5), (51.5, 24.0), (52.0, 23.9)],
	"Biebrza": [(53.45, 22.4), (53.5, 22.9), (53.3, 23.1), (53.25, 22.6)],
}

# Strefy leśne: (szerokość, długość, promień w stopniach szerokości, liczba dodatkowych kęp lasu)
FOREST_ZONES = [
	('Polesie', 52.0, 27.5, 1.3, 12),
	('Puszcza Białowieska', 52.7, 23.85, 0.5, 4),
	('Puszcza Kampinoska', 52.35, 20.55, 0.3, 2),
	('Puszcza Knyszyńska', 53.3, 23.4, 0.4, 3),
	('Puszcza Augustowska', 54.0, 23.2, 0.5, 4),
	('Lasy litewskie', 54.5, 25.0, 0.8, 6),
	('Puszcza Notecka', 52.7, 16.0, 0.5, 4),
	('Bory Tucholskie', 53.7, 17.8, 0.5, 4),
	('Puszcza Solska', 50.5, 22.7, 0.4, 3),
	('Lasy mazurskie', 53.8, 21.5, 0.5, 4),
	('Lasy smoleńskie', 54.5, 31.5, 0.8, 5),
	('Lasy mińskie', 53.9, 27.5, 0.7, 4),
	('Karpaty', 49.3, 23.0, 0.4, 3),
	('Lasy brańskie', 52.3, 33.0, 0.8, 3),
	('Pomorze', 54.0, 16.5, 0.5, 3),
]

# Groble i brody przez cieśniny duńskie
CAUSEWAYS = {
	"Mały Bełt": [(55.52, 9.62), (55.52, 9.88)],
	"Wielki Bełt": [(55.32, 10.78), (55.33, 11.2)],
}

RIVERS = [
	("Wisła", 0.7, [(49.62, 19.0), (50.03, 19.2), (50.05, 19.94), (50.3, 20.9), (50.68, 21.75), (50.89, 21.85), (51.42, 21.97),
		(51.57, 21.85), (52.23, 21.0), (52.43, 20.6), (52.55, 19.7), (52.65, 19.07), (53.01, 18.6), (53.48, 18.75),
		(54.09, 18.8), (54.35, 18.95)]),
	("Odra", 0.55, [(50.09, 18.22), (50.67, 17.93), (51.11, 17.03), (51.66, 16.08), (52.2, 14.7), (52.59, 14.65), (53.43, 14.55),
		(53.75, 14.5), (53.9, 14.3)]),
	("Warta", 0.35, [(50.7, 19.5), (50.8, 19.1), (51.6, 18.75), (52.22, 18.25), (52.4, 16.93), (52.73, 15.23), (52.59, 14.65)]),
	("Bug", 0.45, [(49.8, 24.9), (49.97, 24.62), (50.48, 24.28), (51.0, 23.9), (51.55, 23.55), (52.1, 23.7), (52.4, 22.65),
		(52.7, 22.3), (52.59, 21.46), (52.5, 21.08), (52.45, 20.7)]),
	("Narew", 0.35, [(52.9, 24.0), (53.2, 22.78), (53.18, 22.07), (53.08, 21.57), (52.87, 21.4), (52.7, 21.08), (52.47, 20.9)]),
	("San", 0.3, [(49.4, 22.4), (49.78, 22.77), (50.02, 22.68), (50.55, 22.2), (50.7, 21.85)]),
	("Niemen", 0.5, [(53.4, 26.9), (53.45, 26.2), (53.5, 25.4), (53.41, 24.54), (53.68, 23.83), (53.99, 23.97), (54.23, 24.17),
		(54.9, 23.9), (55.08, 22.77), (55.07, 21.88), (55.3, 21.35)]),
	("Wilia", 0.3, [(54.9, 27.0), (54.68, 25.28), (54.9, 23.9)]),
	("Dźwina", 0.5, [(56.4, 32.2), (56.0, 31.3), (55.19, 30.2), (55.49, 28.78), (55.9, 26.5), (56.5, 25.85), (57.0, 24.1), (57.07, 24.03)]),
	("Dniepr", 0.95, [(55.87, 33.38), (54.78, 32.05), (54.5, 30.4), (53.9, 30.35), (53.1, 30.05), (52.37, 30.4), (51.95, 30.8),
		(51.35, 30.55), (50.45, 30.52), (49.75, 31.45), (49.43, 32.06), (49.07, 33.4), (48.45, 35.05), (47.82, 35.15),
		(47.57, 34.4), (46.8, 33.5), (46.63, 32.6), (46.5, 32.2)]),
	("Prypeć", 0.45, [(51.25, 24.05), (51.4, 25.2), (51.9, 25.9), (52.1, 26.1), (52.2, 27.2), (52.05, 29.25), (51.27, 30.22), (51.35, 30.55)]),
	("Desna", 0.4, [(53.5, 34.4), (52.0, 33.3), (51.6, 32.0), (51.5, 31.3), (50.6, 30.6)]),
	("Dniestr", 0.65, [(49.3, 23.2), (49.12, 24.7), (48.65, 25.73), (48.5, 26.5), (48.45, 27.8), (48.15, 28.3),
		(46.83, 29.47), (46.2, 30.35)]),
	("Ren", 0.6, [(47.6, 7.6), (48.6, 8.0), (49.45, 8.45), (50.1, 8.2), (50.9, 7.0), (51.4, 6.75), (51.85, 6.1), (51.9, 5.2), (51.95, 4.2)]),
	("Łaba", 0.5, [(50.3, 14.4), (51.05, 13.74), (51.9, 12.9), (52.12, 11.65), (52.9, 11.1), (53.4, 10.2), (53.55, 9.95), (53.85, 9.3), (53.95, 8.9)]),
	("Boh", 0.5, [(49.6, 26.5), (49.55, 27.9), (49.23, 28.47), (48.8, 28.9), (48.05, 30.85), (46.97, 31.95), (46.6, 31.97)]),
]

# Miejsca: id -> (szer., dł.) dla istniejących; pełne wpisy dla nowych w NEW_LOCATIONS
LATLON = {
	"lwow": (49.84, 24.03), "zbaraz": (49.67, 25.78), "kamieniec": (48.68, 26.58), "bar": (49.08, 27.67),
	"bialocerkiew": (49.8, 30.1), "kijow": (50.45, 30.52), "perejaslaw": (50.07, 31.45), "korsun": (49.42, 31.26),
	"czehryn": (49.12, 32.67), "sicz": (47.82, 35.1), "bakczysaraj": (44.75, 33.88), "pilawce": (49.62, 27.4),
	"kumejki": (49.6, 31.75), "zolte_wody": (48.34, 33.5), "human": (48.75, 30.22), "brody": (50.08, 25.15),
	"tarnopol": (49.55, 25.6), "ostrog": (50.33, 26.5), "konstantynow": (49.75, 27.2), "winnica": (49.23, 28.47),
	"machnowka": (49.9, 28.6), "szarogrod": (48.75, 28.1), "czerkasy": (49.43, 32.06), "subotow": (48.95, 32.95),
	"kudak": (48.45, 35.05), "poltawa": (49.59, 34.55), "putywl": (51.34, 33.87), "siewsk": (52.15, 34.5),
	"oczakow": (46.78, 31.45), "perekop": (46.25, 33.8), "kaffa": (45.12, 35.2), "ulus": (47.3, 33.4),
	"kopenhaga": (55.68, 12.33), "elsynor": (55.93, 12.3), "roskilde": (55.64, 12.0), "odense": (55.4, 10.4),
	"aarhus": (56.13, 10.0), "ribe": (55.33, 8.85), "aalborg": (57.05, 9.92), "skagen": (57.55, 10.25),
	"gniazdo": (57.33, 10.1),
}

# (id, nazwa, typ, frakcja, szer., dł.)
NEW_LOCATIONS = [
	("warszawa", "Warszawa", "city", "rp", 52.23, 21.01),
	("krakow", "Kraków", "city", "rp", 50.06, 19.94),
	("gdansk", "Gdańsk", "city", "rp", 54.25, 18.6),
	("torun", "Toruń", "town", "rp", 53.01, 18.6),
	("poznan", "Poznań", "town", "rp", 52.41, 16.93),
	("lublin", "Lublin", "town", "rp", 51.25, 22.57),
	("sandomierz", "Sandomierz", "town", "rp", 50.68, 21.75),
	("zamosc", "Zamość", "fort", "rp", 50.72, 23.25),
	("czestochowa", "Częstochowa", "fort", "rp", 50.81, 19.12),
	("brzesc", "Brześć", "town", "rp", 52.1, 23.7),
	("wilno", "Wilno", "city", "rp", 54.69, 25.28),
	("kowno", "Kowno", "town", "rp", 54.9, 23.9),
	("grodno", "Grodno", "town", "rp", 53.68, 23.83),
	("minsk", "Mińsk", "town", "rp", 53.9, 27.57),
	("smolensk", "Smoleńsk", "fort", "rp", 54.78, 32.05),
	("polock", "Połock", "town", "rp", 55.5, 28.8),
	("krolewiec", "Królewiec", "city", "prusy", 54.71, 20.51),
	("malbork", "Malbork", "fort", "rp", 54.04, 19.03),
	("elblag", "Elbląg", "town", "rp", 54.16, 19.4),
	("lowicz", "Łowicz", "town", "rp", 52.1, 19.95),
	("tykocin", "Tykocin", "fort", "rp", 53.2, 22.77),
	("przemysl", "Przemyśl", "town", "rp", 49.78, 22.77),
	("rzeszow", "Rzeszów", "town", "rp", 50.04, 22.0),
	("luck", "Łuck", "town", "rp", 50.75, 25.33),
	("pinsk", "Pińsk", "town", "rp", 52.12, 26.1),
	("witebsk", "Witebsk", "town", "rp", 55.19, 30.2),
	# Carstwo Moskiewskie (1648)
	("moskwa", "Moskwa", "city", "moskwa", 55.75, 37.62),
	("wiazma", "Wiaźma", "town", "moskwa", 55.21, 34.29),
	("mozajsk", "Możajsk", "fort", "moskwa", 55.51, 36.02),
	("rzew", "Rżew", "town", "moskwa", 56.26, 34.33),
	("kaluga", "Kaługa", "town", "moskwa", 54.51, 36.26),
	("tula", "Tuła", "fort", "moskwa", 54.19, 37.62),
	("briansk", "Briańsk", "fort", "moskwa", 53.25, 34.37),
	("orzel", "Orzeł", "fort", "moskwa", 52.97, 36.07),
	("wielkie_luki", "Wielkie Łuki", "fort", "moskwa", 56.34, 30.52),
	("rylsk", "Rylsk", "town", "moskwa", 51.57, 34.68),
	# Południowy zachód: orkowie z Sudetów (fikcyjne Kłowisko i Zębata Brama) i okoliczne miejscowości
	("klowisko", "Kłowisko", "orc_hold", "orkowie", 49.9, 17.0),
	("zebata_brama", "Zębata Brama", "fort", "orkowie", 49.65, 17.64),
	("cieszyn", "Cieszyn", "town", "rp", 49.75, 18.63),
	("klodzko", "Kłodzko", "town", "rp", 50.43, 16.65),
	("raciborz", "Racibórz", "village", "rp", 50.09, 18.22),
	("zywiec", "Żywiec", "town", "rp", 49.68, 19.2),
	("nowy_targ", "Nowy Targ", "village", "rp", 49.48, 20.03),
	("bielsko", "Bielsko-Biała", "fort", "rp", 49.82, 19.04),
	# Północny zachód: Pomorze Szczecińskie i Przednie pod szwedzkim panowaniem (wyprawy Szwedów, logic/Swedes.gd) i Słupsk
	("szczecin", "Szczecin", "city", "szwecja", 53.43, 14.55),
	("wolgast", "Wolgast", "fort", "szwecja", 54.05, 13.77),
	("stralsund", "Stralsund", "city", "szwecja", 54.31, 13.09),
	("slupsk", "Słupsk", "town", "rp", 54.46, 17.03),
	# Tatry i Podhale: pięć stałych twierdz orków (data/orcs.json -> permanent), po zdobyciu wracają w ręce orków
	("czarna_paszcza", "Czarna Paszcza", "orc_hold", "orkowie", 49.33, 19.55),
	("krwawy_zleb", "Krwawy Żleb", "orc_hold", "orkowie", 49.19, 19.85),
	("kamienny_kiel", "Kamienny Kieł", "orc_hold", "orkowie", 49.3, 20.05),
	("wilcza_kuznia", "Wilcza Kuźnia", "orc_hold", "orkowie", 49.17, 20.25),
	("zgrzytnik", "Zgrzytnik", "orc_hold", "orkowie", 49.34, 20.5),
	# Niderlandy i Fryzja: cztery stałe gniazda Pomiotu (data/infection.json -> permanent)
	("wyleg_zalewu", "Wylęg Zalewu", "nest", "pomiot", 53.15, 6.1),
	("blotna_matnia", "Błotna Matnia", "nest", "pomiot", 52.55, 6.0),
	("legowisko_mgiel", "Lęgowisko Mgieł", "nest", "pomiot", 52.0, 4.9),
	("czarna_kolebka", "Czarna Kołyska", "nest", "pomiot", 51.5, 5.4),
	# Królestwo baśni (frakcja "basn"): Niemcy
	("zlotolist", "Złotolist", "fort", "basn", 51.8, 10.6),
	("hamburg", "Hamburg", "city", "basn", 53.55, 9.99),
	("brema", "Brema", "town", "basn", 53.08, 8.8),
	("hanower", "Hanower", "town", "basn", 52.37, 9.73),
	("magdeburg", "Magdeburg", "fort", "basn", 52.12, 11.63),
	("lipsk", "Lipsk", "town", "basn", 51.34, 12.37),
	("drezno", "Drezno", "city", "basn", 51.05, 13.74),
	("erfurt", "Erfurt", "town", "basn", 50.98, 11.03),
	("kassel", "Kassel", "fort", "basn", 51.31, 9.5),
	("kolonia", "Kolonia", "city", "basn", 50.94, 6.96),
	("frankfurt", "Frankfurt", "town", "basn", 50.11, 8.68),
	("norymberga", "Norymberga", "city", "basn", 49.45, 11.08),
	("augsburg", "Augsburg", "town", "basn", 48.37, 10.9),
	# Carstwo Moskiewskie: dalsze miasta
	("twer", "Twer", "town", "moskwa", 56.86, 35.9),
	("pskow", "Psków", "fort", "moskwa", 57.82, 28.33),
	("nowogrod", "Nowogród Wielki", "town", "moskwa", 58.52, 31.27),
	# Prusy Książęce
	("tylza", "Tylża", "town", "prusy", 55.07, 21.88),
	("wystruc", "Wystruć", "town", "prusy", 54.63, 21.79),
	("welawa", "Welawa", "town", "prusy", 54.66, 21.1),
	("elk", "Ełk", "village", "prusy", 53.83, 22.37),
	("ostroda", "Ostróda", "town", "prusy", 53.7, 19.97),
]

# Gościńce: elementy to id miejsc, (szer., dł.) punkty pośrednie albo ("cw", nazwa grobli)
ROADS = [
	# Ruś Czerwona, Wołyń, Podole, Ukraina (dotychczasowe)
	["lwow", "brody"], ["lwow", "tarnopol"], ["tarnopol", "zbaraz"], ["brody", "ostrog"], ["ostrog", "konstantynow"],
	["zbaraz", "konstantynow"], ["zbaraz", "pilawce"], ["pilawce", "bar"], ["tarnopol", "kamieniec"],
	["kamieniec", "szarogrod"], ["szarogrod", "bar"], ["bar", "winnica"], ["konstantynow", "machnowka"],
	["winnica", "machnowka"], ["machnowka", "kijow"], ["winnica", "bialocerkiew"], ["bialocerkiew", "kijow"],
	["bialocerkiew", "human"], ["bialocerkiew", "korsun"], ["kijow", "perejaslaw"], ["perejaslaw", "korsun"],
	["korsun", "czerkasy"], ["czerkasy", "kumejki"], ["czerkasy", "subotow"], ["subotow", "czehryn"],
	["czehryn", "zolte_wody"], ["perejaslaw", "poltawa"], ["poltawa", "putywl"], ["putywl", "siewsk"],
	["zolte_wody", "kudak"], ["kudak", "sicz"], ["human", "ulus"], ["ulus", "oczakow"], ["sicz", "perekop"],
	["perekop", "bakczysaraj"], ["bakczysaraj", "kaffa"],
	# Korona
	["krakow", "czestochowa"], ["czestochowa", (51.4, 19.7), "lowicz"], ["lowicz", "warszawa"],
	["krakow", (50.87, 20.63), (51.4, 21.15), "warszawa"], ["krakow", "sandomierz"], ["krakow", "rzeszow"],
	["rzeszow", "przemysl"], ["przemysl", "lwow"], ["sandomierz", "rzeszow"], ["sandomierz", "lublin"],
	["lublin", (51.9, 21.6), "warszawa"], ["lublin", "zamosc"], ["zamosc", (50.23, 23.6), "lwow"],
	["lowicz", (52.23, 19.37), (52.22, 18.25), "poznan"], ["warszawa", (52.55, 19.7), (52.65, 19.07), "torun"],
	["torun", (52.53, 17.6), "poznan"], ["torun", (53.35, 18.4), (53.48, 18.75), (54.09, 18.8), "gdansk"],
	["gdansk", "malbork"], ["malbork", "elblag"], ["elblag", (54.2, 19.75), (54.3, 20.05), (54.45, 20.3), "krolewiec"],
	# Podlasie, Litwa, Białoruś
	["warszawa", (52.17, 22.28), (52.03, 23.1), "brzesc"], ["lublin", (51.55, 23.5), "brzesc"],
	["brzesc", (50.85, 24.32), "luck"], ["luck", "ostrog"], ["brzesc", (52.2, 24.35), "pinsk"],
	["pinsk", (52.05, 29.25), (51.32, 28.8), "kijow"],
	["warszawa", (53.18, 22.07), "tykocin"], ["tykocin", (53.13, 23.16), "grodno"],
	["grodno", (54.38, 24.05), "kowno"], ["kowno", "wilno"], ["wilno", (53.9, 25.3), "grodno"],
	["grodno", (53.15, 24.45), "brzesc"], ["wilno", (54.31, 26.85), "minsk"], ["minsk", (54.23, 28.5), (54.5, 30.4), "smolensk"],
	["wilno", (55.14, 27.7), "polock"], ["polock", "witebsk"], ["witebsk", "smolensk"],
	# Carstwo Moskiewskie
	["smolensk", (54.95, 33.2), "wiazma"], ["wiazma", "mozajsk"], ["mozajsk", "moskwa"], ["wiazma", "rzew"],
	["rzew", (56.0, 36.0), "mozajsk"], ["witebsk", (55.8, 30.3), "wielkie_luki"], ["wielkie_luki", (56.3, 32.4), "rzew"],
	["smolensk", (54.1, 33.3), "briansk"], ["siewsk", "briansk"], ["briansk", "orzel"], ["briansk", (53.9, 35.3), "kaluga"],
	["kaluga", "moskwa"], ["orzel", (53.6, 36.8), "tula"], ["tula", "moskwa"], ["tula", "kaluga"],
	["wiazma", (54.9, 35.2), "kaluga"], ["putywl", "rylsk"], ["rylsk", "siewsk"],
	# Daleka północ: z Gdańska lądem przez Pomorze, Meklemburgię i Szlezwik do Jutlandii
	["gdansk", (54.46, 17.03), (54.19, 16.18), (54.15, 15.6), (53.43, 14.6), (53.86, 13.69), (54.0, 12.1),
		(53.85, 10.6), (54.3, 9.66), (54.78, 9.43), (54.95, 8.87), "ribe"],
	["ribe", (55.49, 9.47), ("cw", "Mały Bełt"), "odense"],
	["odense", (55.31, 10.74), ("cw", "Wielki Bełt"), (55.4, 11.35), "roskilde"],
	["roskilde", "kopenhaga"], ["kopenhaga", "elsynor"],
	["ribe", (55.49, 9.47), (55.71, 9.54), (55.86, 9.85), "aarhus"],
	["aarhus", (56.46, 10.04), (56.64, 9.8), "aalborg"], ["aalborg", (57.44, 10.5), "skagen"], ["skagen", "gniazdo"],
	# Południowy zachód: szlak orków z Kłowiska przez Zębatą Bramę na Śląsk i do Krakowa
	["krakow", "nowy_targ"], ["krakow", "zywiec"], ["zywiec", "cieszyn"], ["cieszyn", "raciborz"],
	["raciborz", "zebata_brama"], ["zebata_brama", "klowisko"], ["klowisko", "klodzko"], ["czestochowa", "raciborz"],
	["zywiec", "bielsko"], ["bielsko", "cieszyn"], ["krakow", "bielsko"],
	# Północny zachód: gościniec nadmorski Gdańsk - Słupsk - Szczecin - Wolgast - Stralsund
	["gdansk", "slupsk"], ["slupsk", (54.19, 16.18), (54.15, 15.6), "szczecin"], ["szczecin", "wolgast"], ["wolgast", "stralsund"],
	# Tatry: górskie ścieżki do twierdz orków
	["nowy_targ", "kamienny_kiel"], ["nowy_targ", (49.42, 20.35), "zgrzytnik"], ["zywiec", (49.5, 19.35), "czarna_paszcza"],
	["czarna_paszcza", "krwawy_zleb"], ["krwawy_zleb", "kamienny_kiel"], ["kamienny_kiel", "wilcza_kuznia"], ["kamienny_kiel", "zgrzytnik"],
	# Niderlandy: ścieżki roju z Kolonii przez Brabancję i Fryzję
	["kolonia", (51.2, 6.3), "czarna_kolebka"], ["czarna_kolebka", "legowisko_mgiel"], ["legowisko_mgiel", "blotna_matnia"],
	["blotna_matnia", "wyleg_zalewu"], ["brema", (53.1, 7.6), "wyleg_zalewu"],
	# Baśniowe Niemcy: gościńce między grodami i do Polski
	["hamburg", "brema"], ["hamburg", (53.25, 10.4), "magdeburg"], ["brema", "hanower"], ["hanower", "magdeburg"], ["hanower", "kassel"],
	["hanower", "zlotolist"], ["zlotolist", "magdeburg"], ["zlotolist", "erfurt"], ["zlotolist", "kassel"], ["magdeburg", "lipsk"],
	["lipsk", "drezno"], ["lipsk", "erfurt"], ["kassel", "frankfurt"], ["kassel", (51.1, 7.6), "kolonia"], ["frankfurt", "kolonia"],
	["frankfurt", "norymberga"], ["erfurt", (50.2, 11.1), "norymberga"], ["norymberga", "augsburg"],
	["magdeburg", (52.52, 13.4), (53.0, 14.1), "szczecin"], ["magdeburg", (52.52, 13.4), (52.5, 14.9), (52.45, 15.9), "poznan"],
	["drezno", (50.95, 15.0), (50.65, 16.0), "klodzko"],
	# Carstwo Moskiewskie i Prusy
	["wielkie_luki", (57.2, 29.4), "pskow"], ["pskow", (58.2, 29.8), "nowogrod"], ["nowogrod", (57.7, 33.3), "twer"], ["twer", "rzew"],
	["krolewiec", "welawa"], ["welawa", "wystruc"], ["wystruc", "tylza"], ["tylza", (54.98, 23.0), "kowno"],
	["wystruc", (54.2, 22.0), "elk"], ["elk", "tykocin"], ["elblag", "ostroda"], ["ostroda", (53.85, 21.0), "elk"],
]
