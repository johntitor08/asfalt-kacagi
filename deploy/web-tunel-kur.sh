#!/bin/bash
# Online sunucusunun tünelini kullanıcı servisi olarak kurar ve başlatır.
# Kaldırmak için: systemctl --user disable --now asfalt-web-tunel
set -euo pipefail
cd "$(dirname "$0")"
install -Dm755 web-tunel.sh "$HOME/.local/bin/asfalt-web-tunel.sh"
mkdir -p "$HOME/.config/systemd/user"
cat > "$HOME/.config/systemd/user/asfalt-web-tunel.service" <<UNIT
[Unit]
Description=Asfalt Kacagi online tuneli
After=network-online.target

[Service]
ExecStart=%h/.local/bin/asfalt-web-tunel.sh
Restart=always
RestartSec=5

[Install]
WantedBy=default.target
UNIT
systemctl --user daemon-reload
systemctl --user enable asfalt-web-tunel.service
systemctl --user restart asfalt-web-tunel.service
echo "== Tünel adresi bekleniyor"
sleep 20
systemctl --user is-active asfalt-web-tunel
grep -E "adres yayınlandı|UYARI" "$HOME/.local/state/asfalt-web-tunel.log" | tail -2
