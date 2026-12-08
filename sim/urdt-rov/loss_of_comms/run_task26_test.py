"""Run MATE Task 2.6 (loss of communication) in the simulator and score it.

Start ArduSub SITL, the Godot sim (MATE 2027 Pool) and onboard_watchdog.py first.
This script then plays two roles:

  Pilot station: connects to the watchdog the way topside does over the tether, arms,
                 drives the ROV down to the pool floor, then cuts communication by going
                 silent.
  Judge:         watches the ROV on a separate read-only ArduSub port (TCP 5763) and
                 reports how long it takes to reach the surface and whether the lights
                 came on.

    python run_task26_test.py
"""
import argparse
import os
import threading
import time

os.environ.setdefault("MAVLINK20", "1")   # lights are servo 10, only in MAVLink 2 messages
from pymavlink import mavutil  # noqa: E402

LIGHTS_SERVO = 10   # SERVO10_FUNCTION = 181 (lights1) in heavy.params


class Judge:
    """Read-only view of the ROV. Not part of the tether, so it still sees after the cut."""

    def __init__(self, link, surface_alt):
        self.m = mavutil.mavlink_connection(link, source_system=250)
        self.m.wait_heartbeat(timeout=30)
        self.m.mav.request_data_stream_send(self.m.target_system, self.m.target_component,
                                            mavutil.mavlink.MAV_DATA_STREAM_ALL, 10, 1)
        self.surface_alt = surface_alt
        self.alt = None
        self.lights = None
        self.armed = False
        self.texts = []
        threading.Thread(target=self._read, daemon=True).start()

    def _read(self):
        while True:
            msg = self.m.recv_match(blocking=True, timeout=1)
            if msg is None:
                continue
            t = msg.get_type()
            if t == "VFR_HUD":
                self.alt = msg.alt
            elif t == "SERVO_OUTPUT_RAW":
                self.lights = getattr(msg, "servo%d_raw" % LIGHTS_SERVO)
            elif t == "HEARTBEAT" and msg.get_srcSystem() == self.m.target_system and msg.get_srcComponent() == 1:
                self.armed = bool(msg.base_mode & mavutil.mavlink.MAV_MODE_FLAG_SAFETY_ARMED)
            elif t == "STATUSTEXT":
                self.texts.append((time.time(), msg.text))

    def depth(self):
        return None if self.alt is None else self.surface_alt - self.alt


class PilotStation:
    """Topside: heartbeat at 1 Hz and stick input at 10 Hz, sent down the 'tether'."""

    def __init__(self, link):
        # pymavlink's "udpout" binds the destination port number on Windows, which clashes
        # with the watchdog on the same PC. Listen on any free port and aim at the watchdog.
        host, port = link.split(":")[-2:]
        self.m = mavutil.mavlink_connection("udpin:0.0.0.0:0", source_system=255, source_component=190)
        watchdog = (host, int(port))
        self.m.clients = {watchdog}
        self.m.clients_last_alive = {watchdog: time.time()}
        self.z = 500
        self.connected = True
        threading.Thread(target=self._send, daemon=True).start()

    def _send(self):
        last_hb = 0
        while self.connected:
            if time.time() - last_hb > 1:
                last_hb = time.time()
                self.m.mav.heartbeat_send(mavutil.mavlink.MAV_TYPE_GCS, mavutil.mavlink.MAV_AUTOPILOT_INVALID, 0, 0, 0)
            self.m.mav.manual_control_send(1, 0, 0, self.z, 0, 0)
            self.m.recv_msg()   # drain what the watchdog forwards up
            time.sleep(0.1)

    def command(self, cmd, *params):
        p = list(params) + [0] * (7 - len(params))
        self.m.mav.command_long_send(1, 1, cmd, 0, *p)

    def cut(self):
        self.connected = False
        time.sleep(0.2)
        self.m.close()


def wait_for(cond, timeout):
    t0 = time.time()
    while time.time() - t0 < timeout:
        if cond():
            return True
        time.sleep(0.1)
    return False


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--tether", default="127.0.0.1:14660", help="the watchdog's topside port")
    ap.add_argument("--judge", default="tcp:127.0.0.1:5763", help="read-only ArduSub port")
    ap.add_argument("--surface-alt", type=float, default=6.885, help="ArduSub altitude at the sim water surface")
    ap.add_argument("--limit", type=float, default=60, help="seconds allowed to surface after the cut")
    a = ap.parse_args()

    judge = Judge(a.judge, a.surface_alt)
    wait_for(lambda: judge.alt is not None, 10)
    print("Start depth: %.2f m" % judge.depth())

    pilot = PilotStation(a.tether)
    time.sleep(2)   # let the watchdog see the link come up
    print("Pilot: MANUAL mode, arm, dive to the floor")
    pilot.command(mavutil.mavlink.MAV_CMD_DO_SET_MODE, mavutil.mavlink.MAV_MODE_FLAG_CUSTOM_MODE_ENABLED, 19)  # 19 = MANUAL
    pilot.command(mavutil.mavlink.MAV_CMD_COMPONENT_ARM_DISARM, 1, 21196)
    wait_for(lambda: judge.armed, 5)
    pilot.z = 0   # full down
    # On the floor when the depth stops increasing for 2 s.
    best, best_t, t0 = -1, time.time(), time.time()
    while time.time() - t0 < 40:
        d = judge.depth()
        if d is not None and d > best + 0.03:
            best, best_t = d, time.time()
        elif time.time() - best_t > 2 and best > 1:
            break
        time.sleep(0.1)
    pilot.z = 300  # gentle down, sitting on the bottom
    time.sleep(2)
    floor = judge.depth()
    print("On the bottom at %.2f m. Cutting communication now." % floor)

    t_cut = time.time()
    lights_before = judge.lights
    pilot.cut()

    surfaced_at = None
    min_depth = floor
    while time.time() - t_cut < a.limit:
        d = judge.depth()
        if d is not None:
            min_depth = min(min_depth, d)
            if surfaced_at is None and d <= 0.35:
                surfaced_at = time.time() - t_cut
        if surfaced_at is not None and judge.lights and judge.lights > 1500 and time.time() - t_cut > surfaced_at + 2:
            break
        time.sleep(0.1)

    print()
    print("=== Task 2.6 result (sim) ===")
    print("Floor depth before the cut: %.2f m" % floor)
    if surfaced_at is not None:
        print("Reached the surface:        %.1f s after the cut" % surfaced_at)
    else:
        print("Did NOT surface within %.0f s (shallowest %.2f m)" % (a.limit, min_depth))
    print("Lights output (servo %d):   %s -> %s us (1100 off, 1900 full)" % (LIGHTS_SERVO, lights_before, judge.lights))
    msgs = [t for (ts, t) in judge.texts if ts >= t_cut]
    print("Messages after the cut:     %s" % (msgs[-4:] or "none"))
    print("ArduSub armed at the end:   %s" % judge.armed)


if __name__ == "__main__":
    main()
