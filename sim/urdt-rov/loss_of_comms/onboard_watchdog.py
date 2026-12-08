"""MATE 2027 Task 2.6, Loss of communication: the onboard program.

On the real ROV this runs on the Raspberry Pi, which sits between the tether and the
flight controller (ArduSub). In the simulator it runs on the laptop and talks to ArduSub
SITL the same way.

    topside (QGC / pilot station) --UDP--> [this program] --MAVLink--> ArduSub

What it does:
  1. Passes every message between topside and ArduSub in both directions.
  2. Watches for topside messages. If none arrive for --timeout seconds after the link
     was up, communication is lost.
  3. Takes over: switches ArduSub to MANUAL, arms, and drives straight up at full
     vertical thrust until the ROV is at the surface.
  4. Signals that it surfaced: turns the ROV lights on (joystick button 14 =
     "lights brighter" in heavy.params) and sends a STATUSTEXT message.

ArduSub disarms about 2.5-3 s after topside goes quiet (FS_GCS_ENABLE=2,
FS_PILOT_INPUT=2). The default --timeout of 1.5 s takes over before that, and the
program's own MANUAL_CONTROL messages keep ArduSub's failsafes satisfied from then on.

Sim:      python onboard_watchdog.py --surface-alt 6.885
Real ROV: python onboard_watchdog.py --autopilot <flight controller link>   (surface-alt 0)
"""
import argparse
import os
import time

os.environ.setdefault("MAVLINK20", "1")   # lights are servo 10, only in MAVLink 2 messages
from pymavlink import mavutil  # noqa: E402

GCS_SYSID = 255             # ArduSub only takes stick input from SYSID_MYGCS (255)
LIGHTS_BRIGHTER_BUTTON = 14  # BTN14_FUNCTION = lights1_brighter in heavy.params
LIGHT_STEPS = 8             # presses from off to full brightness


def log(msg):
    print(time.strftime("%H:%M:%S"), msg, flush=True)


class Watchdog:
    def __init__(self, args):
        self.args = args
        self.ap = mavutil.mavlink_connection(args.autopilot, source_system=GCS_SYSID,
                                             source_component=mavutil.mavlink.MAV_COMP_ID_ONBOARD_COMPUTER)
        self.top = mavutil.mavlink_connection(args.topside, source_system=GCS_SYSID,
                                              source_component=mavutil.mavlink.MAV_COMP_ID_ONBOARD_COMPUTER)
        self.state = "WAITING"      # WAITING -> LINKED -> ASCENDING -> SURFACED
        self.last_topside = None
        self.alt = None
        self.alt_time = 0.0
        self.best_alt = None
        self.best_alt_time = 0.0
        self.button_step = 0
        self.last_text = 0.0
        self.t_lost = None

    # ---- links -------------------------------------------------------------
    def pump(self):
        """Forward traffic both ways and remember what we need from it."""
        while True:
            try:
                msg = self.top.recv_msg()
            except OSError:
                # Windows reports "connection reset" on UDP when topside vanishes.
                # That IS the event we watch for, so never let it stop the program.
                continue
            if msg is None:
                break
            if msg.get_type() == "BAD_DATA":
                continue
            if self.state in ("WAITING", "LINKED"):
                self.ap.write(msg.get_msgbuf())   # once we take over, topside is ignored
            if msg.get_type() in ("HEARTBEAT", "MANUAL_CONTROL"):
                self.last_topside = time.time()
                if self.state == "WAITING":
                    self.state = "LINKED"
                    log("Topside link is up")
        while True:
            msg = self.ap.recv_msg()
            if msg is None:
                break
            if msg.get_type() == "BAD_DATA":
                continue
            if self.state in ("WAITING", "LINKED"):   # udpin only sends once topside has spoken
                try:
                    self.top.write(msg.get_msgbuf())
                except OSError:
                    pass
            if msg.get_type() == "VFR_HUD":
                self.alt, self.alt_time = msg.alt, time.time()

    def stick(self, z, buttons=0):
        """z: 0 = full down, 500 = neutral, 1000 = full up."""
        self.ap.mav.manual_control_send(self.ap.target_system, 0, 0, z, 0, buttons)

    def depth(self):
        return None if self.alt is None else self.args.surface_alt - self.alt

    # ---- take over ---------------------------------------------------------
    def take_over(self):
        self.state = "ASCENDING"
        self.t_lost = time.time()
        log("Communication lost (%.1f s with no topside messages). Surfacing." % self.args.timeout)
        self.ap.mav.statustext_send(mavutil.mavlink.MAV_SEVERITY_WARNING, b"Comms lost: onboard surfacing")
        self.ap.set_mode("MANUAL")
        self.ap.mav.command_long_send(self.ap.target_system, self.ap.target_component,
                                      mavutil.mavlink.MAV_CMD_COMPONENT_ARM_DISARM, 0, 1, 21196, 0, 0, 0, 0, 0)
        self.best_alt, self.best_alt_time = self.alt, time.time()

    def surfaced(self):
        d = self.depth()
        if d is not None and d <= self.args.surfaced_depth:
            return True
        # Fallback: still pushing up but no longer rising for 4 s (pinned at the surface).
        if self.alt is not None:
            if self.best_alt is None or self.alt > self.best_alt + 0.02:
                self.best_alt, self.best_alt_time = self.alt, time.time()
            elif time.time() - self.best_alt_time > 4 and time.time() - self.t_lost > 6:
                return True
        return False

    def run(self):
        log("Onboard watchdog running. Autopilot %s, topside %s" % (self.args.autopilot, self.args.topside))
        self.ap.wait_heartbeat(timeout=30)
        self.ap.mav.request_data_stream_send(self.ap.target_system, self.ap.target_component,
                                             mavutil.mavlink.MAV_DATA_STREAM_ALL, 10, 1)
        last_send = 0.0
        while True:
            self.pump()
            now = time.time()
            if self.state == "LINKED" and now - self.last_topside > self.args.timeout:
                self.take_over()
            if now - last_send < 0.1:          # 10 Hz control loop
                time.sleep(0.01)
                continue
            last_send = now
            if self.state == "ASCENDING":
                self.stick(1000)
                if self.surfaced():
                    self.state = "SURFACED"
                    self.last_text = now
                    log("Surfaced %.1f s after the cut (depth %.2f m). Lights on." %
                        (now - self.t_lost + self.args.timeout, self.depth() or 0))
                    self.ap.mav.statustext_send(mavutil.mavlink.MAV_SEVERITY_WARNING, b"ROV SURFACED after comms loss")
            elif self.state == "SURFACED":
                # Light up: press "lights brighter" LIGHT_STEPS times (press, release, ...),
                # then keep a little up-thrust so the ROV stays at the surface.
                if self.button_step < LIGHT_STEPS * 2:
                    pressed = self.button_step % 2 == 0
                    self.stick(600, (1 << LIGHTS_BRIGHTER_BUTTON) if pressed else 0)
                    self.button_step += 1
                else:
                    self.stick(600)
                    if now - self.last_text > 10:      # repeat the message every 10 s
                        self.last_text = now
                        self.ap.mav.statustext_send(mavutil.mavlink.MAV_SEVERITY_WARNING, b"ROV SURFACED after comms loss")


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--autopilot", default="tcp:127.0.0.1:5762", help="MAVLink link to ArduSub")
    p.add_argument("--topside", default="udpin:0.0.0.0:14660", help="where topside connects (the tether)")
    p.add_argument("--timeout", type=float, default=1.5, help="seconds of silence that count as lost comms")
    p.add_argument("--surface-alt", type=float, default=0.0,
                   help="ArduSub altitude at the water surface (0 on the real ROV; 6.885 in the MATE sim pool)")
    p.add_argument("--surfaced-depth", type=float, default=0.35, help="depth (m) that counts as surfaced")
    Watchdog(p.parse_args()).run()


if __name__ == "__main__":
    main()
