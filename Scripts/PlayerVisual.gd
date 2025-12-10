# PlayerVisual.gd
extends Node3D

@onready var anim_player :AnimationPlayer = $AnimationPlayer
@onready var mesh: MeshInstance3D = $Skeleton3D/Cube_001_Material_0 # adjust to your actual mesh node

func _ready() -> void:
	# Make sure the player always starts in the default pose.
	reset_pose()

func set_color(color: Color) -> void:
	if not mesh:
		return

	# Duplicate the existing material so each player has its own
	var base_mat := mesh.get_active_material(0)
	if base_mat == null:
		base_mat = StandardMaterial3D.new()
	else:
		base_mat = base_mat.duplicate()

	base_mat.albedo_color = color
	mesh.set_surface_override_material(0, base_mat)

func reset_pose() -> void:
	if anim_player == null:
		push_error("PlayerVisual: AnimationPlayer not found – check the node path.")
		return

	# Play the RESET animation once and snap to its first frame,
	# so all gesture sprites/poses are in their clean default state.
	if anim_player.has_animation("RESET"):
		anim_player.play("RESET")
		anim_player.seek(0.0, true)
		anim_player.stop()
	else:
		push_warning("PlayerVisual is missing a RESET animation.")

func play_throw(gesture_name: String) -> void:
	if anim_player == null:
		push_error("PlayerVisual: AnimationPlayer not found – check the node path.")
		return

	var anim_name := "Throw/%s" % gesture_name
	if anim_player.has_animation(anim_name):
		anim_player.play(anim_name)
	else:
		push_warning("Missing throw animation: %s" % anim_name)
