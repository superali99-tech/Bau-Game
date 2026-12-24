#!/bin/bash
# Alle automatischen Pruefungen: Skripte uebersetzen, Texte vollstaendig, Simulation.   Aufruf: tests/run.sh
cd "$(dirname "$0")/.."
G=${GODOT:-godot}; bad=0; out=$(mktemp -d)
"$G" --headless --path . --import > /dev/null 2>&1
python3 tools/textcheck.py || bad=1
"$G" --headless --path . res://tests/check_scripts.tscn 2>&1 | grep "Skripte" | tee "$out/skripte"
grep -q "fehlerhaft 0" "$out/skripte" || bad=1
for t in daten,bauen,wirtschaft,haeuser,wasser,handel forschung,diplomatie,werft,ereignisse,altstand,modi kampagne gleichlauf; do
	( "$G" --headless --path . res://tests/test_sim.tscn -- "only=$t" > "$out/$t" 2>&1 || echo "$t" >> "$out/fehler" ) &
done
wait
grep -hE "^[a-z]+ +(ok|FEHLER)|FEHLER:|^ERGEBNIS|SCRIPT ERROR" "$out"/*,* "$out/kampagne" "$out/gleichlauf"
[ -s "$out/fehler" ] && bad=1
rm -rf "$out"
[ $bad = 0 ] && echo "Alles in Ordnung" || echo "Es gab Fehler"
exit $bad
