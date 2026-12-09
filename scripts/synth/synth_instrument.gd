class_name SynthInstrument
extends Node3D

signal parameter_changed(parameter: StringName, value: Variant)

@export var initial_patch: SynthPatch
@export_range(1, 32) var polyphony: int = 8
@export var audio_enabled: bool = true
@export var audio_output: SynthAudioOutput

var patch := SynthPatch.new()
var engine := SynthEngine.new()
var presets := SynthPresetLibrary.new()
var _events: Dictionary = {}

class ParameterEvents:
	extends RefCounted
	signal changed(value: Variant)


func _init() -> void:
	engine.patch = patch


func _enter_tree() -> void:
	if engine.voices.size() != polyphony:
		engine = SynthEngine.new(polyphony)
		engine.patch = patch
	if initial_patch:
		apply_patch(initial_patch)


func _ready() -> void:
	if audio_enabled:
		if not audio_output:
			audio_output = SynthAudioOutput.new()
			audio_output.name = "AudioOutput"
			add_child(audio_output)
		audio_output.start(engine)


func note_on(note: int, velocity: float = 1.0, source: StringName = &"live") -> int:
	return engine.note_on(note, velocity, source)


func note_off(note_id: int) -> void:
	engine.note_off(note_id)


func all_notes_off(source: StringName = &"") -> void:
	engine.all_notes_off(source)


func play_midi(path: String) -> bool:
	var clip := SynthMidiClip.new()
	if not clip.load_file(path):
		push_warning("Cannot read MIDI: %s (expected format 0/1 with PPQ timing)" % path)
		return false
	engine.play_midi(clip)
	return true


func capture_patch() -> SynthPatch:
	return patch.duplicate(true)


func apply_patch(preset: SynthPatch) -> void:
	if not preset:
		return
	patch.resource_name = preset.resource_name
	for parameter in SynthPatch.RANGES:
		set_parameter(parameter, preset.get(parameter))


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		all_notes_off()


func watch_parameter(parameter: StringName, update: Callable) -> void:
	if not SynthPatch.RANGES.has(parameter):
		return
	if not _events.has(parameter):
		_events[parameter] = ParameterEvents.new()
	_events[parameter].changed.connect(update)
	update.call(patch.get(parameter))


func set_parameter(parameter: StringName, value: Variant) -> void:
	if not SynthPatch.RANGES.has(parameter) or typeof(value) not in [TYPE_FLOAT, TYPE_INT, TYPE_BOOL]:
		return
	if not is_finite(float(value)):
		return
	var limits: Vector2 = SynthPatch.RANGES[parameter]
	var number := clampf(float(value), limits.x, limits.y)
	var previous: Variant = patch.get(parameter)
	match typeof(previous):
		TYPE_INT: value = roundi(number)
		TYPE_BOOL: value = number >= 0.5
		_: value = number
	if is_equal_approx(float(previous), float(value)):
		return
	engine.set_parameter(parameter, value)
	if _events.has(parameter):
		_events[parameter].changed.emit(value)
	parameter_changed.emit(parameter, value)
