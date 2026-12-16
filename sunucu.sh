#!/bin/sh
# Online sunucusunu elle başlatır. Kullanım: ./sunucu.sh [port]  (varsayılan 7860/TCP)
D="$(dirname "$(readlink -f "$0")")"
exec flatpak run org.godotengine.Godot --headless --path "$D" -- --sunucu --port="${1:-7860}"
