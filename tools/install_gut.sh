#!/usr/bin/env bash
# Instaluje GUT (Godot Unit Test) do addons/gut. Wersja zgodna z Godot 4.x.
set -euo pipefail
cd "$(dirname "$0")/.."
GUT_VERSION="${GUT_VERSION:-v9.5.0}"
tmp="$(mktemp -d)"
git clone --depth 1 --branch "$GUT_VERSION" https://github.com/bitwes/Gut.git "$tmp/gut"
rm -rf addons/gut
mkdir -p addons
cp -r "$tmp/gut/addons/gut" addons/gut
rm -rf "$tmp"
echo "GUT $GUT_VERSION zainstalowany w addons/gut"
