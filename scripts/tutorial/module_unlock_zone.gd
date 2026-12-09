class_name SynthModuleUnlockZone
extends Node3D

signal unlocked

@export var hold_seconds: float = 2.0
@export var cube_size: float = 0.05
@export var growth_multiplier: float = 2.0
var hands: Array[Node3D] = []
var progress := 0.0
var _elapsed := 0.0
var _holding_hand: Variant = null
var _completed := false
var _focused := true
@onready var _visual: Node3D = $Cube
@onready var _material: StandardMaterial3D = $Cube/Glass.material_override
@onready var _edge_material: StandardMaterial3D = $Cube/GlassEdges.material_override
@onready var _sound: AudioStreamPlayer3D = $UnlockCharge
@onready var _complete_sound: AudioStreamPlayer3D = $UnlockComplete
var _sound_gain := 0.0
var _sound_target := 0.0
var _glass_color: Color
var _edge_color: Color

static func prewarm(parent: Node, scene: PackedScene) -> void:
	if DisplayServer.get_name() == "headless": return
	# Hidden nodes prepare surfaces, but some drivers still compile on first
	# draw. Render the same effect off-screen during startup, including text.
	var viewport := SubViewport.new()
	viewport.name = "UnlockPrewarm"
	viewport.size = Vector2i(128, 128)
	viewport.own_world_3d = true
	viewport.msaa_3d = parent.get_viewport().msaa_3d
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	parent.add_child(viewport)
	var camera := Camera3D.new()
	viewport.add_child(camera)
	camera.position = Vector3(0, 0.02, 0.3)
	camera.near = 0.01
	camera.current = true
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35, -30, 0)
	viewport.add_child(light)
	var primer := scene.instantiate() as SynthModuleUnlockZone
	primer.position = Vector3.ZERO
	viewport.add_child(primer)
	primer.set_physics_process(false)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if is_instance_valid(viewport): viewport.queue_free()

func _ready() -> void:
	_glass_color = _material.albedo_color
	_edge_color = _edge_material.albedo_color
	for mesh in _visual.get_children(): mesh.scale = Vector3.ONE * cube_size
	$UnlockLabel.position.y = cube_size * growth_multiplier * 0.5 + 0.02
	visibility_changed.connect(_on_visibility_changed)
	_update_visual()
	set_physics_process(is_visible_in_tree())

func activate() -> void:
	_complete_sound.stop()
	_completed = false
	reset_hold()
	show()
	set_physics_process(true)

func _physics_process(delta: float) -> void:
	if _completed or not _focused or not is_visible_in_tree(): return
	var positions := {}
	for hand in hands:
		if not is_instance_valid(hand): continue
		var detector: HandPoseDetector = hand.get("pose_detector")
		if detector == null: continue
		var tracker := detector.hand_tracker
		if tracker == null or not tracker.has_tracking_data: continue
		var origin: Node = hand
		while origin != null and not origin is XROrigin3D:
			origin = origin.get_parent()
		if origin == null: continue
		# Joint transforms are in tracking space, independent of the animated
		# hand mesh/root. Apply world scale, recentering, then the XR origin.
		var tracking_to_world: Transform3D = origin.global_transform * XRServer.get_reference_frame()
		for joint in XRHandTracker.HAND_JOINT_MAX:
			if not (tracker.get_hand_joint_flags(joint) & XRHandTracker.HAND_JOINT_FLAG_POSITION_TRACKED): continue
			var point := tracker.get_hand_joint_transform(joint).origin * XRServer.world_scale
			var world_point := tracking_to_world * point
			if contains_hand(world_point):
				# Retain hand identity when a different finger enters the cube,
				# so changing gesture doesn't interrupt a continuous hold.
				positions[hand.get_instance_id()] = world_point
				break
	update_hold(delta, positions)

func contains_hand(world_position: Vector3) -> bool:
	var local := to_local(world_position)
	var half := cube_size * lerpf(1.0, growth_multiplier, progress) * 0.5
	return absf(local.x) <= half and absf(local.y) <= half and absf(local.z) <= half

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
		_sound_target = 0.0
		set_physics_process(false)
		_complete_sound.play()
		unlocked.emit()

func reset_hold() -> void:
	_elapsed = 0.0
	progress = 0.0
	_holding_hand = null
	_update_visual()

func _update_visual() -> void:
	if not is_instance_valid(_visual): return
	_visual.scale = Vector3.ONE * lerpf(1.0, growth_multiplier, progress)
	var glass := _glass_color
	glass.a = minf(glass.a + progress * 0.09, 1.0)
	_material.albedo_color = glass
	var edges := _edge_color
	edges.a = minf(edges.a + progress * 0.3, 1.0)
	_edge_material.albedo_color = edges
	_sound_target = lerpf(0.04, 0.20, progress) if _holding_hand != null and not _completed else 0.0
	_sound.pitch_scale = lerpf(0.85, 1.15, progress)
	if _sound_target > 0.0 and not _sound.playing: _sound.play()
	set_process(_sound_target > 0.0 or _sound_gain > 0.0)

func _process(delta: float) -> void:
	# Start quietly and fade back out on cancellation, completion or hiding.
	_sound_gain = move_toward(_sound_gain, _sound_target, delta * 0.8)
	_sound.volume_db = linear_to_db(maxf(_sound_gain, 0.0001))
	if _sound_gain <= 0.0 and _sound_target <= 0.0:
		_sound.stop()
		set_process(false)

func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		reset_hold()
		set_physics_process(false)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_focused = false
		if is_instance_valid(_complete_sound): _complete_sound.stop()
		reset_hold()
		if is_instance_valid(_sound):
			_sound.stop()
			_sound.volume_db = -80.0
			_sound_gain = 0.0
			set_process(false)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_focused = true
