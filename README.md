# Pod Chorągwią (tytuł roboczy)

Gra mobilna na Androida osadzona w Rzeczypospolitej ok. 1648 roku.
Sandbox: mapa strategiczna i bitwy 3D widziane z góry.
Godot 4.8, GDScript, renderer Compatibility (GLES3), orientacja pozioma.

## Struktura

```
autoload/   EventBus, DataDB, GameState, SaveSystem (singletony)
data/       *.json: jednostki, frakcje, miejsca, mapa, zadania, balans
logic/      czysta logika bez scen (walidacja danych, format zapisu, ...)
scenes/     main/ (Boot, MainMenu), world_map/, battle/, ui/
tests/unit/ testy GUT
tools/      build_apk.sh, run_tests.sh, install_gut.sh, screenshot.gd
```

Wszystkie liczby balansu są w `data/*.json`, nie w kodzie.

## Wymagania do budowania APK

- Godot 4.8 stable (w `PATH` jako `godot` albo zmienna `GODOT`)
- Szablony eksportu Godota 4.8 (`~/.local/share/godot/export_templates/4.8.stable/`)
- JDK 17 lub nowszy
- Android SDK z `platform-tools` i `build-tools` 36.1.0 (tej wersji wymaga Godot 4.8), ścieżka w `ANDROID_HOME`
- Debug keystore `~/.android/debug.keystore`. Skrypt podaje polecenie `keytool`, jeśli go brakuje.

```
./tools/build_apk.sh      # -> build/pod_choragwia.apk
adb install -r build/pod_choragwia.apk
```

Gdy czegoś brakuje, skrypt wypisuje listę zamiast próbować to obejść.

## Testy

```
./tools/run_tests.sh      # przy pierwszym uruchomieniu instaluje GUT do addons/gut
```

Test dymny mapy (oddział odwiedza po kolei wszystkie miejsca):

```
godot --headless --path . -s tools/smoke_travel.gd
```

Test dymny miasta i gospodarki (werbunek, wszystkie podstrony, ekran oddziału,
30 dni postoju; opcjonalnie zapisuje zrzuty ekranu do podanego katalogu):

```
godot --path . -s tools/smoke_town.gd -- /tmp/zrzuty
```

Na desktopie mysz emuluje dotyk (`emulate_touch_from_mouse`), więc sterowanie
dotykowe można sprawdzać bez telefonu.

## Bitwy (`data/battle.json`)

Bitwa to czysta symulacja `logic/BattleSim.gd` (bez fizyki, testowalna w GUT);
scena `scenes/battle/` tylko ją rysuje (MultiMesh na typ żołnierza, więc 2×20 ludzi
to kilkanaście wywołań rysowania) i przekazuje sterowanie bohaterem.

- Sterowanie: joystick po lewej (pojawia się tam, gdzie dotkniesz), po prawej
  ATAK (przytrzymaj), STRZAŁ (pistolet, przeładowanie), SZARŻA (krótki zryw konia
  z premią do obrażeń). Na dole rozkazy dla grupy (Wszyscy / Piechota / Jazda /
  Strzelcy): Za mną, Trzymaj, Szarża!, Ognia/Wstrzymaj. Pinch = przybliżenie.
  Na komputerze: WASD, spacja (atak), F (strzał), Shift (szarża), Esc (pauza).
- Jednostki: formacja → zbliżanie → walka → ucieczka. Jazda woli strzelców
  i samotnych; strzelcy celują gorzej z daleka; morale spada od strat i śmierci
  dowódcy, przy zerze oddział ucieka z pola.
- Koniec: wygrana, gdy wróg zginie lub ucieknie; przegrana, gdy bohater padnie
  (traci część złota). Polegli dzielą się na zabitych i rannych (wracają po kilku
  dniach), zwycięstwo daje łupy, sławę i doświadczenie (awanse jednostek).
- Szybkie rozstrzygnięcie (`logic/AutoResolve.gd`) liczy walkę tymi samymi
  wzorami (`logic/BattleRules.gd`), więc wyniki są spójne z bitwą ręczną.
- Na mapie krążą bandy (`map_parties`): patrolują, gonią słabszych, uciekają
  przed silniejszymi i nie zaglądają pod miasta. Tap na bandę = pościg.

Testy dymne: `tools/smoke_battle.gd` (potyczka 20 na 20, FPS) i
`tools/smoke_loop.gd` (pętla mapa → bitwa → mapa, 3 razy).

## Gospodarka (`data/balance.json` → `economy`)

Każdego ranka oddział zjada `food_per_man_per_day` racji na człowieka (+ dowódca).
Co `wage_interval_days` dni płaci się żołd (`weekly_wage` jednostek). Brak jedzenia
lub złota obniża morale; poniżej `desertion_morale_threshold` ludzie zaczynają
dezerterować. Werbunek korzysta z puli chętnych, odnawianej co tydzień, zależnej od
typu miejsca (`pool`). Cena zależy od stosunków z frakcją miejsca. Targ sprzedaje
paczki po `food_bundle` racji. Karczma podnosi morale za opłatą (z odstępem
`tavern_round_cooldown_days`). Postój daje odpoczynek (+morale) albo dniówkę za
straż miejską (`guard_pay_per_tier`, limit `guard_pay_max`). Straż to skromne
źródło dochodu do czasu bitew i zadań. Wszystkie liczby są w JSON.

## Pola jednostek (`data/units.json`)

| pole | znaczenie |
|---|---|
| `id`, `name`, `faction`, `tier` | identyfikator, nazwa, frakcja, poziom 1-3 |
| `hp`, `attack`, `defense` | życie, atak, obrona |
| `speed`, `range`, `reload` | prędkość (m/s w bitwie), zasięg (m), czas przeładowania (s) |
| `mounted` | czy konny |
| `recruit_cost`, `weekly_wage` | koszt werbunku, żołd tygodniowy |
| `xp_to_upgrade`, `upgrades_to` | XP do awansu i jednostka po awansie (`""` = brak) |

## Oprawa graficzna

Wszystko poza fontami jest generowane w kodzie (prymitywy, shadery, ikony wektorowe):

- `shaders/`: teren (kolory z szerokości geograficznej, piasek, cienie chmur),
  woda (głębia z maski, piana, zmarszczki), chorągiew na wietrze, pierścień celu, miękki cień
- `logic/TerrainField.gd`: maska lądu i rzek oraz siatka wysokości (wzgórza, koryta rzek)
- `scenes/world_map/MeshBuilder.gd`: każde miasto to jedna siatka (jedno wywołanie rysowania)
- `scenes/ui/`: EpicButton, OrnatePanel, IconButton, Icons: UI rysowane w kodzie

## Licencje zasobów

| zasób | autor | licencja |
|---|---|---|
| `assets/fonts/Cinzel-Bold.ttf` | The Cinzel Project Authors | SIL OFL 1.1 (`assets/fonts/OFL.txt`) |
| `assets/fonts/AlegreyaSans-*.ttf` | The Alegreya Sans Project Authors | SIL OFL 1.1 (`assets/fonts/OFL.txt`) |
