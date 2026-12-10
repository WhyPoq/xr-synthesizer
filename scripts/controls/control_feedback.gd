class_name SynthControlFeedback
extends AudioStreamPlayer3D

# Shared, imported WAV assets. Unassigned slots are intentionally silent.
const SOUNDS = preload("res://resources/audio/control_sounds.tres")
var play_count := 0
var _last_slide_fraction := -1.0
var _slide_idle_seconds := 0.0
var _sliding := false
var _slider_source: AudioStreamWAV
var _slider_loop: AudioStreamWAV
const SLIDE_IDLE_TIMEOUT := 0.06

func _ready() -> void:
	set_process(false)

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
	if _last_slide_fraction >= 0.0 and absf(fraction - _last_slide_fraction) < 0.0001: return
	var source := sound_for(&"slider")
	if source == null:
		stop_slide()
		return
	if _slider_source != source:
		_slider_source = source
		_slider_loop = source.duplicate() as AudioStreamWAV
		if _slider_loop.loop_mode == AudioStreamWAV.LOOP_DISABLED:
			_slider_loop.loop_begin = 0
			_slider_loop.loop_end = roundi(source.get_length() * source.mix_rate)
		_slider_loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stop_slide()
	_last_slide_fraction = fraction
	volume_db = SOUNDS.slider_volume_db
	pitch_scale = 1.0
	_slide_idle_seconds = 0.0
	if not _sliding:
		stream = _slider_loop
		_sliding = true
		play_count += 1
		play()
	set_process(true)

func stop_slide() -> void:
	if _sliding: stop()
	_sliding = false
	_last_slide_fraction = -1.0
	_slide_idle_seconds = 0.0
	set_process(false)

func _process(delta: float) -> void:
	_slide_idle_seconds += delta
	if not is_visible_in_tree() or _slide_idle_seconds >= SLIDE_IDLE_TIMEOUT:
		stop_slide()

static func sound_for(kind: StringName) -> AudioStreamWAV:
	return SOUNDS.sound_for(kind)
