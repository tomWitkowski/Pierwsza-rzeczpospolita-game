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

## Bitwa 0.4: chorągwie i rozkazy

- Wojsko walczy oddziałami (piechota, strzelcy, jazda). Szyki: linia (trzyma przed jazdą), klin (mocna szarża), luźny (mniej strat od kul).
- Przed bitwą jest rozstawienie: oddziały ustawiasz w swojej strefie.
- Zaznaczenie oddziału (karta po lewej albo chorągiew nad nim) zwalnia czas. Wtedy dotknięcie ziemi to marsz, a wrogiej chorągwi to atak.
- Strzelcy mają trzy tryby ognia: swobodny, salwa (wstrząs morale), wstrzymany.
- Atak z flanki boli bardziej. Wzgórza dają premię. W lesie jazda zwalnia, a kule rzadziej trafiają.
- Bohater sam tnie wrogów przed sobą. Do tego ma cięcie obszarowe, pistolet z automatycznym celem i szarżę tratującą.
- Kod: `logic/BattleSim.gd` (symulacja), `scenes/battle/*`, shader nóg `shaders/unit.gdshader`, dźwięki generowane w `BattleAudio.gd`.

## Bohater, towarzysze, zadania (M5)

- `data/hero.json`: atrybuty (siła, zręczność, dowodzenie, handel) i poziomy.
- `data/items.json`: broń, pistolety, zbroje, konie w 3 poziomach. Kupuje się je w zbrojowni, a część wypada jako łup.
- `data/companions.json`: towarzysze do najęcia w karczmach. W bitwie jadą przy bohaterze albo dowodzą chorągwią. Na mapie można im dać ludzi i wysłać ich do miasta, na polowanie na bandy albo z powrotem do siebie (`logic/Detachments.gd`).
- `logic/BattleMaps.gd` + `data/battle.json` → `battle_maps`: pola kanion, góry i miasto. Miasto ma siedem odmian (kwartały, rynek z ratuszem, starówka, kanał z mostami, klasztor, barykady, przedmieście); wagi w `miasto.styles`.
- Oblężenia: brama, drabiny oraz pomost na murach ze schodami (`logic/SiegeWalk.gd`, liczby w `data/sieges.json` → `battle.walk`). Na murze i schodach się walczy; konie tam nie wchodzą.
- `logic/QuestGen.gd`: zlecenia z karczmy (list, eskorta, banda, werbunek) z terminem i nagrodą w złocie, sławie i stosunkach.
- Menu gry: 3 sloty zapisu plus autozapis i ustawienia (paski HP, głośność, jakość grafiki).

## Własne państwo (`data/realm.json`, `logic/Realm.gd`)

- Państwo proklamuje się w mieście (kafelek "Państwo"): 1500 zł, sława 30, 15 ludzi, bez służby u pana.
- Towarzyszy (bez limitu) mianuje się szlachtą. Ich chorągwie werbują, strzegą miast i oblegają wroga; wodzów można przekonać na wasali.
- We własnych miastach stoją koszary, strzelnica i stajnie (3 poziomy): szkolenie i doszkalanie wybranych jednostek.
- Dyplomacja: rozejm, dar, posiłki, wypowiedzenie wojny.

## Mapa 0.5: drogi i strony konfliktu

- 32 miejsca: Ruś Czerwona, Podole, Ukraina, Zaporoże, pogranicze moskiewskie i Krym.
- Drogi (`data/map.json` → `roads`): marsz po drodze jest szybszy (`speed_mult`), a wyznaczanie trasy chętnie z nich korzysta (osobny region nawigacji o niższym koszcie).
- Na mapie poza bandami chodzą czambuły tatarskie, zagony kozackie i podjazdy moskiewskie (`battle.json` → `map_parties.templates`, pole `weight` i `spawn_faction`).
- Wrogość zależy od stosunków: bandy zawsze atakują; strona o stosunkach ≤ `hostile_relation` też. Neutralni nie zaczepiają; spotkanie z nimi następuje, gdy sam za nimi pojedziesz (Uderz / Rozstrzygnij / Rozjedźcie się).
- Walka ze stroną obniża z nią stosunki (`attack_relation_penalty`), a jej zaciekli wrogowie zyskują do ciebie sympatię (`enemy_of_enemy_bonus`).

## 0.6: żywy świat

- **Pole bitwy:** rzeka z brodami między wojskami (`terrain_mods.river_*`, `ford_*`), większe wzgórza, wsie z kościółkiem (osłona przed kulami), niższa kamera.
- **Taktyka frakcji** (`battle.json` → `faction_tactics`): Tatarzy nękają z łuku i pozorują odwrót, Kozacy bronią się i kontrują, Moskwa idzie salwami, bandy robią zasadzki z lasu.
- **Pogoda i pora dnia** (`battle.json` → `weather`): deszcz, mgła, wiatr, świt, zmierzch, noc wpływają na celność, szarżę i morale.
- **Umiejętności bohatera** (`data/perks.json`): 15 umiejętności w trzech gałęziach, punkt za każdy awans.
- **Handel** (`data/goods.json`): 12 towarów, ceny zależne od regionu i podaży.
- **Wydarzenia na szlaku** (`data/map_events.json`): 22 scenki z wyborami.
- **Kronika 1648** (`data/chronicle.json`): datowane wieści, wielkie armie oblegające i zdobywające miasta, odsiecz.
- **Żywa mapa:** oddziały polują na siebie, bandy łupią wsie (`map_parties.rival_*`, `raid_*`).
- **Księga i podpowiedzi** (`data/codex.json`).

## 0.7: Pomiot z północy

- **Północ** (`data/map.json` → `seas`, `isles`, `causeways`): Bałtyk, Jutlandia i wyspy duńskie, 9 nowych miejsc, szlak z Brodów do Ribe.
- **Pomiot** (`data/infection.json`, `logic/Infection.gd`): zaraza rozlewa się z Gniazda, roje oblegają i zdobywają grody; odbicie grodu cofa zarazę, rozbicie Gniazda (z Matką Roju) ucisza je na długo.
- **Potwory w bitwie** (`data/monster_abilities.json`): jad, regeneracja, aura Matki, strach, zasadzki spod ziemi, rój larw.
- **Nowe oddziały**: dragonia, rajtaria, hajducy, arkebuzerzy, towarzysze husarscy, serdiucy, samopalnicy, zaporożcy, nogajowie, bej, moskiewscy pikinierzy i rajtarzy, Duńczycy, zbójnicy, watażkowie, buntownicy.
- **Zdarzenia na świecie** (`data/world_events.json`): bunt chłopów, zaraza bydła, jarmark, pożar, dezercja, najazd czambułu.
- **Bitwy**: pole 200×140 m, do 250 ludzi na stronę (siatka przestrzenna w symulacji), nowe modele ludzi z dwoma poziomami szczegółów i płynnym przejściem.
