#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN_SRC="${SCRIPT_DIR}/wireguard-ui"
SERVICE_SRC="${SCRIPT_DIR}/wireguard-ui.service"
ENV_SRC="${SCRIPT_DIR}/env.example"

BIN_DST="/usr/local/bin/wireguard-ui"
SERVICE_DST="/etc/systemd/system/wireguard-ui.service"
ENV_DIR="/etc/wireguard-ui"
ENV_DST="${ENV_DIR}/env"
DATA_DIR="/var/lib/wireguard-ui"
WG_DIR="/etc/wireguard"

SKIP_DEPS=false
LISTEN_ADDR=""

usage() {
  cat <<'EOF'
Usage: sudo ./install.sh [options]

Options:
  --listen ADDR   Set WG_LISTEN on fresh install (default: 127.0.0.1:8081)
  --skip-deps     Skip installing wireguard-tools and iptables
  -h, --help      Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --listen)
      [[ $# -ge 2 ]] || { echo "Error: --listen requires an address (e.g. 127.0.0.1:8081)" >&2; exit 1; }
      LISTEN_ADDR="$2"
      shift 2
      ;;
    --skip-deps)
      SKIP_DEPS=true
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

log() {
  printf '[wireguard-ui] %s\n' "$*"
}

die() {
  printf '[wireguard-ui] ERROR: %s\n' "$*" >&2
  exit 1
}

[[ "$(uname -s)" == "Linux" ]] || die "This installer only supports Linux."
[[ "$(id -u)" -eq 0 ]] || die "Please run as root (e.g. sudo ./install.sh)."
command -v systemctl >/dev/null 2>&1 || die "systemd (systemctl) is required."

for f in "$BIN_SRC" "$SERVICE_SRC" "$ENV_SRC"; do
  [[ -f "$f" ]] || die "Missing required file in package: $f"
done

if [[ "$SKIP_DEPS" == false ]]; then
  if ! command -v wg >/dev/null 2>&1 || ! command -v wg-quick >/dev/null 2>&1 || ! command -v iptables >/dev/null 2>&1; then
    log "Installing wireguard-tools and iptables..."
    if command -v apt-get >/dev/null 2>&1; then
      DEBIAN_FRONTEND=noninteractive apt-get update -qq
      DEBIAN_FRONTEND=noninteractive apt-get install -y -qq wireguard-tools iptables
    elif command -v dnf >/dev/null 2>&1; then
      dnf install -y -q wireguard-tools iptables
    elif command -v yum >/dev/null 2>&1; then
      yum install -y -q wireguard-tools iptables
    else
      die "Unsupported package manager. Install wireguard-tools and iptables manually, then re-run with --skip-deps."
    fi
  else
    log "Dependencies (wireguard-tools, iptables) are already installed."
  fi
fi

mkdir -p "$DATA_DIR" "$WG_DIR" "$ENV_DIR"
chmod 0700 "$DATA_DIR" "$ENV_DIR"

IS_UPGRADE=false
if systemctl is-active --quiet wireguard-ui 2>/dev/null; then
  IS_UPGRADE=true
  log "Stopping existing wireguard-ui service for upgrade..."
  systemctl stop wireguard-ui
fi

log "Installing binary to ${BIN_DST}..."
install -m 0755 "$BIN_SRC" "$BIN_DST"

if [[ ! -f "$ENV_DST" ]]; then
  log "Creating default environment file at ${ENV_DST}..."
  install -m 0600 "$ENV_SRC" "$ENV_DST"
  if [[ -n "$LISTEN_ADDR" ]]; then
    awk -v addr="$LISTEN_ADDR" '/^WG_LISTEN=/{print "WG_LISTEN=" addr; next} {print}' "$ENV_DST" > "${ENV_DST}.tmp"
    mv "${ENV_DST}.tmp" "$ENV_DST"
    chmod 0600 "$ENV_DST"
  fi
else
  log "Keeping existing environment file at ${ENV_DST}."
  if [[ -n "$LISTEN_ADDR" ]]; then
    log "Note: --listen is ignored during upgrade; edit ${ENV_DST} directly to change WG_LISTEN."
  fi
fi

log "Installing systemd unit to ${SERVICE_DST}..."
install -m 0644 "$SERVICE_SRC" "$SERVICE_DST"

systemctl daemon-reload
systemctl enable --now wireguard-ui

sleep 1
if ! systemctl is-active --quiet wireguard-ui; then
  log "Service failed to start. Recent logs:"
  journalctl -u wireguard-ui -n 20 --no-pager >&2 || true
  exit 1
fi

ACTIVE_LISTEN="$(grep -E '^WG_LISTEN=' "$ENV_DST" | tail -n 1 | cut -d= -f2- || echo "127.0.0.1:8081")"

if [[ "$IS_UPGRADE" == true ]]; then
  log "Upgrade complete!"
else
  log "Installation complete!"
fi

cat <<EOF

  Service : wireguard-ui (active, enabled on boot)
  Listen  : ${ACTIVE_LISTEN}
  Config  : ${ENV_DST}
  Data    : ${DATA_DIR}
  WG Dir  : ${WG_DIR}

  Check status / logs:
    systemctl status wireguard-ui
    journalctl -u wireguard-ui -f

  Reminder:
    1. Allow UDP port 51820 (or your custom WireGuard port) in your firewall / security group.
    2. If using NAT / Full Tunnel, ensure IPv4 forwarding is enabled (net.ipv4.ip_forward=1).
EOF
