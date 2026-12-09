class_name SynthIndicatorLight
extends Node3D

@export var off_color: Color = Color(0.12, 0.12, 0.12)
@export var on_color: Color = Color(1.0, 0.85, 0.0)
@export var duration: float = 0.06
@export var emission_energy: float = 0.8
@export var glow_when_off: bool = false

var active: bool = false
var _material: StandardMaterial3D
var _tween: Tween


func _ready() -> void:
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	_material.roughness = 0.22
	_material.metallic_specular = 0.65
	_material.emission_enabled = true
	var lens := find_child("Lens", true, false) as MeshInstance3D
	lens.material_override = _material
	_material.albedo_color = on_color if active else off_color
	_material.emission = _emission_color()


func set_active(enabled: bool) -> void:
	if active == enabled:
		return
	active = enabled
	if not _material:
		return
	if _tween:
		_tween.kill()
	_tween = create_tween().set_parallel()
	_tween.tween_property(_material, "albedo_color", on_color if active else off_color, duration)
	_tween.tween_property(_material, "emission", _emission_color(), duration)


func _emission_color() -> Color:
	if active or glow_when_off:
		return (on_color if active else off_color) * emission_energy
	return Color.BLACK
