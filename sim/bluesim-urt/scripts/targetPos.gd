extends Spatial

const FOLLOW_DISTANCE = 1.6  # metres from the ROV's camera target


func _ready():
	pass  # Replace with function body.


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta):
	var vehicle = Globals.active_vehicle.find_node("cameraTarget", true, false)
	var distance = self.global_transform.origin - vehicle.global_transform.origin
	var length = distance.length()
	# Keep the corner (third-person) camera close to the ROV.
	if length > FOLLOW_DISTANCE:
		self.global_transform.origin = vehicle.global_transform.origin + distance * FOLLOW_DISTANCE / length
	self.look_at(vehicle.global_transform.origin, Vector3.UP)
