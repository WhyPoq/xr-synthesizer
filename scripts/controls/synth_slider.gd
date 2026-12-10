class_name SynthSlider
extends Node3D

signal value_changed(value: float)

@export var minimum: float = 0.0
@export var maximum: float = 1.0
@export var logarithmic: bool = false
@export var display_scale: float = 100.0
@export var value_format: String = "%.0f %%"
@export var bottom: float = -0.0722
@export var top: float = 0.07504
@export var label_path: NodePath = ^"label_3d5"
## Extra distance from the slider rail, in metres, that halves drag speed.
@export_range(0.01, 0.5) var precision_distance: float = 0.1
@export_range(0.01, 1.0) var minimum_drag_speed: float = 0.1

var _last_drag_y: float
var _grab_distance: float
var _grab_axis_origin: Vector3
var value: float = 0.5

# The handle object in the model, this is the visual we need to move
@onready var handle: Node3D = find_child("Handle", true, false)
@onready var label: Label3D = get_node(label_path)
@onready var grab_area: ControlGrabArea = $GrabArea


func _ready() -> void:
	set_value(value)
	grab_area.released.connect(_stop_slide_sound)
	visibility_changed.connect(_on_visibility_changed)


func set_value(new_value: float, emit_change: bool = false) -> void:
	var previous := value
	value = clampf(new_value, minimum, maximum)
	var fraction := inverse_lerp(minimum, maximum, value)
	if logarithmic:
		fraction = log(value / minimum) / log(maximum / minimum)
	handle.position.y = lerpf(bottom, top, fraction)
	grab_area.position = to_local(handle.global_position)
	label.text = value_format % (value * display_scale)
	if emit_change and not is_equal_approx(previous, value):
		SynthControlFeedback.attach(self).slide(fraction)
		value_changed.emit(value)


func _on_grabbed(world_position: Vector3) -> void:
	_last_drag_y = to_local(world_position).y
	_grab_axis_origin = handle.global_position
	_grab_distance = _distance_from_rail(world_position)


func _on_dragged(world_position: Vector3) -> void:
	var previous := value
	var local_y := to_local(world_position).y
	var extra_distance := maxf(0.0, _distance_from_rail(world_position) - _grab_distance)
	var speed := maxf(minimum_drag_speed, 1.0 / (1.0 + pow(extra_distance / precision_distance, 2.0)))
	# Integrate movement, rather than scaling an absolute position: moving away
	# or returning to the rail changes sensitivity without jumping the handle.
	var y := handle.position.y + (local_y - _last_drag_y) * speed
	_last_drag_y = local_y
	var fraction := clampf(inverse_lerp(bottom, top, y), 0.0, 1.0)
	var next := lerpf(minimum, maximum, fraction)
	if logarithmic:
		next = minimum * pow(maximum / minimum, fraction)
	set_value(next, true)
	if is_equal_approx(previous, value):
		_stop_slide_sound()


func _stop_slide_sound() -> void:
	var sound := get_node_or_null("ControlSound") as SynthControlFeedback
	if sound: sound.stop_slide()


func _on_visibility_changed() -> void:
	if not is_visible_in_tree(): _stop_slide_sound()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT: _stop_slide_sound()


func _distance_from_rail(world_position: Vector3) -> float:
	var axis := global_basis.y.normalized()
	var offset := world_position - _grab_axis_origin
	return (offset - axis * offset.dot(axis)).length()
