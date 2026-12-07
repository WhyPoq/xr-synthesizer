extends Node3D

var _instrument: SynthInstrument
var _viewport: SubViewport
var _drawing: SynthScopeDraw
var _elapsed: float = 0.0


func _ready() -> void:
	var ancestor := get_parent()
	while ancestor and not ancestor is SynthInstrument:
		ancestor = ancestor.get_parent()
	_instrument = ancestor as SynthInstrument
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(384, 384)
	_viewport.disable_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_viewport)
	_drawing = SynthScopeDraw.new()
	_drawing.size = Vector2(384, 384)
	_viewport.add_child(_drawing)
	var surface := MeshInstance3D.new()
	surface.mesh = QuadMesh.new()
	surface.mesh.size = Vector2(0.184, 0.184)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = _viewport.get_texture()
	surface.material_override = material
	add_child(surface)


func _process(delta: float) -> void:
	_elapsed += delta
	if not _instrument or not is_visible_in_tree() or _elapsed < 1.0 / 30.0:
		return
	_elapsed = 0.0
	_drawing.samples = _instrument.engine.get_waveform()
	_drawing.queue_redraw()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
