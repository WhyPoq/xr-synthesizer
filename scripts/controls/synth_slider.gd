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

var _grab_offset: float
var value: float = 0.5

# The handle object in the model, this is the visual we need to move
@onready var handle: Node3D = find_child("Handle", true, false)
@onready var label: Label3D = get_node(label_path)
@onready var grab_area: ControlGrabArea = $GrabArea


func _ready() -> void:
	set_value(value)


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
	_grab_offset = handle.position.y - to_local(world_position).y


func _on_dragged(world_position: Vector3) -> void:
	var y := to_local(world_position).y + _grab_offset
	var fraction := clampf(inverse_lerp(bottom, top, y), 0.0, 1.0)
	var next := lerpf(minimum, maximum, fraction)
	if logarithmic:
		next = minimum * pow(maximum / minimum, fraction)
	set_value(next, true)
