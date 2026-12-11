class_name SynthPatch
extends Resource

enum BaseFrequency { LOW, MIDDLE, HIGH }
enum Waveform { SINE, TRIANGLE, SAW, SQUARE }

const RANGES = {
	&"base_frequency": Vector2(0, 2),
	&"waveform": Vector2(0, 3),
	&"filter_enabled": Vector2(0, 1),
	&"envelope_enabled": Vector2(0, 1),
	&"filter_envelope_enabled": Vector2(0, 1),
	&"output_gain": Vector2(0.0, 1.0),
	&"filter_cutoff_hz": Vector2(20.0, 20000.0),
	&"attack_seconds": Vector2(0.01, 5.0),
	&"decay_seconds": Vector2(0.01, 5.0),
	&"sustain_level": Vector2(0.0, 1.0),
	&"release_seconds": Vector2(0.01, 5.0),
	&"filter_attack_seconds": Vector2(0.01, 5.0),
	&"filter_decay_seconds": Vector2(0.01, 5.0),
	&"filter_sustain_level": Vector2(0.0, 1.0),
	&"filter_release_seconds": Vector2(0.01, 5.0),
}

@export var base_frequency: BaseFrequency = BaseFrequency.MIDDLE
@export var waveform: Waveform = Waveform.SINE
@export var filter_enabled: bool = true
@export var envelope_enabled: bool = true

## Internal synth gain. The Volume module controls the separate Music bus.
@export var output_gain: float = 0.5
@export var filter_cutoff_hz: float = 20000.0
@export var attack_seconds: float = 0.01
@export var decay_seconds: float = 0.2
@export var sustain_level: float = 0.8
@export var release_seconds: float = 0.3

@export var filter_envelope_enabled: bool = false
@export var filter_attack_seconds: float = 0.01
@export var filter_decay_seconds: float = 0.2
@export var filter_sustain_level: float = 0.5
@export var filter_release_seconds: float = 0.3
