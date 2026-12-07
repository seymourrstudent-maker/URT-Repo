#!/usr/bin/env bash
# Start ArduSub SITL inside WSL (Ubuntu) for bluesim-urt running on Windows.
# Usage (from WSL):  bash start_sitl.sh
# First run downloads ArduPilot's prebuilt ArduSub SITL to ~/ardusub-sitl (no sudo needed).
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
PARAMS="$HERE/../../bluesim-urt/vehicles/bluerovheavy/heavy.params"   # 8 thrusters, vectored 6-DOF
BIN_DIR="$HOME/ardusub-sitl"
BIN="$BIN_DIR/ardusub"

if [ ! -x "$BIN" ]; then
  mkdir -p "$BIN_DIR"
  echo "Downloading ArduSub SITL..."
  curl -sSL -o "$BIN" https://firmware.ardupilot.org/Sub/latest/SITL_x86_64_linux_gnu/ardusub
  chmod +x "$BIN"
fi

# Windows (where Godot runs) is the WSL default gateway.
WIN_IP="$(ip route | awk '/^default/ {print $3; exit}')"
echo "Sending thruster outputs to Godot at $WIN_IP:9002"
echo "Connect QGroundControl to TCP 127.0.0.1:5760"

cd "$BIN_DIR"   # SITL keeps eeprom.bin and logs here
exec "$BIN" -S --model "JSON:$WIN_IP" --speedup 1 -I0 \
  --home 33.810313,-118.393867,0.0,270.0 \
  --defaults "$PARAMS"
