class_name SynthPresetLibrary
extends RefCounted

var _presets: Dictionary = {}


func save_patch(name: StringName, patch: SynthPatch) -> void:
	_presets[name] = patch.duplicate(true)


func get_patch(name: StringName) -> SynthPatch:
	if not _presets.has(name):
		return null
	return _presets[name].duplicate(true)


func names() -> Array:
	return _presets.keys()
