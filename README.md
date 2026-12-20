# Pi AirPlay for Tesla (`pi-airplay-tesla`)

Turn a **Raspberry Pi Zero 2 W** (onboard Wi-Fi only) into a headless, standalone **AirPlay video + audio receiver** viewable directly in a **Tesla Model 3** browser over WebRTC (`~0.5s` latency) or fMP4 HLS.

## How It Works

```text
iPhone (AirPlay Screen Mirroring + Audio)
  │  (Wi-Fi AP: Pi-AirPlay @ 10.42.0.1, iPhone keeps 5G/LTE via blank Router/DNS)
  ▼
UxPlay 1.74 (headless)
  ├─ Video (H.264 RTP) ──▶ UDP 127.0.0.1:5004
  └─ Audio (L16 PCM RTP) ─▶ UDP 127.0.0.1:5006
  ▼
airplay-bridge (GStreamer C binary)
  ├─ Video: avdec_h264 → videoscale (1280x720, 1:1 PAR, black sidebars) → videorate (30fps) → v4l2h264enc (GPU hardware, 0 B-frames)
  ├─ Audio: audiomixer (always-on silence + live AirPlay PCM) → opusenc (96 kbps)
  └─ Sync barrier holds both pads until video + audio are ready → mpegtsmux → SRT (127.0.0.1:8890)
  ▼
MediaMTX
  ├─ WebRTC: http://10.42.0.1:8889/airplay  (~0.5s latency, H.264 + Opus)
  └─ HLS:    http://10.42.0.1:8888/airplay  (fMP4 HLS, H.264 + Opus)
```

Also includes:
- `hostapd` + `dnsmasq` + `avahi-daemon` for the standalone `Pi-AirPlay` 2.4 GHz Wi-Fi AP (`10.42.0.1/24`).
- `tesla-204.py` (port 80 HTTP responder) + `dnsmasq` wildcard DNS to spoof offline Wi-Fi connectivity checks (`/generate_204` → `204 No Content`).

---

## Requirements

- **Raspberry Pi Zero 2 W** (512 MB RAM, quad-core ARM64, VideoCore IV hardware H.264 encoder `/dev/video11`).
- **Raspberry Pi OS Lite (64-bit)** flashed with Raspberry Pi Imager (connect to your home Wi-Fi + enable SSH during flashing so `install.sh` can download dependencies before switching to AP mode).
- Power from the Tesla center/rear console USB-C ports (avoid the glovebox USB-A port used by TeslaCam/Sentry).

---

## Installation (Fresh Raspberry Pi OS Lite 64-bit)

SSH into your Pi while it is still connected to your home Wi-Fi:

```bash
git clone <YOUR_REPO_URL> pi-airplay-tesla
cd pi-airplay-tesla
chmod +x install.sh
sudo ./install.sh
```

> [!IMPORTANT]
> Edit the Wi-Fi passphrase in `/etc/hostapd/hostapd.conf` before rebooting (default is `ChangeMe1234`).
> Once you reboot, `wlan0` switches to Access Point mode (`Pi-AirPlay` at `10.42.0.1`) and disconnects from your home Wi-Fi.

---

## Connecting Your Devices

### 1. iPhone (Keeps 5G/LTE Active While Mirroring)
1. Join the **`Pi-AirPlay`** Wi-Fi network.
2. Tap the **`(i)`** next to `Pi-AirPlay` → **Configure IP** → **Manual**:
   - **IP Address:** `10.42.0.50`
   - **Subnet Mask:** `255.255.255.0`
   - **Router:** *(leave blank)*
   - **DNS:** *(leave blank)*
3. Open Control Center → **Screen Mirroring** → select **`Model 3 AirPlay`**.

### 2. Tesla Model 3 (or Laptop for Testing)
1. Connect to **`Pi-AirPlay`** in Wi-Fi settings and enable **"Remain connected in Drive"**.
2. Open the browser and go to:
   - **`http://10.42.0.1:8889/airplay`** *(WebRTC — lowest latency, H.264 + Opus audio)*
   - **`http://10.42.0.1:8888/airplay`** *(fMP4 HLS fallback)*

*(Make sure the URL starts with `http://`, not `https://`.)*

---

## Useful Commands (SSH via `ssh <user>@10.42.0.1`)

Check all services:
```bash
systemctl is-active hostapd dnsmasq avahi-daemon mediamtx uxplay airplay-bridge tesla-204
```

View logs:
```bash
journalctl -u mediamtx -n 20 --no-pager
journalctl -u airplay-bridge -n 20 --no-pager
journalctl -u uxplay -n 20 --no-pager
journalctl -u tesla-204 -n 20 --no-pager
```

Test the offline connectivity responder from a laptop connected to `Pi-AirPlay`:
```bash
curl -i http://connectivitycheck.gstatic.com/generate_204
curl -i http://captive.apple.com/hotspot-detect.html
```

---

## Known Limitations & Notes

- **FairPlay DRM:** Apps like Netflix, Apple TV+, and Prime Video enforce FairPlay DRM over AirPlay and will show a black screen. YouTube, Plex, Jellyfin, Twitch, browser video, and standard screen mirroring work normally.
- **Tesla Offline Wi-Fi Check:** `tesla-204` + `dnsmasq` handles DNS and HTTP `/generate_204` checks. If a Tesla firmware update requires an **HTTPS** internet check to stay joined, add a cheap USB Wi-Fi dongle (or USB-tether your iPhone) to give the Pi upstream internet.
