#!/usr/bin/env bash
# Start ArduSub SITL inside WSL (Ubuntu) for bluesim-urt running on Windows.
# Usage (from WSL):  bash start_sitl.sh
# First run downloads ArduPilot's prebuilt ArduSub 4.5.7 SITL to ~/ardusub-sitl (no sudo needed).
# Newer ArduSub (4.7+, master) misbehaves with this sim; stay on 4.5.x.
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
PARAMS="$HERE/../../bluesim-urt/vehicles/bluerovheavy/heavy.params"   # 8 thrusters, vectored 6-DOF
BIN_DIR="$HOME/ardusub-sitl"
BIN="${ARDUSUB_BIN:-$BIN_DIR/ardusub-4.5.7}"   # 4.5.7 matches bluesim-urt; set ARDUSUB_BIN to try another build

if [ ! -x "$BIN" ]; then
  mkdir -p "$BIN_DIR"
  echo "Downloading ArduSub SITL..."
  curl -sSL -o "$BIN" https://firmware.ardupilot.org/Sub/stable-4.5.7/SITL_x86_64_linux_gnu/ardusub
  chmod +x "$BIN"
fi

# Windows (where Godot runs) is the WSL default gateway.
WIN_IP="$(ip route | awk '/^default/ {print $3; exit}')"
echo "Sending thruster outputs to Godot at $WIN_IP:9002"
echo "QGroundControl connects by itself (UDP 14550). Scripts can use TCP 127.0.0.1:5762."

cd "$BIN_DIR"   # SITL keeps eeprom.bin and logs here
# SERIAL0 goes to QGroundControl over UDP: SITL exits if a TCP client on SERIAL0 disconnects,
# and UDP needs no "wait for connection". SERIAL1 stays on TCP 5762 for our own scripts.
exec "$BIN" --model "JSON:$WIN_IP" --speedup 1 -I0 \
  --serial0 "udpclient:$WIN_IP:14550" \
  --home 33.810313,-118.393867,0.0,270.0 \
  --defaults "$PARAMS"
