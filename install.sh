#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
  echo "Please run as root: sudo ./install.sh"
  exit 1
fi

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MEDIAMTX_VERSION="v1.9.3"

echo "==> [1/6] Installing apt dependencies..."
apt-get update
apt-get install -y \
  git cmake build-essential pkg-config wget \
  libssl-dev libavahi-compat-libdnssd-dev libplist-dev \
  libgstreamer1.0-dev libgstreamer-plugins-base1.0-dev \
  gstreamer1.0-plugins-base gstreamer1.0-plugins-good \
  gstreamer1.0-plugins-bad gstreamer1.0-libav \
  hostapd dnsmasq avahi-daemon python3

echo "==> [2/6] Building and installing UxPlay..."
if ! command -v uxplay >/dev/null 2>&1; then
  TMP_UXPLAY="$(mktemp -d)"
  git clone https://github.com/FDH2/UxPlay.git "$TMP_UXPLAY/UxPlay"
  mkdir -p "$TMP_UXPLAY/UxPlay/build"
  cd "$TMP_UXPLAY/UxPlay/build"
  cmake ..
  make -j2
  make install
  cd "$REPO_DIR"
  rm -rf "$TMP_UXPLAY"
else
  echo "UxPlay already installed, skipping build."
fi

echo "==> [3/6] Installing MediaMTX ${MEDIAMTX_VERSION}..."
if ! command -v mediamtx >/dev/null 2>&1; then
  TMP_MTX="$(mktemp -d)"
  wget -O "$TMP_MTX/mediamtx.tar.gz" \
    "https://github.com/bluenviron/mediamtx/releases/download/${MEDIAMTX_VERSION}/mediamtx_${MEDIAMTX_VERSION}_linux_arm64v8.tar.gz"
  tar -xzf "$TMP_MTX/mediamtx.tar.gz" -C "$TMP_MTX"
  install -m 0755 "$TMP_MTX/mediamtx" /usr/local/bin/mediamtx
  rm -rf "$TMP_MTX"
else
  echo "MediaMTX already installed, skipping download."
fi

echo "==> [4/6] Compiling airplay-bridge and installing tesla-204.py..."
gcc "$REPO_DIR/src/airplay-bridge.c" -o /usr/local/bin/airplay-bridge \
  $(pkg-config --cflags --libs gstreamer-1.0)
install -m 0755 "$REPO_DIR/scripts/tesla-204.py" /usr/local/bin/tesla-204.py

echo "==> [5/6] Installing config files and systemd services..."
install -m 0644 "$REPO_DIR/config/mediamtx.yml" /etc/mediamtx.yml
install -m 0644 "$REPO_DIR/config/hostapd.conf" /etc/hostapd/hostapd.conf
install -m 0644 "$REPO_DIR/config/dnsmasq.conf" /etc/dnsmasq.conf
mkdir -p /etc/NetworkManager/conf.d /etc/systemd/network
install -m 0644 "$REPO_DIR/config/unmanaged-wlan0.conf" /etc/NetworkManager/conf.d/unmanaged-wlan0.conf
install -m 0644 "$REPO_DIR/config/10-wlan0.network" /etc/systemd/network/10-wlan0.network

sed -i 's|^#DAEMON_CONF=.*|DAEMON_CONF="/etc/hostapd/hostapd.conf"|' /etc/default/hostapd

for svc in mediamtx.service uxplay.service airplay-bridge.service tesla-204.service; do
  install -m 0644 "$REPO_DIR/systemd/$svc" "/etc/systemd/system/$svc"
done

echo "==> [6/6] Enabling services..."
systemctl daemon-reload
systemctl unmask hostapd
systemctl enable systemd-networkd hostapd dnsmasq avahi-daemon mediamtx uxplay airplay-bridge tesla-204

echo ""
echo "Done! Before rebooting:"
echo "  1. Edit /etc/hostapd/hostapd.conf to set your own wpa_passphrase (default: ChangeMe1234)."
echo "  2. Run 'sudo reboot' to switch wlan0 into Access Point mode (Pi-AirPlay @ 10.42.0.1)."
