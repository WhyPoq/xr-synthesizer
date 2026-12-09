class_name SynthModuleUnlockZone
extends Node3D

signal unlocked

@export var hold_seconds: float = 2.0
@export var square_size: float = 0.09
@export var hold_depth: float = 0.1
var hands: Array[Node3D] = []
var progress := 0.0
var _elapsed := 0.0
var _holding_hand: Variant = null
var _completed := false
var _focused := true
var _visual: Node3D
var _material: StandardMaterial3D

func _ready() -> void:
	_visual = Node3D.new()
	_visual.name = "Square"
	add_child(_visual)
	var face := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * square_size
	face.mesh = quad
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.albedo_color = Color(0.25, 0.85, 0.75, 0.28)
	face.material_override = _material
	_visual.add_child(face)
	var label := Label3D.new()
	label.name = "UnlockLabel"
	label.text = "Unlock"
	label.font_size = 30
	label.pixel_size = 0.0004
	label.outline_size = 4
	label.position.z = 0.001
	_visual.add_child(label)
	visibility_changed.connect(_on_visibility_changed)

func _physics_process(delta: float) -> void:
	if _completed or not _focused or not is_visible_in_tree(): return
	var positions := {}
	for hand in hands:
		if not is_instance_valid(hand): continue
		var detector: HandPoseDetector = hand.get("pose_detector")
		var palm: Node3D = hand.get("drag_point")
		if detector == null or not is_instance_valid(palm): continue
		var tracker := detector.hand_tracker
		if tracker == null or not tracker.has_tracking_data: continue
		if not (tracker.get_hand_joint_flags(XRHandTracker.HAND_JOINT_PALM) & XRHandTracker.HAND_JOINT_FLAG_POSITION_TRACKED): continue
		positions[hand.get_instance_id()] = palm.global_position
	update_hold(delta, positions)

func contains_hand(world_position: Vector3) -> bool:
	var local := to_local(world_position)
	return absf(local.x) <= square_size * 0.5 and absf(local.y) <= square_size * 0.5 and absf(local.z) <= hold_depth * 0.5

func update_hold(delta: float, positions: Dictionary) -> void:
	if _completed or not _focused or not is_visible_in_tree(): return
	var current: Variant = null
	if _holding_hand != null and positions.has(_holding_hand) and contains_hand(positions[_holding_hand]):
		current = _holding_hand
	else:
		reset_hold()
		for hand_id in positions:
			if contains_hand(positions[hand_id]):
				current = hand_id
				break
	if current == null: return
	_holding_hand = current
	# A long stalled frame must not count as an observed two-second hold.
	_elapsed += clampf(delta, 0.0, 0.1)
	progress = clampf(_elapsed / hold_seconds, 0.0, 1.0)
	_update_visual()
	if _elapsed + 0.000001 >= hold_seconds:
		_completed = true
		set_physics_process(false)
		unlocked.emit()

func reset_hold() -> void:
	_elapsed = 0.0
	progress = 0.0
	_holding_hand = null
	_update_visual()

func _update_visual() -> void:
	if not is_instance_valid(_visual): return
	_visual.scale = Vector3.ONE * (1.0 + 0.15 * progress)
	_material.albedo_color = Color(0.25, 0.85, 0.75, 0.28 + progress * 0.25)

func _on_visibility_changed() -> void:
	if not is_visible_in_tree(): reset_hold()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_focused = false
		reset_hold()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_focused = true
