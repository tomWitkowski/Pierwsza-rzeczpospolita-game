#!/usr/bin/env bash
# Uruchamia testy GUT z linii poleceń (bez okna).
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
[ -d addons/gut ] || ./tools/install_gut.sh
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
"$GODOT" --headless --path . -s addons/gut/gut_cmdln.gd -gdir=res://tests/unit -ginclude_subdirs -gexit
