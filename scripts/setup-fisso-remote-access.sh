#!/bin/bash
# Da eseguire SUL FISSO (Fedora), con sudo, in un terminale locale.
# Configura: Wake-on-LAN persistente, tailscaled/sshd al boot, Tailscale SSH, RustDesk.
set -euo pipefail

if [ "$EUID" -ne 0 ]; then
  echo "Esegui con sudo: sudo bash setup-fisso-remote-access.sh"
  exit 1
fi

echo "== 1. Rilevo interfaccia ethernet attiva =="
IFACE=$(ip -o link show | awk -F': ' '{print $2}' | grep -E '^en' | head -1)
echo "Interfaccia: $IFACE"

echo "== 2. Supporto Wake-on-LAN della scheda =="
ethtool "$IFACE" | grep -A2 "Supports Wake-on\|Wake-on" || true

echo "== 3. Configuro WoL persistente via NetworkManager =="
CONN=$(nmcli -t -f NAME,DEVICE connection show --active | grep ":$IFACE$" | cut -d: -f1)
if [ -z "$CONN" ]; then
  echo "ATTENZIONE: nessuna connessione NetworkManager attiva trovata per $IFACE, configura manualmente."
else
  nmcli connection modify "$CONN" 802-3-ethernet.wake-on-lan magic
  nmcli connection up "$CONN"
  echo "WoL 'magic' abilitato su connessione: $CONN"
fi

echo "== 4. Abilito tailscaled e sshd al boot =="
systemctl enable --now tailscaled
systemctl enable --now sshd

echo "== 5. Abilito Tailscale SSH (login via identita' tailnet, senza gestire chiavi) =="
tailscale set --ssh

echo "== 6. Installo RustDesk (ultima release, rpm Fedora) =="
if ! command -v rustdesk >/dev/null 2>&1; then
  ASSET_URL=$(curl -s https://api.github.com/repos/rustdesk/rustdesk/releases/latest \
    | grep -oP '"browser_download_url":\s*"\K[^"]+' \
    | grep -E '/rustdesk-[^/]*\.x86_64\.rpm$' \
    | grep -v suse \
    | head -1)
  echo "Scarico: $ASSET_URL"
  curl -L -o /tmp/rustdesk.rpm "$ASSET_URL"
  dnf install -y /tmp/rustdesk.rpm
  rm -f /tmp/rustdesk.rpm
else
  echo "RustDesk gia' installato."
fi

systemctl enable --now rustdesk || true

echo ""
echo "=== FATTO. Passi manuali rimanenti: ==="
echo "1. BIOS/UEFI: riavvia ed entra nel BIOS, abilita 'Wake on LAN' / 'Power On by PCI-E' (nome varia per scheda madre)."
echo "2. Imposta una password permanente RustDesk per l'accesso da iPhone (anche da schermo di login):"
echo "     rustdesk --password 'LA_TUA_PASSWORD_SICURA'"
echo "   Poi recupera l'ID RustDesk da inserire nell'app iOS:"
echo "     rustdesk --get-id"
echo "3. (Opzionale) Per spegnere via comando senza password sudo ogni volta:"
echo "     echo \"\$SUDO_USER ALL=(ALL) NOPASSWD: /usr/sbin/shutdown\" | sudo tee /etc/sudoers.d/shutdown-nopasswd"
