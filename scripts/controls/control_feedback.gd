class_name SynthControlFeedback
extends AudioStreamPlayer3D

# Shared, imported WAV assets. Unassigned slots are intentionally silent.
const SOUNDS = preload("res://resources/audio/control_sounds.tres")
var play_count := 0
var _last_slide_ms: int = -1000
var _last_slide_fraction := -1.0

static func attach(control: Node3D) -> SynthControlFeedback:
	var existing := control.get_node_or_null("ControlSound") as SynthControlFeedback
	if existing != null: return existing
	var sound := SynthControlFeedback.new()
	sound.name = "ControlSound"
	sound.unit_size = 1.0
	sound.max_distance = 5.0
	sound.max_polyphony = 1
	control.add_child(sound)
	return sound

func click(kind: StringName) -> void:
	stream = sound_for(kind)
	if stream == null: return
	volume_db = SOUNDS.volume_for(kind)
	pitch_scale = 1.0
	play_count += 1
	play()

func slide(fraction: float) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_slide_ms < 65: return
	if _last_slide_fraction >= 0.0 and absf(fraction - _last_slide_fraction) < 0.012: return
	_last_slide_ms = now
	_last_slide_fraction = fraction
	click(&"slider")

static func sound_for(kind: StringName) -> AudioStreamWAV:
	return SOUNDS.sound_for(kind)
