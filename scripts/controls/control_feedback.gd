class_name SynthControlFeedback
extends AudioStreamPlayer3D

# Short, generated mechanical transients, shared by every control instance.
static var _sounds: Dictionary = {}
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
	volume_db = -23.0 if kind == &"slider" else -17.0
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
	if _sounds.has(kind): return _sounds[kind]
	var sample_rate := 22050
	var seconds := 0.018 if kind == &"slider" else (0.032 if kind == &"switch" else 0.024)
	var frequency := 1350.0 if kind == &"slider" else (900.0 if kind == &"switch" else 1700.0)
	var samples := int(sample_rate * seconds)
	var bytes := PackedByteArray()
	bytes.resize(samples * 2)
	var noise := RandomNumberGenerator.new()
	noise.seed = 7521
	for i in samples:
		var t := float(i) / sample_rate
		var envelope := exp(-7.0 * t / seconds) * minf(t / 0.001, 1.0)
		var transient := 0.55 * sin(TAU * frequency * t) + 0.25 * noise.randf_range(-1, 1)
		# End at exactly zero to avoid an abrupt sample boundary.
		var tail := minf((seconds - t) / 0.003, 1.0)
		bytes.encode_s16(i * 2, int(transient * envelope * tail * 32767.0))
	var result := AudioStreamWAV.new()
	result.format = AudioStreamWAV.FORMAT_16_BITS
	result.mix_rate = sample_rate
	result.data = bytes
	_sounds[kind] = result
	return result
