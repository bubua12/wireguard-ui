#!/usr/bin/env bash
set -euo pipefail

PURGE=false

usage() {
  cat <<'EOF'
Usage: sudo ./uninstall.sh [options]

Options:
  --purge     Also remove /var/lib/wireguard-ui and /etc/wireguard-ui
              (never deletes /etc/wireguard)
  -h, --help  Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --purge)
      PURGE=true
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [[ "$(id -u)" -ne 0 ]]; then
  echo "[wireguard-ui] ERROR: Please run as root (e.g. sudo ./uninstall.sh)." >&2
  exit 1
fi

echo "[wireguard-ui] Stopping and disabling wireguard-ui service..."
systemctl disable --now wireguard-ui >/dev/null 2>&1 || true

rm -f /etc/systemd/system/wireguard-ui.service
rm -f /usr/local/bin/wireguard-ui
systemctl daemon-reload >/dev/null 2>&1 || true

if [[ "$PURGE" == true ]]; then
  echo "[wireguard-ui] Removing /var/lib/wireguard-ui and /etc/wireguard-ui..."
  rm -rf /var/lib/wireguard-ui /etc/wireguard-ui
else
  echo "[wireguard-ui] Preserved data in /var/lib/wireguard-ui and config in /etc/wireguard-ui (use --purge to remove)."
fi

echo "[wireguard-ui] Uninstalled. Existing WireGuard configs in /etc/wireguard were not touched."
