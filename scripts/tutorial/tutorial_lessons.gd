class_name SynthTutorialLessons
extends RefCounted

const FILTER_CUTOFF := 2000.0
const FILTER_MARGIN := 500.0
const PLUCK_DECAY := 0.30
const PLUCK_SUSTAIN := 0.20
const PLUCK_RELEASE := 0.40
const REFERENCE_QUESTIONS := ["wave", "filter", "pluck"]

static func steps() -> Array[Dictionary]:
	return [
		{"title": "Learn to make sounds using synthesizer", "body": "Tweak synth settings and listen to the sound it produces", "stage": 0},
		{"title": "Volume and wave shape", "body": "1. Pinch Volume slider to change loudness.\n2. Wave Shape is the base of the sound, try changing it, play on the keyboard and listen.\nScreen on the right shows the signal", "stage": 0},
		{"title": "Guess wave", "body": "Listen, then choose the same wave as you hear.\nPlay first keyboard key to compare", "stage": 0, "question": "wave",
		 "hint": "Choose triangle shape"},
		{"title": "Base frequency", "body": "Base Frequency changes pitch.\nTry Low, Middle and High. Play the keys", "stage": 1},
		{"title": "Low pass filter", "body": "The filter removes bright sounds.\nPinch its slider. Try it.\nListen as you play.", "stage": 2},
		{"title": "Match the sound", "body": "Match the wave and filter.\nUse Middle. Try C4.\nWithin ±500 Hz is fine.", "stage": 2, "question": "filter",
		 "hint": "Saw · Middle · Filter ON\nCutoff: 2,000 Hz (±500).\nEnvelope OFF."},
		{"title": "Shape the loudness", "body": "Attack: rise. Decay: fall.\nSustain: hold. Release: fade.\nTry the envelope sliders.", "stage": 3},
		{"title": "Make a pluck", "body": "Sine · Middle · Filter OFF\nRelease: 0.40 s. Try C4.\nMatch Attack, Decay and Sustain.", "stage": 3, "question": "pluck",
		 "hint": "Sine · Middle · Filter OFF\nEnvelope ON · Attack 0.01 s\nDecay 0.30 s · Sustain 20%\nRelease 0.40 s."},
		{"title": "Try a soft pad", "body": "Hold a few keys.\nSaw · Filter ON: 3,000 Hz\nA 1 s · D 0.6 s\nS 70% · R 1.5 s", "stage": 3,
		 "hint": "Middle · Filter + Envelope ON\nSaw · Cutoff 3,000 Hz\nAttack 1 s · Decay 0.6 s\nSustain 70% · Release 1.5 s"},
		{"title": "Try a bright lead", "body": "Play a short tune.\nSquare · Filter ON: 6,000 Hz\nA 0.01 s · D 0.15 s\nS 65% · R 0.15 s", "stage": 3,
		 "hint": "Middle · Filter + Envelope ON\nSquare · Cutoff 6,000 Hz\nAttack 0.01 s · Decay 0.15 s\nSustain 65% · Release 0.15 s"},
		{"title": "Try a deep bass", "body": "Play a low rhythm.\nLow · Saw · Filter ON: 800 Hz\nA 0.01 s · D 0.2 s\nS 40% · R 0.1 s", "stage": 3,
		 "hint": "Low · Filter + Envelope ON\nSaw · Cutoff 800 Hz\nAttack 0.01 s · Decay 0.2 s\nSustain 40% · Release 0.1 s"},
		{"title": "Your synth. Your sound.", "body": "Tutorial complete!\nKeep playing. Make your own sound.", "stage": 3, "complete": true},
	]

static func reference_patch(question: String) -> SynthPatch:
	var patch := SynthPatch.new()
	patch.base_frequency = SynthPatch.BaseFrequency.MIDDLE
	patch.output_gain = 0.5
	patch.filter_enabled = false
	patch.envelope_enabled = false
	patch.filter_envelope_enabled = false
	match question:
		"wave": patch.waveform = SynthPatch.Waveform.TRIANGLE
		"filter":
			patch.waveform = SynthPatch.Waveform.SAW
			patch.filter_enabled = true
			patch.filter_cutoff_hz = FILTER_CUTOFF
		"pluck":
			patch.waveform = SynthPatch.Waveform.SINE
			patch.envelope_enabled = true
			patch.attack_seconds = 0.01
			patch.decay_seconds = PLUCK_DECAY
			patch.sustain_level = PLUCK_SUSTAIN
			patch.release_seconds = PLUCK_RELEASE
	return patch

static func answer_matches(question: String, patch: SynthPatch) -> bool:
	match question:
		"wave": return patch.waveform == SynthPatch.Waveform.TRIANGLE
		"filter":
			return patch.waveform == SynthPatch.Waveform.SAW \
				and patch.base_frequency == SynthPatch.BaseFrequency.MIDDLE \
				and patch.filter_enabled and not patch.envelope_enabled \
				and absf(patch.filter_cutoff_hz - FILTER_CUTOFF) <= FILTER_MARGIN + 0.000001
		"pluck":
			return patch.waveform == SynthPatch.Waveform.SINE \
				and patch.base_frequency == SynthPatch.BaseFrequency.MIDDLE \
				and not patch.filter_enabled and patch.envelope_enabled \
				and patch.attack_seconds <= 0.120001 \
				and absf(patch.decay_seconds - PLUCK_DECAY) <= 0.200001 \
				and patch.sustain_level >= 0.049999 and patch.sustain_level <= 0.400001 \
				and absf(patch.release_seconds - PLUCK_RELEASE) <= 0.200001
	return false
