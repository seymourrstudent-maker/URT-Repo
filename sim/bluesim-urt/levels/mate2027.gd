# MATE ROV 2027 PIONEER practice pool.
#
# Builds a flat-bottom pool at the World Championship depth (5.18 m, OPER-005)
# and places stand-in props for each product demonstration task, using the
# sizes and colors given in the 2027 PIONEER manual. The manual does not give
# pool length/width or where each prop sits, so the 25 m x 15 m footprint and
# the layout below are our own assumptions. Swap in the official layout when
# MATE releases the prop building instructions. See README "MATE 2027 pool".
#
# Props are static (they don't move when the ROV pushes them).
extends Spatial

const TEX_DIR = "res://scenery/mate2027/"

# Water surface comes from scenery/scene.tscn (water node, global y).
const SURFACE = 6.885
const DEPTH = 5.18                      # OPER: World Championship pool depth
const FLOOR = SURFACE - DEPTH           # flat bottom (OPER-005)
const POOL_X = 12.5                     # half length (assumed 25 m)
const POOL_Z = 7.5                      # half width  (assumed 15 m)
const DECK = SURFACE + 0.05             # water at deck level (OPER-006)
# The ROV starts at the surface in the north-west corner, facing south across the
# pool toward Task 1.1. Its 14.7 m tether trails south, so starting by the north
# wall keeps the whole tether inside the 15 m wide pool.
const ROV_START = Vector3(-10.0, SURFACE - 0.3, 7.0)

# Pipe radii (outside diameter / 2), meters.
const P05 = 0.0107   # 1/2" PVC
const P10 = 0.0167   # 1"
const P15 = 0.0242   # 1 1/2"
const P20 = 0.0302   # 2"
const P30 = 0.0445   # 3"
const P40 = 0.0572   # 4"

const WHITE = Color(0.95, 0.95, 0.95)
const PVC = Color(0.92, 0.92, 0.9)
const GREEN = Color(0.1, 0.6, 0.15)
const BLACK = Color(0.05, 0.05, 0.05)
const YELLOW = Color(0.95, 0.85, 0.1)
const ORANGE = Color(1.0, 0.5, 0.05)
const RED = Color(0.85, 0.1, 0.1)
const BLUE = Color(0.1, 0.3, 0.9)
const BROWN = Color(0.45, 0.3, 0.15)

var _mats = {}


func _ready():
	_build_pool()
	_task_1_1()
	_task_1_3()
	_task_2_1()
	_task_2_2()
	_task_2_4()
	_task_2_5()
	_deck_items()
	_place_rov()


# ---------------------------------------------------------------- pool shell

func _build_pool():
	var shell = _group(self, "PoolShell")
	# Floor: pale tile, flat (OPER-005).
	_box(shell, "Floor", Vector3(POOL_X * 2, 0.5, POOL_Z * 2),
		Vector3(0, FLOOR - 0.25, 0), Color(0.72, 0.84, 0.9))
	# Walls + deck: solid blocks around the pool, top at deck level.
	var h = DECK - (FLOOR - 0.5)
	var y = (DECK + FLOOR - 0.5) / 2.0
	var deck = Color(0.8, 0.78, 0.74)
	_box(shell, "DeckNorth", Vector3(55, h, 15), Vector3(0, y, POOL_Z + 7.5), deck)
	_box(shell, "DeckSouth", Vector3(55, h, 15), Vector3(0, y, -POOL_Z - 7.5), deck)
	_box(shell, "DeckEast", Vector3(15, h, POOL_Z * 2), Vector3(POOL_X + 7.5, y, 0), deck)
	_box(shell, "DeckWest", Vector3(15, h, POOL_Z * 2), Vector3(-POOL_X - 7.5, y, 0), deck)
	# Dark lane lines on the floor (every 2.5 m) to help judge distance.
	var lane = _mat(Color(0.1, 0.15, 0.45))
	var z = -POOL_Z + 2.5
	while z < POOL_Z:
		_quad(shell, Vector2(POOL_X * 2 - 2, 0.25), Vector3(0, FLOOR + 0.002, z), lane)
		z += 2.5


# ---------------------------------------------------------------- Task 1.1
# Seagrass restoration, water sample, crab traps.

func _task_1_1():
	var t = _group(self, "Task1_1_Seagrass")
	# 8 m transect rope on the bottom with ten 2" numbers (0-9).
	var x0 = -11.0
	var rz = -3.0
	_pipe_x(t, x0, x0 + 8.0, FLOOR + 0.006, rz, 0.006, YELLOW)
	for i in range(10):
		var plate = _tex_mat("number_%d" % i)
		_quad(t, Vector2(0.12, 0.12), Vector3(x0 + 0.4 + 0.8 * i, FLOOR + 0.004, rz - 0.12), plate, PI)
	# Two 30x30 cm black squares on the rope (seedling planting spots).
	_pvc_square(t, Vector3(x0 + 2.4, FLOOR, rz + 0.2), 0.30, BLACK)
	_pvc_square(t, Vector3(x0 + 5.6, FLOOR, rz + 0.2), 0.30, BLACK)
	# Healthy seagrass bed: 30x30 green square, brown 1/2" tee, green pipe cleaners.
	var bed = Vector3(-9.5, FLOOR, -4.5)
	_pvc_square(t, bed, 0.30, GREEN)
	_cyl(t, P05, 0.12, bed + Vector3(0, 0.06, 0), BROWN)
	_cyl(t, P05, 0.20, bed + Vector3(0, 0.12, 0), BROWN, Vector3(0, 0, 90))
	for i in range(6):
		var a = i * PI / 3.0
		_cyl(t, 0.003, 0.18, bed + Vector3(cos(a) * 0.08, 0.2, sin(a) * 0.08), GREEN)
	# 10x10 grid laminated sheet (count the green cells for the seagrass estimate).
	_quad(t, Vector2(0.6, 0.6), Vector3(-7.0, FLOOR + 0.004, -4.5), _tex_mat("seagrass_grid"))
	# Water sample: 2" pipe on a 1/2" base with a 3" end cap and a rope loop.
	var ws = Vector3(-4.5, FLOOR, -4.5)
	_pvc_square(t, ws, 0.25, PVC)
	_cyl(t, P20, 0.30, ws + Vector3(0, 0.15, 0), PVC)
	_cyl(t, P30, 0.06, ws + Vector3(0, 0.32, 0), PVC)
	_cyl(t, 0.005, 0.15, ws + Vector3(0, 0.42, 0), YELLOW)
	# Crab trap inside a 40x40 yellow square.
	var ct = Vector3(-6.0, FLOOR, -1.2)
	_pvc_square(t, ct, 0.40, YELLOW)
	_crab_trap(t, ct)


func _crab_trap(parent, at):
	var trap = _group(parent, "CrabTrap")
	var s = 0.25
	for dx in [-s / 2, s / 2]:
		for dz in [-s / 2, s / 2]:
			_cyl(trap, P05, s, at + Vector3(dx, s / 2, dz), PVC)
	_pvc_square(trap, at + Vector3(0, s, 0), s, PVC)
	_pvc_square(trap, at, s, PVC)
	var mesh = _mat(Color(0.1, 0.5, 0.1, 0.45))
	_box(trap, "Mesh", Vector3(s, s, s), at + Vector3(0, s / 2, 0), mesh.albedo_color, false, mesh)
	# U-bolt handle on top.
	_cyl(trap, 0.005, 0.08, at + Vector3(0, s + 0.04, 0), Color(0.6, 0.6, 0.6))


# ---------------------------------------------------------------- Task 1.3
# Ocean observing node: generator near the orange square, sensor to the red square.

func _task_1_3():
	var t = _group(self, "Task1_3_Node")
	var orange = Vector3(-2.0, FLOOR, -4.0)
	_pvc_square(t, orange, 0.35, ORANGE)
	# Generator (within 1 m of orange square): 1/2" frame, 3" port, corrugated cover.
	var g = Vector3(-1.2, FLOOR, -4.6)
	_frame(t, g, Vector3(0.30, 0.20, 0.30), PVC)
	_box(t, "GeneratorCover", Vector3(0.30, 0.005, 0.30), g + Vector3(0, 0.2, 0), WHITE)
	_cyl(t, P30, 0.08, g + Vector3(0.19, 0.1, 0), PVC, Vector3(0, 0, 90))
	_cyl(t, P05, 0.10, g + Vector3(0, 0.25, 0), PVC, Vector3(0, 0, 90))
	# Red 50x50 square (within 1 m of orange) where the sensor goes.
	_pvc_square(t, Vector3(-2.0, FLOOR, -3.0), 0.50, RED)
	# Pressure/tilt sensor sitting on a 1/2" PVC green-mesh platform.
	var p = Vector3(-0.5, FLOOR, -2.5)
	_frame(t, p, Vector3(0.40, 0.15, 0.40), PVC)
	_box(t, "PlatformMesh", Vector3(0.40, 0.005, 0.40), p + Vector3(0, 0.15, 0), GREEN)
	var top = p + Vector3(0, 0.155, 0)
	for i in range(3):
		var a = i * TAU / 3.0
		_cyl(t, P05, 0.20, top + Vector3(cos(a) * 0.1, 0.1, sin(a) * 0.1), PVC)
	_cyl(t, P10, 0.12, top + Vector3(0, 0.26, 0), PVC)
	_cyl(t, P15, 0.06, top + Vector3(0.05, 0.36, 0), PVC, Vector3(0, 0, 90))
	_cyl(t, 0.015, 0.01, top + Vector3(0, 0.33, 0), Color(0.6, 1.0, 0.4))   # bubble level


# ---------------------------------------------------------------- Task 2.1
# Solar panel swap, breaker, main power plug.

func _task_2_1():
	var t = _group(self, "Task2_1_Solar")
	var s = Vector3(3.0, FLOOR, -3.0)
	# Stand and framework: two 1/2" pipes about 3.5 cm apart hold the panel.
	_frame(t, s, Vector3(0.6, 0.4, 0.4), PVC)
	for dz in [-0.0175, 0.0175]:
		_pipe_x(t, s.x - 0.3, s.x + 0.3, s.y + 0.45, s.z + dz, P05, PVC)
	# Damaged panel installed (tilted), on 2" pipe with a U-bolt.
	var panel = MeshInstance.new()
	panel.mesh = QuadMesh.new()
	panel.mesh.size = Vector2(0.45, 0.30)
	panel.material_override = _tex_mat("solar_panel_damaged")
	panel.transform = Transform(Basis(Vector3(1, 0, 0), deg2rad(-60)), s + Vector3(0, 0.55, 0.02))
	t.add_child(panel)
	_cyl(t, P20, 0.45, s + Vector3(0, 0.45, 0), PVC, Vector3(0, 0, 90))
	# Breaker: 1/2" handle that turns 90 deg, blue LED.
	_cyl(t, P05, 0.12, s + Vector3(0.45, 0.30, 0), PVC, Vector3(90, 0, 0))
	_led(t, s + Vector3(0.45, 0.42, 0), BLUE)
	# Main power: 3" socket, green LED; the 2" plug starts beside it.
	_cyl(t, P30, 0.10, s + Vector3(-0.45, 0.05, 0), PVC)
	_led(t, s + Vector3(-0.45, 0.14, 0), GREEN)
	_cyl(t, P20, 0.15, s + Vector3(-0.65, 0.03, 0.2), PVC, Vector3(0, 0, 90))


# ---------------------------------------------------------------- Task 2.2
# Blue 1x1 m square; the tool is thrown in from the deck.

func _task_2_2():
	var t = _group(self, "Task2_2_Tool")
	_pvc_square(t, Vector3(6.0, FLOOR, 0.0), 1.0, BLUE)


# ---------------------------------------------------------------- Task 2.4
# Docking bay: 4" pipe on a 1/2" base, upward-looking camera inside.

func _task_2_4():
	var t = _group(self, "Task2_4_Dock")
	var d = Vector3(9.0, FLOOR, -3.0)
	_pvc_square(t, d, 0.40, PVC)
	_cyl(t, P40, 0.45, d + Vector3(0, 0.225, 0), PVC)
	_cyl(t, 0.02, 0.02, d + Vector3(0, 0.44, 0), BLACK)   # camera lens


# ---------------------------------------------------------------- Task 2.5
# SGANT port: 1/2" PVC with a corrugated slot, 1 1/4" link port.

func _task_2_5():
	var t = _group(self, "Task2_5_SGANT")
	var p = Vector3(9.0, FLOOR, 2.5)
	_frame(t, p, Vector3(0.40, 0.20, 0.30), PVC)
	_box(t, "Slot", Vector3(0.36, 0.005, 0.05), p + Vector3(0, 0.2, 0), WHITE)
	_cyl(t, 0.021, 0.12, p + Vector3(0.25, 0.1, 0), PVC, Vector3(0, 0, 90))


# ---------------------------------------------------------------- deck start

func _deck_items():
	var t = _group(self, "DeckStart")
	var y = DECK
	var z = -POOL_Z - 1.0
	# Primary node in a milk crate (Task 1.3).
	_box(t, "MilkCrate", Vector3(0.33, 0.28, 0.33), Vector3(-2.0, y + 0.14, z), Color(0.2, 0.3, 0.8))
	# Cargo payload: 5-gal bucket with a 2" pipe and AprilTag (Task 2.4).
	_cyl(t, 0.15, 0.37, Vector3(1.0, y + 0.185, z), WHITE)
	_cyl(t, P20, 0.20, Vector3(1.0, y + 0.47, z), PVC)
	_quad(t, Vector2(0.12, 0.12), Vector3(1.0, y + 0.575, z), _tex_mat("apriltag_36h11_id0"))
	# SGANT on a 5-gal lid (Task 2.5).
	_cyl(t, 0.15, 0.02, Vector3(2.5, y + 0.01, z), WHITE)
	_cyl(t, P10, 0.30, Vector3(2.5, y + 0.17, z), PVC)
	# Replacement solar panel (Task 2.1).
	_quad(t, Vector2(0.45, 0.30), Vector3(4.0, y + 0.005, z), _tex_mat("solar_panel_new"))
	# Four seedlings and a new crab trap (Task 1.1).
	for i in range(4):
		_cyl(t, P05, 0.15, Vector3(-6.0 + i * 0.2, y + 0.075, z), GREEN)
	_crab_trap(t, Vector3(-4.5, y, z))
	# Tool for Task 2.2.
	_cyl(t, P10, 0.25, Vector3(6.0, y + 0.02, z), Color(0.3, 0.3, 0.3), Vector3(0, 0, 90))


# ---------------------------------------------------------------- ROV spawn

func _place_rov():
	var root = get_tree().root
	var rov = root.find_node("BlueRov", true, false)
	if rov == null:
		push_warning("mate2027: BlueRov not found, ROV left at origin")
		return
	# Move the ROV and its tether together (no turning: rotating them breaks
	# the tether joints and drags the ROV to the floor).
	var delta = ROV_START - rov.global_transform.origin
	rov.global_transform.origin = ROV_START
	if "_initial_position" in rov:
		rov._initial_position = rov.translation   # so R resets here
	var tether = root.find_node("theter", true, false)
	if tether:
		tether.global_translate(delta)
	# The gripper jaws and their hinge joints are siblings of the ROV body,
	# not children, so move them too or the claw is left at the old origin.
	for part in rov.get_parent().get_children():
		if part != rov and part is Spatial:
			part.global_translate(delta)
	# Start the free-fly "Chase view" camera beside the ROV, just under the
	# surface and off its front-right, looking back at it.
	var free_cam = root.find_node("playerCamera", true, false)
	if free_cam:
		free_cam.look_at_from_position(ROV_START + Vector3(2.2, -0.5, -1.6), ROV_START, Vector3.UP)
	# The demo buoy in scene.tscn would sit inside the deck here; remove it.
	for n in ["ConeTwistJoint", "pino", "boia"]:
		var node = root.find_node(n, true, false)
		if node:
			node.queue_free()


# ---------------------------------------------------------------- helpers

func _group(parent, node_name):
	var g = Spatial.new()
	g.name = node_name
	parent.add_child(g)
	return g


func _mat(color, emissive = false):
	var key = str(color) + str(emissive)
	if _mats.has(key):
		return _mats[key]
	var m = SpatialMaterial.new()
	m.albedo_color = color
	if color.a < 1.0:
		m.flags_transparent = true
	if emissive:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy = 2.0
	_mats[key] = m
	return m


func _tex_mat(file):
	var img = Image.new()
	var err = img.load(TEX_DIR + file + ".png")
	var m = SpatialMaterial.new()
	if err != OK:
		push_warning("mate2027: couldn't load %s.png" % file)
		m.albedo_color = Color(1, 0, 1)
		return m
	var tex = ImageTexture.new()
	tex.create_from_image(img)
	m.albedo_texture = tex
	m.params_cull_mode = SpatialMaterial.CULL_DISABLED
	return m


func _box(parent, node_name, size, pos, color, collide = true, material = null):
	var b = CSGBox.new()
	b.name = node_name
	b.width = size.x
	b.height = size.y
	b.depth = size.z
	b.translation = pos
	b.material = material if material else _mat(color)
	b.use_collision = collide
	parent.add_child(b)
	return b


func _cyl(parent, radius, height, pos, color, rot_deg = Vector3.ZERO):
	var c = CSGCylinder.new()
	c.radius = radius
	c.height = height
	c.sides = 12
	c.translation = pos
	c.rotation_degrees = rot_deg
	c.material = _mat(color)
	c.use_collision = true
	parent.add_child(c)
	return c


func _pipe_x(parent, x_from, x_to, y, z, radius, color):
	var length = x_to - x_from
	return _cyl(parent, radius, length, Vector3((x_from + x_to) / 2.0, y, z), color, Vector3(0, 0, 90))


# Square of 1/2" pipe lying on the bottom, centered at `at`, outside size `side`.
func _pvc_square(parent, at, side, color):
	var h = side / 2.0
	var y = at.y + P05
	_cyl(parent, P05, side, Vector3(at.x, y, at.z - h), color, Vector3(0, 0, 90))
	_cyl(parent, P05, side, Vector3(at.x, y, at.z + h), color, Vector3(0, 0, 90))
	_cyl(parent, P05, side, Vector3(at.x - h, y, at.z), color, Vector3(90, 0, 0))
	_cyl(parent, P05, side, Vector3(at.x + h, y, at.z), color, Vector3(90, 0, 0))


# Open box frame of 1/2" pipe, base centered at `at`.
func _frame(parent, at, size, color):
	_pvc_square_rect(parent, at, size.x, size.z, color)
	_pvc_square_rect(parent, at + Vector3(0, size.y, 0), size.x, size.z, color)
	for dx in [-size.x / 2, size.x / 2]:
		for dz in [-size.z / 2, size.z / 2]:
			_cyl(parent, P05, size.y, at + Vector3(dx, size.y / 2, dz), color)


func _pvc_square_rect(parent, at, sx, sz, color):
	_cyl(parent, P05, sx, Vector3(at.x, at.y + P05, at.z - sz / 2), color, Vector3(0, 0, 90))
	_cyl(parent, P05, sx, Vector3(at.x, at.y + P05, at.z + sz / 2), color, Vector3(0, 0, 90))
	_cyl(parent, P05, sz, Vector3(at.x - sx / 2, at.y + P05, at.z), color, Vector3(90, 0, 0))
	_cyl(parent, P05, sz, Vector3(at.x + sx / 2, at.y + P05, at.z), color, Vector3(90, 0, 0))


# Flat textured/colored sheet facing up.
func _quad(parent, size, pos, material, yaw = 0.0):
	var q = MeshInstance.new()
	q.mesh = QuadMesh.new()
	q.mesh.size = size
	q.material_override = material
	var basis = Basis(Vector3(0, 1, 0), yaw) * Basis(Vector3(1, 0, 0), -PI / 2)
	q.transform = Transform(basis, pos)
	parent.add_child(q)
	return q


func _led(parent, pos, color):
	var s = CSGSphere.new()
	s.radius = 0.015
	s.translation = pos
	s.material = _mat(color, true)
	parent.add_child(s)
	var light = OmniLight.new()
	light.light_color = color
	light.omni_range = 0.6
	light.translation = pos
	parent.add_child(light)
