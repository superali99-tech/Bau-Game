#!/bin/bash
# Nimmt den Trailer auf und schneidet ihn: tools/trailer/trailer.sh [EINSTELLUNG ...]
# Ohne Angaben alle Einstellungen. Ohne Grafikkarte dauert das gut eine Stunde; vorhandene Bilder bleiben stehen,
# ein abgebrochener Lauf setzt also dort wieder auf. Ergebnis: builds/PaxRomana_Trailer.mp4
set -e
cd "$(dirname "$0")/../.."
GODOT=${GODOT:-godot}
PYTHON=${PYTHON:-python3}
B=$PWD/builds/trailer
mkdir -p "$B/bilder"
[ -f "$B/musik.ogg" ] || (cd tools/audiogen && $PYTHON music.py trailer)
run() { "$GODOT" --path . --fixed-fps 30 --audio-driver Dummy --resolution "$1" res://tests/trailer.tscn -- nomenu=1 "${@:2}"; }
# Spielstand fuer die Szenen mit Oberflaeche einmal erspielen
[ -f "$B/partie" ] || { run 640x360 shot=vorbereiten min=36 && touch "$B/partie"; }
for n in ${@:-hafen bauen wachsen kolosseum strasse land handel forschung markt flotte winter nacht logo}; do
	have=$(find "$B/bilder" -name "${n}_*.png" | wc -l)
	run $([ $n = logo ] && echo 960x540 || echo 1920x1080) shot=$n dir="$B/bilder" from=$have
done
$PYTHON tools/trailer/schnitt.py "$B/bilder" "$PWD/builds/PaxRomana_Trailer.mp4"
