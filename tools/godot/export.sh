#!/bin/bash
# Baut APK und Windows-Programm nach builds/.   Aufruf: tools/godot/export.sh [android|windows]
# Noetig: godot 4.7.2 samt Export-Vorlagen, ANDROID_HOME (build-tools), Java 17+.
# Ein Bildschirm (oder Xvfb) mit Vulkan ist noetig, damit die Shader vorab uebersetzt werden koennen.
set -e
cd "$(dirname "$0")/../.."
mkdir -p builds
# Bekannter Debug-Schluessel (Kennwort "android"): neue Fassungen lassen sich ueber alte installieren.
# Fuer den Play Store einen eigenen, geheimen Schluessel ueber diese drei Variablen angeben.
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:-$PWD/tools/android/debug.keystore}"
export GODOT_ANDROID_KEYSTORE_RELEASE_USER="${GODOT_ANDROID_KEYSTORE_RELEASE_USER:-androiddebugkey}"
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="${GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD:-android}"
[ "$1" = windows ] || godot --path . --rendering-method mobile --export-release Android builds/PaxRomana.apk
[ "$1" = android ] || godot --path . --headless --export-release Windows builds/PaxRomana.exe
ls -la builds
