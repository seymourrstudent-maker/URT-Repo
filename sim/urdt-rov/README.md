# Our ROV in the simulator

This folder holds the pieces needed to put **our** 2027 ROV into the simulator in `../bluesim-urt` (Godot 3.2.3 + ArduSub SITL).

## What is here

| File | What it is |
|---|---|
| `models/arm_small.obj` | Small arm (electric linear actuator + claw), from `Arm_Small-Assembly.step`. About 0.06 × 0.06 × 0.32 m. |
| `models/enclosure_hn-88-13.obj` | Electronics enclosure HN-88-13, from `HN-88-13.STEP`. About 0.28 × 0.20 × 0.10 m. |
| `cameras.json` | The 3 cameras (front, down, arm): field of view, and first-guess positions. |
| `tools/step2obj.py` | Turns a STEP file into an OBJ in metres, Y-up (Godot's axes). Needs `pip install cadquery-ocp`. |

The CAD came from the Mechanical Division SharePoint (CAD Files, Dec 7, 2026).

## Why start from bluesim-urt

Its "BlueRov2 Heavy" vehicle already has **8 thrusters** in the vectored 6-DOF layout, a gripper (keys 3/4), camera tilt (5/6) and lights (1/2). Our chassis also has 8 Blue Robotics T200s on side and diagonal mounts, so the same ArduSub frame (`-f vectored_6dof`) and controls work for us.

## Plan

1. **Get the chassis as STEP.** The chassis is only in SolidWorks (`Chassis.SLDASM`), which we can't convert here. Ask Mechanical (Ben) to export `Chassis.STEP`, then run `tools/step2obj.py` on it.
2. **Make our vehicle.** Copy `bluesim-urt/vehicles/bluerovheavy/` to `vehicles/urdt_rov/`. Swap its meshes for our chassis, enclosure and arm. Move the 8 thruster nodes to where the T200s sit in our CAD. Set mass and buoyancy once Mechanical has weights.
3. **Add our cameras.** Put 3 Camera nodes on the vehicle using `cameras.json`. Stream them out like the real ROV will, so topside code can't tell sim from real.
4. **Build the MATE 2027 course.** A pool level with the task props (transect rope with numbers, seagrass grid, docking port with AprilTag). MATE lists its own simulator (PaleBlue), CAD and practice videos on the PIONEER page, but they aren't posted yet; use them when they are.
5. **Test our code in the sim before the pool:**
   - Task 2.6 loss of comms: cut the tether link in the sim, check the ROV surfaces by itself and turns on its lights.
   - Task 2.4 docking: drive in using the AprilTag seen from the port's upward camera.
   - Pilot practice with the real topside controls and 3 camera feeds.

## Running the sim (Windows + WSL Ubuntu)

Tested Dec 7, 2026 on Windows 11 with WSL Ubuntu 24.04.

1. **Godot 3.2.3** (exactly this version): download `Godot_v3.2.3-stable_win64.exe.zip` from the Godot GitHub releases and unzip it anywhere.
2. **QGroundControl**: install from qgroundcontrol.com.
3. **Start ArduSub** in a WSL terminal:
   ```
   bash "/mnt/c/<path to URT-Repo>/sim/urdt-rov/tools/start_sitl.sh"
   ```
   The first run downloads ArduSub 4.5.7 SITL (no sudo needed). Leave this terminal open.
4. **Start the sim**: `Godot_v3.2.3-stable_win64.exe --path <URT-Repo>/sim/bluesim-urt`. The first launch downloads a few ArduSub files; wait for "SITL is running", then click **POOL**. If Windows asks about the firewall, click **Allow**.
5. **Open QGroundControl.** It connects by itself (UDP 14550) and shows "Ready To Fly". Arm and drive with a gamepad.

### Cameras in the sim

Press **C** to cycle: **Front → Down → Arm → Chase view**. A label at the bottom of the screen (and the window title) shows the camera number, name and use. In the top-right corner view and in Chase view the ROV shows guide arrows: red X forward, green Y left, blue Z up, and a yellow arrow along each camera’s view.

- **FrontCam**: front center, 82° view, tilts 0–30° down (keys 5/6, or the camera tilt from QGroundControl). Starts at 15°.
- **DownCam**: bottom center, looking down and leaned 15° forward (top of the picture is ahead of the ROV).
- **ArmCam**: below the frame beside the gripper, about 0.5 m behind the claw, looking along it.

They are on the stock BlueROV2 Heavy body for now (the sim's model is about twice the real BlueROV size), so positions are approximate. Move them to match `cameras.json` once our own chassis is in the sim. The old in-dome camera (`Camera`) is kept in the scene but no longer used.

Scripts (for autonomy tests) can talk MAVLink to ArduSub on **TCP 127.0.0.1:5762** with system ID 255.

**Gotchas we hit:**
- Use ArduSub **4.5.x**. Newer builds (4.7, master) send thruster values the sim can't use.
- `heavy.params` needs `MOT_PWM_MIN 1100` / `MOT_PWM_MAX 1900` (already set). With 0/0 the ROV barely moves.
- Don't put QGroundControl on TCP 5760: ArduSub SITL shuts down when the client on its first port disconnects.

## Still to confirm

- Camera mount positions (Mechanical is placing them; `cameras.json` positions are estimates).
- Arm travel: the CAD has 50 mm, the docs say 100 mm.
- Enclosure position on the chassis.
