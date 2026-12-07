class_name SynthVoice
extends RefCounted

enum Stage { ATTACK, DECAY, SUSTAIN, RELEASE }

var active: bool = false
var held: bool = false
var note_id: int = -1
var note: int
var source: StringName
var velocity: float
var age: int
var last_sample: float = 0.0
var _phase: float = 0.0
var _frequency: float = 0.0
var _stage: Stage = Stage.ATTACK
var _level: float = 0.0
var _release_level: float = 0.0
var _gate: float = 0.0
var _envelope_mix: float = 1.0
var _filter: Vector4
var _z1: float = 0.0
var _z2: float = 0.0
var _tail: float = 0.0
var _tail_gain: float = 0.0
var _table_key: int = -1
var _table := PackedFloat32Array()
var _old_table := PackedFloat32Array()
var _wave_mix: float = 1.0
var _buffer := PackedFloat32Array()


func start(id: int, pitch: int, strength: float, source_id: StringName, patch: SynthPatch) -> void:
	_tail = last_sample if active else 0.0
	_tail_gain = 1.0 if active else 0.0
	active = true
	held = true
	note_id = id
	age = id
	note = pitch
	velocity = strength
	source = source_id
	_phase = 0.0
	_frequency = 0.0
	_stage = Stage.ATTACK
	_level = 0.0
	_gate = 0.0
	_envelope_mix = float(patch.envelope_enabled)
	_z1 = 0.0
	_z2 = 0.0
	_table_key = -1


func release() -> void:
	if held:
		held = false
		_stage = Stage.RELEASE
		_release_level = _level


func render(frames: int, patch: SynthPatch, sample_rate: float, filter_target: Vector4) -> PackedFloat32Array:
	_buffer.resize(frames)
	_buffer.fill(0.0)
	var frequency := minf(440.0 * pow(2.0, (note - 69 + (int(patch.base_frequency) - 1) * 12) / 12.0), sample_rate * 0.45)
	var fresh := _frequency == 0.0
	if fresh:
		_frequency = frequency
		_filter = filter_target
	var band := SynthWavetables.band_for(maxf(frequency, _frequency), sample_rate)
	var key := int(patch.waveform) * SynthWavetables.BANDS + band
	if key != _table_key:
		_old_table = _table if not _table.is_empty() else SynthWavetables.get_table(patch.waveform, band)
		_table = SynthWavetables.get_table(patch.waveform, band)
		_table_key = key
		_wave_mix = 1.0 if fresh else 0.0
	var smooth := 1.0 - exp(-1.0 / (0.004 * sample_rate))
	var fade_step := 1.0 / (0.005 * sample_rate)
	var attack := 1.0 / (patch.attack_seconds * sample_rate)
	var decay := (1.0 - patch.sustain_level) / (patch.decay_seconds * sample_rate)
	var release_step := _release_level / (patch.release_seconds * sample_rate)
	var sustain := patch.sustain_level
	var envelope_target := float(patch.envelope_enabled)
	var gate_target := 1.0 if held else 0.0
	for i in range(frames):
		_frequency += (frequency - _frequency) * smooth
		var position := _phase * SynthWavetables.SIZE
		var index := int(position)
		var fraction := position - index
		var sample := lerpf(_table[index], _table[index + 1], fraction)
		if _wave_mix < 1.0:
			var old := lerpf(_old_table[index], _old_table[index + 1], fraction)
			sample = lerpf(old, sample, _wave_mix)
			_wave_mix = minf(1.0, _wave_mix + fade_step)
		_phase += _frequency / sample_rate
		if _phase >= 1.0:
			_phase -= 1.0
		_filter += (filter_target - _filter) * smooth
		var filtered := _filter.x * sample + _z1
		_z1 = 2.0 * _filter.x * sample - _filter.y * filtered + _z2
		_z2 = _filter.x * sample - _filter.z * filtered
		sample = lerpf(sample, filtered, _filter.w)
		match _stage:
			Stage.ATTACK:
				_level = minf(1.0, _level + attack)
				if _level >= 1.0:
					_stage = Stage.DECAY
			Stage.DECAY:
				if _level <= sustain:
					_stage = Stage.SUSTAIN
				else:
					_level = maxf(sustain, _level - decay)
			Stage.SUSTAIN:
				_level += (sustain - _level) * smooth
			Stage.RELEASE:
				_level = maxf(0.0, _level - release_step)
		_gate += (gate_target - _gate) * smooth
		_envelope_mix += (envelope_target - _envelope_mix) * smooth
		var amplitude := lerpf(_gate, _level, _envelope_mix) * velocity
		last_sample = sample * amplitude + _tail * _tail_gain
		_tail_gain = maxf(0.0, _tail_gain - fade_step)
		_buffer[i] = last_sample
		if not held and _gate < 0.00001 and (_level <= 0.0 or _envelope_mix < 0.00001):
			active = false
			last_sample = 0.0
			break
	return _buffer
