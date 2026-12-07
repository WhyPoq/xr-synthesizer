class_name SynthVoice
extends RefCounted

var active: bool = false
var held: bool = false
var note_id: int = -1
var note: int
var source: StringName
var velocity: float
var age: int
var envelope := SynthEnvelope.new()
var filter_envelope := SynthEnvelope.new()
var _phase: float = 0.0
var _frequency: float = 0.0
var _gate: float = 0.0
var _envelope_mix: float = 1.0
var _filter: Vector2
var _z1: float = 0.0
var _z2: float = 0.0
var _control_left: int = 0
var _table_key: int = -1
var _table := PackedFloat32Array()
var _old_table := PackedFloat32Array()
var _wave_mix: float = 1.0
var _buffer := PackedFloat32Array()
var _amplitude: float = 0.0


func start(id: int, pitch: int, strength: float, source_id: StringName, patch: SynthPatch) -> void:
	# Reuse this oscillator immediately; continuous phase/filter state avoids a hard edge.
	if not active:
		_phase = 0.0
		_frequency = 0.0
		_gate = 0.0
		_amplitude = 0.0
		_envelope_mix = float(patch.envelope_enabled)
		_z1 = 0.0
		_z2 = 0.0
		_table_key = -1
	active = true
	held = true
	note_id = id
	age = id
	note = pitch
	velocity = strength
	source = source_id
	envelope.reset()
	filter_envelope.reset()
	_control_left = 0


func release() -> void:
	if held:
		held = false
		envelope.release()
		filter_envelope.release()


func render(frames: int, patch: SynthPatch, rate: float, filter_target: Vector2) -> PackedFloat32Array:
	_buffer.resize(frames)
	_buffer.fill(0.0)
	var register_offset: int = [-24, 0, 12][patch.base_frequency]
	var frequency := minf(440.0 * pow(2.0, (note - 69 + register_offset) / 12.0), rate * 0.45)
	var fresh := _frequency == 0.0
	if fresh:
		_frequency = frequency
		_filter = filter_target if not patch.filter_envelope_enabled else coefficients(20.0, rate, patch.filter_enabled)
	var band := SynthWavetables.band_for(maxf(frequency, _frequency), rate)
	var key := int(patch.waveform) * SynthWavetables.BANDS + band
	if key != _table_key:
		_old_table = _table if not _table.is_empty() else SynthWavetables.get_table(patch.waveform, band)
		_table = SynthWavetables.get_table(patch.waveform, band)
		_table_key = key
		_wave_mix = 1.0 if fresh else 0.0
	var smooth := 1.0 - exp(-1.0 / (0.004 * rate))
	var amplitude_smooth := 1.0 - exp(-1.0 / (0.0015 * rate))
	var fade_step := 1.0 / (0.005 * rate)
	envelope.configure(patch.attack_seconds, patch.decay_seconds, patch.sustain_level, patch.release_seconds, rate)
	filter_envelope.configure(patch.filter_attack_seconds, patch.filter_decay_seconds, patch.filter_sustain_level, patch.filter_release_seconds, rate)
	var envelope_target := float(patch.envelope_enabled)
	var gate_target := 1.0 if held else 0.0
	var target := filter_target
	var filter_modulated := patch.filter_envelope_enabled
	if filter_modulated:
		target = coefficients(20.0 * pow(patch.filter_cutoff_hz / 20.0, filter_envelope.level), rate, patch.filter_enabled)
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
		_phase += _frequency / rate
		if _phase >= 1.0:
			_phase -= 1.0
		if _control_left == 0:
			var level := filter_envelope.advance(32)
			if filter_modulated:
				var cutoff := 20.0 * pow(patch.filter_cutoff_hz / 20.0, level)
				target = coefficients(cutoff, rate, patch.filter_enabled)
			_control_left = 32
		_control_left -= 1
		_filter += (target - _filter) * smooth
		# Each stage is a bounded blend, even while the cutoff/envelope changes.
		_z1 += _filter.x * (sample - _z1)
		_z2 += _filter.x * (_z1 - _z2)
		sample = lerpf(sample, _z2, _filter.y)
		var level := envelope.advance()
		_gate += (gate_target - _gate) * smooth
		_envelope_mix += (envelope_target - _envelope_mix) * smooth
		_amplitude += (lerpf(_gate, level, _envelope_mix) * velocity - _amplitude) * amplitude_smooth
		_buffer[i] = sample * _amplitude
		if not held and _gate < 0.00001 and _amplitude < 0.00001 and (level <= 0.0 or _envelope_mix < 0.00001):
			active = false
			break
	return _buffer


static func coefficients(cutoff: float, rate: float, enabled: bool) -> Vector2:
	var omega := TAU * clampf(cutoff, 20.0, rate * 0.45) / rate
	# Compensate two identical poles so the complete filter is -3 dB at cutoff.
	var factor := 2.0 * (sqrt(2.0) + 1.0) * (1.0 - cos(omega))
	var alpha := 2.0 * factor / (factor + sqrt(factor * factor + 4.0 * factor))
	return Vector2(alpha, float(enabled))
