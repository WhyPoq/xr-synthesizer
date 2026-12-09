class_name SynthVoice
extends RefCounted

const CONTROL_FRAMES := 32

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
var _volume_level: float = 0.0
var _volume_step: float = 0.0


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
	_volume_level = 0.0
	_volume_step = 0.0


func release() -> void:
	if held:
		held = false
		envelope.level = _volume_level
		envelope.release()
		filter_envelope.release()
		_control_left = 0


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
	# Keep hot state in typed locals; envelopes update every 32 samples with linear ramps.
	var phase := _phase
	var current_frequency := _frequency
	var alpha := _filter.x
	var filter_mix := _filter.y
	var target_alpha := target.x
	var target_mix := target.y
	var z1 := _z1
	var z2 := _z2
	var gate := _gate
	var envelope_mix := _envelope_mix
	var amplitude := _amplitude
	var volume_level := _volume_level
	var volume_step := _volume_step
	var control_left := _control_left
	var wave_mix := _wave_mix
	var table := _table
	var old_table := _old_table
	var strength := velocity
	for i in range(frames):
		current_frequency += (frequency - current_frequency) * smooth
		var position := phase * SynthWavetables.SIZE
		var index := int(position)
		var fraction := position - index
		var sample := lerpf(table[index], table[index + 1], fraction)
		if wave_mix < 1.0:
			var old := lerpf(old_table[index], old_table[index + 1], fraction)
			sample = lerpf(old, sample, wave_mix)
			wave_mix = minf(1.0, wave_mix + fade_step)
		phase += current_frequency / rate
		if phase >= 1.0:
			phase -= 1.0
		if control_left == 0:
			volume_step = (envelope.advance(CONTROL_FRAMES) - volume_level) / CONTROL_FRAMES
			var level := filter_envelope.advance(CONTROL_FRAMES)
			if filter_modulated:
				var cutoff := 20.0 * pow(patch.filter_cutoff_hz / 20.0, level)
				target_alpha = coefficients(cutoff, rate, patch.filter_enabled).x
			control_left = CONTROL_FRAMES
		control_left -= 1
		volume_level = maxf(0.0, volume_level + volume_step)
		alpha += (target_alpha - alpha) * smooth
		filter_mix += (target_mix - filter_mix) * smooth
		# Each stage is a bounded blend, even while the cutoff/envelope changes.
		z1 += alpha * (sample - z1)
		z2 += alpha * (z1 - z2)
		sample = lerpf(sample, z2, filter_mix)
		gate += (gate_target - gate) * smooth
		envelope_mix += (envelope_target - envelope_mix) * smooth
		amplitude += (lerpf(gate, volume_level, envelope_mix) * strength - amplitude) * amplitude_smooth
		_buffer[i] = sample * amplitude
		if not held and gate < 0.00001 and amplitude < 0.00001 and (volume_level < 0.00001 or envelope_mix < 0.00001):
			active = false
			break
	_phase = phase
	_frequency = current_frequency
	_filter = Vector2(alpha, filter_mix)
	_z1 = z1
	_z2 = z2
	_gate = gate
	_envelope_mix = envelope_mix
	_amplitude = amplitude
	_volume_level = volume_level
	_volume_step = volume_step
	_control_left = control_left
	_wave_mix = wave_mix
	return _buffer


static func coefficients(cutoff: float, rate: float, enabled: bool) -> Vector2:
	var omega := TAU * clampf(cutoff, 20.0, rate * 0.45) / rate
	# Compensate two identical poles so the complete filter is -3 dB at cutoff.
	var factor := 2.0 * (sqrt(2.0) + 1.0) * (1.0 - cos(omega))
	var alpha := 2.0 * factor / (factor + sqrt(factor * factor + 4.0 * factor))
	return Vector2(alpha, float(enabled))
