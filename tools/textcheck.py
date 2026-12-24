#!/usr/bin/env python3
"""Sucht alle Textschluessel im Quellcode und meldet fehlende Eintraege in data/locale.

Aufruf: python tools/textcheck.py   (Rueckgabewert 1 bei fehlenden Schluesseln)
"""
import glob
import json
import os
import re
import sys

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
os.chdir(root)
texts = {}
for f in glob.glob("data/locale/*.json"):
    texts.update(json.load(open(f, encoding="utf8")))
src = {f: open(f, encoding="utf8").read() for f in glob.glob("src/**/*.gd", recursive=True)}
# Alles, was wie ein Schluessel mit bekanntem Vorsatz aussieht
PREFIX = ("ui", "win", "err", "why", "net", "n", "rank", "month", "season", "tool", "st", "act", "mood", "tr", "dip",
          "persona", "greet", "offer", "sq", "set", "keys", "help", "menu", "mode", "map", "diff", "tip", "camp")
missing, dyn, used = {}, {}, set()
for f, s in src.items():
    for m in re.finditer(r'"((?:%s)\.[a-zA-Z0-9_.%%]*)"(\s*(?:\+|%%))?' % "|".join(PREFIX), s):
        k = m.group(1)
        if m.group(2) or "%" in k or k.endswith("."):
            dyn.setdefault(k, set()).add(os.path.basename(f))
            continue
        used.add(k)
        if k not in texts:
            missing.setdefault(k, set()).add(os.path.basename(f))
# Zusammengesetzte Schluessel
data = {n: json.load(open("data/%s.json" % n, encoding="utf8")) for n in ("goods", "buildings", "units", "research", "cities")}
built = ["rank.%d" % i for i in range(8)] + ["month.%d" % i for i in range(12)] + ["season.%d" % i for i in range(4)]
built += ["tip.%d" % i for i in range(12)] + ["keys.%d" % i for i in range(9)] + ["keys.%d.k" % i for i in range(9)] + ["diff.%d" % i for i in range(3)]
built += ["t.%d" % i for i in range(1, 6)] + ["t.%d.h" % i for i in range(1, 6)] + ["ui.tier_%d" % i for i in range(1, 6)] + ["ui.ship_%d" % i for i in range(4)]
built += ["g." + g for g in data["goods"]] + ["b." + b for b in data["buildings"]] + ["bd." + b for b in data["buildings"]]
built += ["u." + u for u in data["units"]] + ["ud." + u for u in data["units"]] + ["r." + r for r in data["research"]] + ["city." + c for c in data["cities"]]
for p, names in {"tool": "raze upgrade grab move rally raze_hint upgrade_hint grab_hint rally_hint path_touch path_mouse",
                 "mode": "campaign endless creative sandbox multi coop endless.d creative.d sandbox.d multi.d coop.d",
                 "map": "hesperia cyclades magna hesperia.d cyclades.d magna.d", "win": "people trade research diplomacy army goals stats help settings saves",
                 "mood": "base basic comfort tax beauty glory idle fest events", "persona": "merchant builder general schemer scholar human",
                 "act": "home work shop water pray stroll drink bathe watch learn court play fest", "offer": "trade nap ally peace tribute help",
                 "tr": "trade nap ally peace tribute help war none active", "ui": "need_basic need_comfort pick_sell pick_buy",
                 "set": "master music sfx ambience", "why": "fire paused road store staff aqueduct water input"}.items():
    built += ["%s.%s" % (p, n) for n in names.split()]
for k in built:
    if k not in texts:
        missing.setdefault(k, set()).add("zusammengesetzt")
for k in sorted(missing):
    print("fehlt: %-28s %s" % (k, ", ".join(sorted(missing[k]))))
if "-d" in sys.argv:
    for k in sorted(dyn):
        print("dynamisch: %-24s %s" % (k, ", ".join(sorted(dyn[k]))))
for k, v in texts.items():
    if not isinstance(v, list) or len(v) != 2 or not v[0] or not v[1]:
        print("unvollstaendig:", k)
        missing[k] = {"?"}
    elif sorted(re.findall(r"\{\w+\}", v[0])) != sorted(re.findall(r"\{\w+\}", v[1])):
        print("Platzhalter ungleich:", k, v)
print("%d Texte, %d Schluessel fehlen" % (len(texts), len(missing)))
sys.exit(1 if missing else 0)
