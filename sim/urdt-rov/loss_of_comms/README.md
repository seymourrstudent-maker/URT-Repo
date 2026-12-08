# Task 2.6: Loss of communication (simulator test)

MATE 2027 Task 2.6 cuts communication while the ROV sits on the bottom. The scoring:

| What happens | Points |
|---|---|
| An onboard program notices the cut and drives the ROV to the surface by itself | 20 |
| (instead) a timed program started before the cut | 10 |
| (instead) the ROV just floats up | 5 |
| The ROV signals that it surfaced (lights or a message) | 5 |
| Written protocol (due May 20, 2027) | 5 |

This folder is our 20 + 5 point attempt, tested in the sim. Before relying on it, check the
final manual for whether the program has to be our own code (this is), and whether the
signal has to be visible to the judge (lights) or a message is enough (we do both).

## How it works

On the real ROV the Raspberry Pi sits between the tether and the flight controller.
`onboard_watchdog.py` is the program that runs there:

```
topside (pilot station) --tether/UDP--> onboard_watchdog.py --MAVLink--> ArduSub
```

1. It passes all traffic between topside and ArduSub.
2. If topside sends nothing (no HEARTBEAT or MANUAL_CONTROL) for 1.5 s, communication is lost.
3. It switches ArduSub to MANUAL, arms, and drives straight up at full vertical thrust.
4. At the surface it turns the lights on full (presses "lights brighter", joystick
   button 14, 8 times), holds light up-thrust, and sends `ROV SURFACED after comms loss`
   every 10 s.

ArduSub's own failsafes (`FS_GCS_ENABLE=2`, `FS_PILOT_INPUT=2`) disarm about 2.5-3 s after
topside goes quiet. The watchdog takes over at 1.5 s, before that.

## Run it in the sim

1. Start ArduSub SITL in WSL (`tools/start_sitl.sh`) and the Godot sim, and open **MATE 2027 Pool**.
2. Start the onboard program:
   ```
   python onboard_watchdog.py --surface-alt 6.885
   ```
   (`6.885` is ArduSub's altitude at the sim's water surface. On the real ROV leave it at 0.)
3. In another terminal, run the test:
   ```
   python run_task26_test.py
   ```
   It plays the pilot station (arms, dives to the floor, then goes silent = the cut) and the
   judge (watches on the read-only port TCP 5763 and times the ascent).
4. Stop the watchdog with Ctrl+C when done. Once it has taken over it ignores topside until
   it is restarted, so the pilot can't fight it.

Needs `pymavlink` (`pip install pymavlink`).

## Result (Dec 8, 2026, sim)

```
Floor depth before the cut: 4.87 m
Reached the surface:        9.0 s after the cut
Lights output (servo 10):   0 -> 1900 us (1100 off, 1900 full)
Messages after the cut:     ['Comms lost: onboard surfacing', 'ROV SURFACED after comms loss']
ArduSub armed at the end:   True
```

Without the watchdog, ArduSub disarmed on its own failsafe and the sim ROV drifted up to
only 2.03 m in 60 s. The sim's buoyancy isn't tuned to our real ROV, so treat that number
as a sim result only.

## Still to do for the real ROV

- Run the watchdog on the Pi as a service, between the tether and the flight controller
  (or as a BlueOS extension).
- Confirm with Electrical which output drives the real lights; update `LIGHTS_BRIGHTER_BUTTON`
  or switch to a relay command.
- Depth on the real ROV comes from the Bar30 sensor, so `--surface-alt 0` and check
  `--surfaced-depth`.
- Test the cut for real in the pool by unplugging the tether at the topside end.
