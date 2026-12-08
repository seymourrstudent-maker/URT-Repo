tool
extends RigidBody

const THRUST = 50

var interface = PacketPeerUDP.new()  # UDP socket for fdm in (server)
var peer = null
var start_time = OS.get_ticks_msec()

var last_velocity = Vector3(0, 0, 0)
var calculated_acceleration = Vector3(0, 0, 0)

var buoyancy = 1.6 + self.mass * 9.8  # Newtons
var _initial_position = 0
var phys_time = 0

onready var light_glows = [$light_glow, $light_glow2, $light_glow3, $light_glow4]

onready var ljoint = get_tree().get_root().find_node("ljoint", true, false)
onready var rjoint = get_tree().get_root().find_node("rjoint", true, false)
onready var wait_SITL = Globals.wait_SITL

# Our three ROV cameras (see sim/urdt-rov/cameras.json). C cycles through them and the chase view.
onready var rov_cams = [$FrontCam, $DownCam, $ArmCam]
const CAM_NAMES = ["Front camera", "Down camera", "Arm camera", "Chase view"]
var cam_index = 0
# Shown under the camera name so the pilot knows what each view is for.
const CAM_HINTS = [
	"Piloting - tilt with 5/6",
	"Looks down, leaned 15 deg forward - top of screen is ahead",
	"Gripper view",
	"Arrows: red X forward, green Y left, blue Z up, yellow = cameras",
]
var cam_badge  # Label at the bottom-centre of the screen
const FRONT_TILT_MAX = 30.0  # degrees down, per the camera spec
var _last_tilt_out = -1.0  # last camera tilt value from ArduSub (0-1)


func connect_fmd_in():
	if interface.listen(9002) != OK:
		print("Failed to connect fdm_in")


func get_servos():
	if not peer:
		interface.set_dest_address(Globals.SITL_IP, interface.get_packet_port())

	if not interface.get_available_packet_count():
		if wait_SITL:
			interface.wait()
		else:
			return

	var buffer = StreamPeerBuffer.new()
	buffer.data_array = interface.get_packet()

	var magic = buffer.get_u16()
	buffer.seek(2)
	var _framerate = buffer.get_u16()
	#print(_framerate)
	buffer.seek(4)
	var _framecount = buffer.get_u16()

	if magic != 18458:
		return
	for i in range(0, 15):
		buffer.seek(8 + i * 2)
		actuate_servo(i, (float(buffer.get_u16()) - 1000) / 1000)


func send_fdm():
	var buffer = StreamPeerBuffer.new()

	buffer.put_double((OS.get_ticks_msec() - start_time) / 1000.0)

	var _basis = transform.basis

# These are the same but mean different things, let's keep both for now
	var toNED = Basis(Vector3(-1, 0, 0), Vector3(0, 0, -1), Vector3(1, 0, 0))

	toNED = Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0))

	var toFRD = Basis(Vector3(0, -1, 0), Vector3(0, 0, -1), Vector3(1, 0, 0))

	var _angular_velocity = toFRD.xform(_basis.xform_inv(angular_velocity))
	var gyro = [_angular_velocity.x, _angular_velocity.y, _angular_velocity.z]

	var _acceleration = toFRD.xform(_basis.xform_inv(calculated_acceleration))

	var accel = [_acceleration.x, _acceleration.y, _acceleration.z]

	# var orientation = toFRD.xform(Vector3(-rotation.x, - rotation.y, -rotation.z))
	var quaternon = Basis(-_basis.z, _basis.x, _basis.y).rotated(Vector3(1, 0, 0), PI).rotated(Vector3(1, 0, 0), PI / 2).get_rotation_quat()

	var euler = quaternon.get_euler()
	euler = [euler.y, euler.x, euler.z]

	var _velocity = toNED.xform(self.linear_velocity)
	var velo = [_velocity.x, _velocity.y, _velocity.z]

	var _position = toNED.xform(self.transform.origin)
	var pos = [_position.x, _position.y, _position.z]

	var IMU_fmt = {"gyro": gyro, "accel_body": accel}
	var JSON_fmt = {
		"timestamp": phys_time,
		"imu": IMU_fmt,
		"position": pos,
		"quaternion": [quaternon.w, quaternon.x, quaternon.y, quaternon.z],
		"velocity": velo
	}
	var JSON_string = "\n" + JSON.print(JSON_fmt) + "\n"
	buffer.put_utf8_string(JSON_string)
	interface.put_packet(buffer.data_array)


func get_motors_table_entry(thruster):
	var thruster_vector = (thruster.transform.basis*Vector3(1,0,0)).normalized()
	var roll = Vector3(0,0,-1).cross(thruster.translation).normalized().dot(thruster_vector)
	var pitch = Vector3(1,0,0).cross(thruster.translation).normalized().dot(thruster_vector)
	var yaw = Vector3(0,1,0).cross(thruster.translation).normalized().dot(thruster_vector)
	var forward = Vector3(0,0,-1).dot(thruster_vector)
	var lateral = Vector3(1,0,0).dot(thruster_vector)
	var vertical = Vector3(0,-1,0).dot(thruster_vector)
	if abs(roll) < 0.15 or not thruster.roll_factor:
		roll = 0
	if abs(pitch) < 0.15 or not thruster.pitch_factor:
		pitch = 0
	if abs(yaw) < 0.15 or not thruster.yaw_factor:
		yaw = 0
	if abs(vertical) < 0.15 or not thruster.vertical_factor :
		vertical = 0
	if abs(forward) < 0.15 or not thruster.forward_factor:
		forward = 0
	if abs(lateral) < 0.15 or not thruster.lateral_factor:
		lateral = 0
	return [roll, pitch, yaw, vertical, forward, lateral]

func calculate_motors_matrix():
	print("Calculated Motors Matrix:")
	var thrusters = []
	var i = 1
	for child in get_children():
		if child.get_class() ==  "Thruster":
			thrusters.append(child)
	for thruster in thrusters:
		var entry = get_motors_table_entry(thruster)
		entry.insert(0, i)
		i = i + 1
		print("add_motor_raw_6dof(AP_MOTORS_MOT_%s,\t%s,\t%s,\t%s,\t%s,\t%s,\t%s);" % entry)

func _ready():
	if Engine.is_editor_hint():
		calculate_motors_matrix()
		return
	if Globals.active_vehicle == "bluerovheavy":
		_make_cam_badge()
		_make_axis_arrows()
		show_camera(0)
	_initial_position = get_global_transform().origin
	set_physics_process(true)
	if typeof(Globals.active_vehicle) == TYPE_STRING and Globals.active_vehicle == "bluerovheavy":
		Globals.active_vehicle = self
	else:
		return
	if not Globals.isHTML5:
		connect_fmd_in()


func _physics_process(delta):
	if Engine.is_editor_hint():
		return
	phys_time = phys_time + 1.0 / Globals.physics_rate
	process_keys()
	if Globals.isHTML5:
		return
	calculated_acceleration = (self.linear_velocity - last_velocity) / delta
	calculated_acceleration.y += 10
	last_velocity = self.linear_velocity
	get_servos()
	send_fdm()


func add_force_local(force: Vector3, pos: Vector3):
	var pos_local = self.transform.basis.xform(pos)
	var force_local = self.transform.basis.xform(force)
	self.add_force(force_local, pos_local)


func actuate_servo(id, percentage):
	# PWM below 1000 us (e.g. 0 = output not configured/disabled) gives a
	# negative value; ignore it. It used to tilt the front camera 30 deg UP.
	if percentage <= 0 or percentage > 1:
		return

	var force = (percentage - 0.5) * 2 * -THRUST
	match id:
		0:
			self.add_force_local($t1.transform.basis*Vector3(force,0,0), $t1.translation)
		1:
			self.add_force_local($t2.transform.basis*Vector3(force,0,0), $t2.translation)
		2:
			self.add_force_local($t3.transform.basis*Vector3(force,0,0), $t3.translation)
		3:
			self.add_force_local($t4.transform.basis*Vector3(force,0,0), $t4.translation)
		4:
			self.add_force_local($t5.transform.basis*Vector3(force,0,0), $t5.translation)
		5:
			self.add_force_local($t6.transform.basis*Vector3(force,0,0), $t6.translation)
		6:
			self.add_force_local($t7.transform.basis*Vector3(force,0,0), $t7.translation)
		7:
			self.add_force_local($t8.transform.basis*Vector3(force,0,0), $t8.translation)
		8:
			# Follow ArduSub's camera tilt only when it changes, so keys 5/6
			# aren't overwritten by the same value every packet.
			if percentage != _last_tilt_out:
				_last_tilt_out = percentage
				$FrontCam.rotation_degrees.x = -FRONT_TILT_MAX * percentage
		9:
			percentage -= 0.1
			$light1.light_energy = percentage * 5
			$light2.light_energy = percentage * 5
			$light3.light_energy = percentage * 5
			$light4.light_energy = percentage * 5
			$scatterlight.light_energy = percentage * 2.5
			if percentage < 0.01 and light_glows[0].get_parent() != null:
				for light in light_glows:
					self.remove_child(light)
			elif percentage > 0.01 and light_glows[0].get_parent() == null:
				for light in light_glows:
					self.add_child(light)

		10:
			if percentage < 0.4:
				ljoint.set_param(6, 1)
				rjoint.set_param(6, -1)
			elif percentage > 0.6:
				ljoint.set_param(6, -1)
				rjoint.set_param(6, 1)
			else:
				ljoint.set_param(6, 0)
				rjoint.set_param(6, 0)


func _unhandled_input(event):
	if event is InputEventKey:
		# There are for debugging:
		# Some forces:
		if event.pressed and event.scancode == KEY_X:
			self.add_central_force(Vector3(30, 0, 0))
		if event.pressed and event.scancode == KEY_Y:
			self.add_central_force(Vector3(0, 30, 0))
		if event.pressed and event.scancode == KEY_Z:
			self.add_central_force(Vector3(0, 0, 30))
		# Reset position
		if event.pressed and event.scancode == KEY_R:
			set_translation(_initial_position)
		# Some torques
		if event.pressed and event.scancode == KEY_Q:
			self.add_torque(self.transform.basis.xform(Vector3(15, 0, 0)))
		if event.pressed and event.scancode == KEY_T:
			self.add_torque(self.transform.basis.xform(Vector3(0, 15, 0)))
		if event.pressed and event.scancode == KEY_E:
			self.add_torque(self.transform.basis.xform(Vector3(0, 0, 15)))
		# Some hard-coded positions (used to check accelerometer)
		if event.pressed and event.scancode == KEY_U:
			self.look_at(Vector3(0, 100, 0), Vector3(0, 0, 1))  # expects +X
			mode = RigidBody.MODE_STATIC
		if event.pressed and event.scancode == KEY_I:
			self.look_at(Vector3(100, 0, 0), Vector3(0, 100, 0))  #expects +Z
			mode = RigidBody.MODE_STATIC
		if event.pressed and event.scancode == KEY_O:
			self.look_at(Vector3(100, 0, 0), Vector3(0, 0, -100))  #expects +Y
			mode = RigidBody.MODE_STATIC

		if event.pressed and event.is_action("camera_switch"):
			show_camera((cam_index + 1) % CAM_NAMES.size())

	if event.is_action("lights_up"):
		var percentage = min(max(0, $light1.light_energy + 0.1), 5)
		if percentage > 0:
			for light in light_glows:
				self.add_child(light)
		$light1.light_energy = percentage
		$light2.light_energy = percentage
		$light3.light_energy = percentage
		$light4.light_energy = percentage
		$scatterlight.light_energy = percentage * 0.5

	if event.is_action("lights_down"):
		var percentage = min(max(0, $light1.light_energy - 0.1), 5)
		$light1.light_energy = percentage
		$light2.light_energy = percentage
		$light3.light_energy = percentage
		$light4.light_energy = percentage
		$scatterlight.light_energy = percentage * 0.5
		if percentage == 0:
			for light in light_glows:
				self.remove_child(light)


func process_keys():
	if Input.is_action_pressed("forward"):
		self.add_force_local(Vector3(0, 0, 40), Vector3(0, -0.05, 0))
	elif Input.is_action_pressed("backwards"):
		self.add_force_local(Vector3(0, 0, -40), Vector3(0, -0.05, 0))

	if Input.is_action_pressed("strafe_right"):
		self.add_force_local(Vector3(-40, 0, 0), Vector3(0, -0.05, 0))
	elif Input.is_action_pressed("strafe_left"):
		self.add_force_local(Vector3(40, 0, 0), Vector3(0, -0.05, 0))

	if Input.is_action_pressed("upwards"):
		self.add_force_local(Vector3(0, 70, 0), Vector3(0, -0.05, 0))
	elif Input.is_action_pressed("downwards"):
		self.add_force_local(Vector3(0, -70, 0), Vector3(0, -0.05, 0))

	if Input.is_action_pressed("rotate_left"):
		self.add_torque(self.transform.basis.xform(Vector3(0, 20, 0)))
	elif Input.is_action_pressed("rotate_right"):
		self.add_torque(self.transform.basis.xform(Vector3(0, -20, 0)))

	if Input.is_action_pressed("camera_up"):
		$FrontCam.rotation_degrees.x = min($FrontCam.rotation_degrees.x + 0.1, 0)
	elif Input.is_action_pressed("camera_down"):
		$FrontCam.rotation_degrees.x = max($FrontCam.rotation_degrees.x - 0.1, -FRONT_TILT_MAX)

	if Input.is_action_pressed("gripper_open"):
		ljoint.set_param(6, 1)
		rjoint.set_param(6, -1)
	elif Input.is_action_pressed("gripper_close"):
		ljoint.set_param(6, -1)
		rjoint.set_param(6, 1)
	else:
		ljoint.set_param(6, 0)
		rjoint.set_param(6, 0)


func show_camera(index):
	# 0-2 = our ROV cameras, 3 = the level's chase camera.
	cam_index = index
	if index < rov_cams.size():
		rov_cams[index].set_current(true)
	else:
		for cam in rov_cams + [$Camera]:
			if cam.is_current():
				cam.clear_current(true)
	OS.set_window_title("BlueSim - %s (C to switch)" % CAM_NAMES[index])
	if cam_badge:
		cam_badge.text = "CAM %d/%d  %s" % [index + 1, CAM_NAMES.size(), CAM_NAMES[index].to_upper()]
		cam_badge.text += "\n%s   [C] next" % [
			CAM_HINTS[index]]
	print("Camera: ", CAM_NAMES[index])


func _make_cam_badge():
	# On-screen camera name and number, drawn over whichever camera is active.
	var layer = CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	cam_badge = Label.new()
	cam_badge.align = Label.ALIGN_CENTER
	# Bottom-centre: the top-right quarter holds the third-person view.
	cam_badge.anchor_left = 0.5
	cam_badge.anchor_right = 0.5
	cam_badge.anchor_top = 1.0
	cam_badge.anchor_bottom = 1.0
	cam_badge.margin_left = -260
	cam_badge.margin_right = 260
	cam_badge.margin_top = -56
	cam_badge.margin_bottom = -8
	var box = StyleBoxFlat.new()
	box.bg_color = Color(0, 0, 0, 0.55)
	box.set_corner_radius_all(6)
	box.content_margin_left = 12
	box.content_margin_right = 12
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	cam_badge.add_stylebox_override("normal", box)
	cam_badge.add_color_override("font_color", Color(1, 1, 1))
	layer.add_child(cam_badge)


# Guide arrows (body axes + camera directions) live on their own render
# layer. The ROV's cameras skip that layer, so the arrows show in the
# third-person views (corner view and Chase view) but not in the camera feeds.
const GUIDE_LAYER = 8  # layer 4; environment.gd keeps it off "rov_feed" cameras
var guide_arrows = []


func _make_axis_arrows():
	# Body axes in our ROV frame (sim/urdt-rov/cameras.json): +X forward,
	# +Y left, +Z up. In this model forward is local +z, left is +x, up is +y.
	_add_arrow(self, Vector3.ZERO, Vector3(0, 0, 1), 0.7, Color(1, 0.15, 0.15))   # X forward
	_add_arrow(self, Vector3.ZERO, Vector3(1, 0, 0), 0.5, Color(0.2, 1, 0.2))     # Y left
	_add_arrow(self, Vector3.ZERO, Vector3(0, 1, 0), 0.5, Color(0.25, 0.45, 1))   # Z up
	# One arrow per camera along its view direction; children of the camera,
	# so the front arrow follows the camera tilt.
	for cam in rov_cams:
		_add_arrow(cam, Vector3.ZERO, Vector3(0, 0, -1), 0.45, Color(1, 0.9, 0.1))
		cam.add_to_group("rov_feed")
		cam.cull_mask = cam.cull_mask & ~GUIDE_LAYER


func _add_arrow(parent, origin, direction, length, color):
	var mat = SpatialMaterial.new()
	mat.flags_unshaded = true
	mat.flags_no_depth_test = true   # visible through the hull
	mat.albedo_color = color
	var pivot = Spatial.new()
	pivot.transform = Transform(_basis_y_along(direction), origin)
	parent.add_child(pivot)
	guide_arrows.append(pivot)
	var head = length * 0.22
	var shaft = MeshInstance.new()
	shaft.mesh = CylinderMesh.new()
	shaft.mesh.top_radius = 0.012
	shaft.mesh.bottom_radius = 0.012
	shaft.mesh.height = length - head
	shaft.translation = Vector3(0, (length - head) / 2.0, 0)
	var tip = MeshInstance.new()
	tip.mesh = CylinderMesh.new()
	tip.mesh.top_radius = 0.0
	tip.mesh.bottom_radius = 0.035
	tip.mesh.height = head
	tip.translation = Vector3(0, length - head / 2.0, 0)
	for part in [shaft, tip]:
		part.material_override = mat
		part.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
		part.layers = GUIDE_LAYER
		pivot.add_child(part)


func _basis_y_along(direction):
	# Basis whose +Y points along `direction` (cylinder meshes run along Y).
	var y = direction.normalized()
	var helper = Vector3(0, 0, 1) if abs(y.z) < 0.9 else Vector3(1, 0, 0)
	var x = y.cross(helper).normalized()
	var z = x.cross(y)
	return Basis(x, y, z)
