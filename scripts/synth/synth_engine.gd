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
var _clip: SynthMidiClip
var _midi_start: int
var _midi_cursor: int
var _midi_notes: Dictionary = {}
var _pedals: Dictionary = {}
var _deferred: Dictionary = {}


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
	if source == &"" or source == &"midi":
		_stop_midi()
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
	var output := PackedVector2Array()
	while frames > 0:
		_dispatch_midi()
		var count := frames
		if _clip:
			var next := roundi(_clip.duration * sample_rate) if _midi_cursor == _clip.events.size() else roundi(_clip.events[_midi_cursor].seconds * sample_rate)
			count = mini(count, maxi(1, _midi_start + next - frame_position))
		output.append_array(_render(count))
		frames -= count
	_dispatch_midi()
	_mutex.unlock()
	return output


func play_midi(clip: SynthMidiClip) -> void:
	_mutex.lock()
	_stop_midi()
	_clip = clip
	_midi_start = frame_position
	_midi_cursor = 0
	_mutex.unlock()


func stop_midi() -> void:
	_mutex.lock()
	_stop_midi()
	_mutex.unlock()


func is_midi_playing() -> bool:
	_mutex.lock()
	var playing := _clip != null
	_mutex.unlock()
	return playing


func _stop_midi() -> void:
	_clip = null
	for voice in voices:
		if voice.source == &"midi":
			voice.release()
	_midi_notes.clear()
	_pedals.clear()
	_deferred.clear()


func _dispatch_midi() -> void:
	while _clip and _midi_cursor < _clip.events.size():
		var event := _clip.events[_midi_cursor]
		if _midi_start + roundi(event.seconds * sample_rate) > frame_position:
			break
		_midi_cursor += 1
		var channel := event.status & 15
		var kind := event.status & 0xf0
		var key := channel * 128 + event.data1
		if kind == 0x90 and event.data2 > 0:
			if not _midi_notes.has(key):
				_midi_notes[key] = []
			_midi_notes[key].append(_note_on(event.data1, event.data2 / 127.0, &"midi"))
		elif kind == 0x80 or (kind == 0x90 and event.data2 == 0):
			if _midi_notes.has(key) and not _midi_notes[key].is_empty():
				var id: int = _midi_notes[key].pop_front()
				if _pedals.get(channel, false):
					if not _deferred.has(channel):
						_deferred[channel] = []
					_deferred[channel].append(id)
				elif _notes.has(id):
					_notes[id].release()
		elif kind == 0xb0 and event.data1 == 64:
			_pedals[channel] = event.data2 >= 64
			if event.data2 < 64:
				for id: int in _deferred.get(channel, []):
					if _notes.has(id):
						_notes[id].release()
				_deferred.erase(channel)
	if _clip and _midi_cursor == _clip.events.size() and frame_position >= _midi_start + roundi(_clip.duration * sample_rate):
		_stop_midi()


func _render(frames: int) -> PackedVector2Array:
	var mix := PackedFloat32Array()
	mix.resize(frames)
	var filter := SynthVoice.coefficients(patch.filter_cutoff_hz, sample_rate, patch.filter_enabled)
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
	var headroom := 0.8 / voices.size()
	for i in range(frames):
		_gain += (patch.output_gain - _gain) * smooth
		var sample := mix[i] * _gain * headroom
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
