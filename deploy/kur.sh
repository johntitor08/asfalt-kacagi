#!/bin/bash
# Asfalt Kaçağı online sunucusunu bu bilgisayara systemd kullanıcı servisi olarak kurar ya da günceller.
# Gerekenler: flatpak Godot 4.6 ve dışa aktarma şablonları, ~/.local/bin/cloudflared, oturumu açık gh,
# ~/.config/oyun-web-gist-id (öteki oyunlarla aynı).
# Kullanım: ./deploy/kur.sh
set -euo pipefail
D="$(cd "$(dirname "$0")/.." && pwd)"
PORT=7860
HEDEF="$HOME/.local/share/asfalt-sunucu"
GODOT=(flatpak run org.godotengine.Godot --headless --path "$D")

echo "== Linux sürümü derleniyor (ilk seferde birkaç dakika sürebilir)"
mkdir -p "$D/build/linux"
rm -f "$D/build/linux/AsfaltKacagi.x86_64"
"${GODOT[@]}" --import > "$D/build/linux/derleme.log" 2>&1 || true
"${GODOT[@]}" --export-release "Linux" "$D/build/linux/AsfaltKacagi.x86_64" >> "$D/build/linux/derleme.log" 2>&1 || true
if [ ! -s "$D/build/linux/AsfaltKacagi.x86_64" ]; then
	echo "HATA: derlenemedi. Ayrıntı: $D/build/linux/derleme.log"
	exit 1
fi

if systemctl --user is-active --quiet asfalt-sunucu; then
	echo "== Çalışan sunucu durduruluyor (oyuncular tek kişilik devam eder)"
	systemctl --user stop asfalt-sunucu
fi

mkdir -p "$HEDEF" "$HOME/.config/systemd/user"
cp "$D/build/linux/AsfaltKacagi.x86_64" "$HEDEF/"
cat > "$HOME/.config/systemd/user/asfalt-sunucu.service" <<UNIT
[Unit]
Description=Asfalt Kacagi online sunucusu
After=network-online.target

[Service]
WorkingDirectory=%h/.local/share/asfalt-sunucu
ExecStart=/usr/bin/stdbuf -oL -eL %h/.local/share/asfalt-sunucu/AsfaltKacagi.x86_64 --headless -- --sunucu --port=$PORT
Restart=always
RestartSec=3

[Install]
WantedBy=default.target
UNIT
systemctl --user daemon-reload
systemctl --user enable --now asfalt-sunucu
sleep 3
systemctl --user --no-pager status asfalt-sunucu | head -5
ss -tlnp | grep ":$PORT " || echo "UYARI: $PORT/TCP dinlenmiyor, logu kontrol et: journalctl --user -u asfalt-sunucu"

echo "== Tünel kuruluyor"
bash "$D/deploy/web-tunel-kur.sh"
