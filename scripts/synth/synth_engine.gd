class_name SynthEngine
extends RefCounted

const SAMPLE_RATE := 48000.0
const SCOPE_SIZE := 4096

var patch := SynthPatch.new()
var sample_rate: float = SAMPLE_RATE
var frame_position: int = 0
var voices: Array[SynthVoice] = []
var _notes: Dictionary = {}
var _next_id: int = 0
var _gain: float = 0.0
var _scope := PackedFloat32Array()
var _scope_position: int = 0
var _mutex := Mutex.new()


func _init(polyphony: int = 8) -> void:
	for i in range(maxi(1, polyphony)):
		voices.append(SynthVoice.new())
	_scope.resize(SCOPE_SIZE)


func note_on(note: int, velocity: float = 1.0, source: StringName = &"live") -> int:
	_mutex.lock()
	var id := _note_on(note, velocity, source)
	_mutex.unlock()
	return id


func _note_on(note: int, velocity: float, source: StringName) -> int:
	if note < 0 or note > 127 or not is_finite(velocity) or velocity <= 0.0:
		return -1
	var selected := voices[0]
	for voice in voices:
		if not voice.active:
			selected = voice
			break
		if (selected.held and not voice.held) or (selected.held == voice.held and voice.age < selected.age):
			selected = voice
	_notes.erase(selected.note_id)
	_next_id += 1
	selected.start(_next_id, note, clampf(velocity, 0.0, 1.0), source, patch)
	_notes[_next_id] = selected
	return _next_id


func note_off(note_id: int) -> void:
	_mutex.lock()
	if _notes.has(note_id):
		_notes[note_id].release()
	_mutex.unlock()


func all_notes_off(source: StringName = &"") -> void:
	_mutex.lock()
	for voice in voices:
		if source == &"" or voice.source == source:
			voice.release()
	_mutex.unlock()


func set_parameter(parameter: StringName, value: Variant) -> void:
	_mutex.lock()
	patch.set(parameter, value)
	_mutex.unlock()


func render(frames: int) -> PackedVector2Array:
	_mutex.lock()
	var output := _render(frames)
	_mutex.unlock()
	return output


func _render(frames: int) -> PackedVector2Array:
	var mix := PackedFloat32Array()
	mix.resize(frames)
	var omega := TAU * minf(patch.filter_cutoff_hz, sample_rate * 0.45) / sample_rate
	var cosine := cos(omega)
	var alpha := sin(omega) / sqrt(2.0)
	var divisor := 1.0 + alpha
	var filter := Vector4((1.0 - cosine) * 0.5 / divisor,
		-2.0 * cosine / divisor, (1.0 - alpha) / divisor, float(patch.filter_enabled))
	for voice in voices:
		if not voice.active:
			continue
		var samples := voice.render(frames, patch, sample_rate, filter)
		for i in range(frames):
			mix[i] += samples[i]
		if not voice.active:
			_notes.erase(voice.note_id)
	var output := PackedVector2Array()
	output.resize(frames)
	var smooth := 1.0 - exp(-1.0 / (0.004 * sample_rate))
	for i in range(frames):
		_gain += (patch.output_gain - _gain) * smooth
		var sample := mix[i] * _gain * 0.2
		# A soft knee keeps chords bounded without changing gain as notes enter/leave.
		if absf(sample) > 0.8:
			var excess := absf(sample) - 0.8
			sample = signf(sample) * (0.8 + 0.2 * excess / (0.2 + excess))
		output[i] = Vector2(sample, sample)
		_scope[_scope_position] = sample
		_scope_position = (_scope_position + 1) % SCOPE_SIZE
	frame_position += frames
	return output


func get_waveform(count: int = 1024) -> PackedFloat32Array:
	_mutex.lock()
	count = clampi(count, 1, SCOPE_SIZE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in range(count):
		samples[i] = _scope[(_scope_position - count + i + SCOPE_SIZE) % SCOPE_SIZE]
	_mutex.unlock()
	return samples
