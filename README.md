# PAX ROMANA – Empire of Rome

3D-Aufbaustrategie im Jahr 117 n. Chr. für **Android** und **Windows**. Du bist römischer Statthalter und
machst aus einer Handvoll Hütten eine Provinzhauptstadt mit Aquädukten, Thermen und Kolosseum: durch Handel,
Diplomatie oder mit den Legionen.

![Provinzhauptstadt](docs/bilder/stadt.jpg)

*English: a 3D city-building strategy game set in 117 AD, built with Godot 4.7. The game is fully playable in
English and German; the documentation is in German.*

## Spielen

| | Android | Windows |
|---|---|---|
| Datei | `PaxRomana.apk` | `PaxRomana.exe` |
| Voraussetzung | Android 7 oder neuer, 64 Bit, Vulkan | Windows 10/11, 64 Bit, Grafikkarte mit Vulkan |
| Starten | Datei öffnen, „Aus dieser Quelle installieren“ erlauben | Doppelklick, keine Installation nötig |

Die fertigen Dateien liegen nicht im Git-Verlauf, weil sie zu groß sind. `tools/godot/export.sh` baut beide
(siehe [Bauen](#bauen)).

### Steuerung

| | Maus und Tastatur | Berührung |
|---|---|---|
| Kamera schwenken | WASD, Pfeiltasten oder rechte Maustaste ziehen | Finger ziehen |
| Zoomen (bis auf Straßenebene) | Mausrad | zwei Finger spreizen |
| Drehen und neigen | Q und E, mittlere Maustaste ziehen | zwei Finger drehen oder gemeinsam schieben |
| Bauen | Baukarte wählen, klicken | Baukarte wählen, Ort antippen, Haken drücken |
| Gebäude drehen, abbrechen | R, Esc | Knöpfe am Bauwerkzeug |
| Truppen | Klick oder Rahmen wählt, Rechtsklick befiehlt | antippen wählt, Ziel antippen befiehlt |

Alle Tasten stehen im Spiel unter *Einstellungen → Steuerung* und in der *Hilfe*.

## Was im Spiel steckt

- **Bauen:** 115 Gebäude, dazu Straßen, Brücken, Aquädukte und Stadtmauern. Gebäude lassen sich ausbauen,
  verschieben, stilllegen und abreißen.
- **Wirtschaft:** 66 Waren in verzweigten Produktionsketten, Lager und Karren, Steuern je Stand, dynamische Preise nach
  Angebot und Nachfrage, Handelsrouten zu 12 Städten rund um das Mittelmeer.
- **Bevölkerung:** Bauern, Handwerker, Händler, Bürger und Patrizier mit eigenen Bedürfnissen, Berufen und
  Tagesabläufen. Jeder Einwohner lässt sich anklicken und verfolgen.
- **Forschung:** 30 Entdeckungen in fünf Zweigen.
- **Militär:** Legionen, Hilfstruppen, Bogenschützen, Reiterei, Belagerungsgerät und Kriegsschiffe; Piraten,
  Belagerungen und Eroberungen.
- **Diplomatie:** KI-Statthalter mit eigenem Charakter, Handelsabkommen, Bündnisse, Tribut, Krieg und Frieden.
- **Welt:** drei große Inselkarten, Tag und Nacht, vier Jahreszeiten, Regen, Schnee, Nebel und Sturm.
- **Spielmodi:** Kampagne, Endlosspiel, Kreativmodus, Sandbox, Mehrspieler für bis zu acht Spieler und Koop.
- Automatische und eigene Spielstände, Deutsch und Englisch, einstellbare Grafik.

## Mehrspieler

Alle Geräte im selben WLAN finden offene Partien von selbst. Über das Internet braucht der Gastgeber eine Freigabe für
UDP-Port 24117; das Spiel versucht sie über UPnP selbst einzurichten. Android und Windows spielen zusammen.

## Bauen

Nötig sind Godot 4.7.2 mit Export-Vorlagen, das Android-SDK (build-tools 35) und Java 17 oder neuer.

```bash
godot --path . --import              # Modelle, Texturen und Klänge einlesen
godot --path .                       # Spiel starten
tests/run.sh                         # alle Prüfungen
tools/godot/export.sh                # builds/PaxRomana.apk und builds/PaxRomana.exe
```

Die APK wird mit dem beiliegenden Debug-Schlüssel (`tools/android/debug.keystore`, Kennwort `android`) unterschrieben.
So lassen sich neue Fassungen über alte installieren. Für den Play Store braucht es einen eigenen, geheimen Schlüssel.

Wie das Spiel aufgebaut ist und wie man Gebäude, Waren, Karten oder Aufträge ergänzt, steht in
[docs/ENTWICKLUNG.md](docs/ENTWICKLUNG.md).

## Warum Godot und nicht Unreal Engine 5?

Gewünscht war ursprünglich Unreal Engine 5 mit Nanite und Lumen. Beide Techniken laufen auf Android-Telefonen
praktisch nicht. Das Spiel nutzt deshalb die Godot Engine: eine Codebasis für Telefon und PC, mit eigenen Shadern für Wasser,
Himmel, Wetter und Vegetation. Auf dem PC kommen Umgebungsverdeckung, indirektes Licht im Bildraum und weiche Schatten dazu.

## Lizenzen

Modelle, Texturen, Musik, Klänge, Symbole und Karten wurden für dieses Spiel mit den Skripten in `tools/` erzeugt.
Fremde Bestandteile: Godot Engine (MIT), Schriften Cinzel und Alegreya Sans (OFL 1.1), Klangbibliothek MuseScore_General
(MIT, Teile CC0) für das Orchester, Küstenlinien der Handelskarte nach Natural Earth (gemeinfrei). Die vollständigen
Texte stehen in [data/licenses.txt](data/licenses.txt) und im Spiel unter *Hilfe → Über das Spiel*.
