class_name SynthControlSounds
extends Resource

## Leave a WAV slot empty to silence that kind of control.
@export var button_press: AudioStreamWAV
@export var switch_toggle: AudioStreamWAV
@export var slider_move: AudioStreamWAV
@export var key_press: AudioStreamWAV
@export var key_release: AudioStreamWAV

@export_group("Volume")
@export_range(-80.0, 0.0) var button_volume_db: float = -17.0
@export_range(-80.0, 0.0) var switch_volume_db: float = -17.0
@export_range(-80.0, 0.0) var slider_volume_db: float = -23.0
@export_range(-80.0, 0.0) var key_volume_db: float = -23.0

func sound_for(kind: StringName) -> AudioStreamWAV:
	match kind:
		&"button": return button_press
		&"switch": return switch_toggle
		&"slider": return slider_move
		&"key_press": return key_press
		&"key_release": return key_release
	return null

func volume_for(kind: StringName) -> float:
	match kind:
		&"button": return button_volume_db
		&"switch": return switch_volume_db
		&"slider": return slider_volume_db
		_: return key_volume_db
