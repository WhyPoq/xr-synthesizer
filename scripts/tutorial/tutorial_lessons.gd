class_name SynthTutorialLessons
extends RefCounted

const FILTER_CUTOFF := 2000.0
const FILTER_MARGIN := 500.0
const PLUCK_DECAY := 0.30
const PLUCK_SUSTAIN := 0.20
const PLUCK_RELEASE := 0.40
const REFERENCE_QUESTIONS := ["wave", "filter", "pluck"]
const LESSON_IDS := ["intro", "volume_wave", "wave_question", "base_frequency", "low_pass", "filter_question", "envelope", "pluck_question", "pad", "lead", "bass", "complete"]

static func steps() -> Array[Dictionary]:
	var lessons: Array[Dictionary] = [
		{"title": "Learn to make sounds using synthesizer", "body": "", "stage": 0},
		{"title": "Volume and wave shape", "body": "1. Pinch Volume slider to change loudness\n\n2. Wave Shape is the base of the sound\nTry changing it", "stage": 0},
		{"title": "Guess the wave", "body": "Listen, then choose the same wave as you hear.\n\nPlay the first keyboard key to compare", "stage": 0, "question": "wave",
		 "hint": "Choose triangle shape"},
		{"title": "Base frequency", "body": "Base Frequency changes pitch.\nTry Low, Middle and High. Play the keys", "stage": 1},
		{"title": "Low pass filter", "body": "The filter removes bright sounds.\nPinch the slider to move it. Try it out", "stage": 2},
		{"title": "Match the sound", "body": "Match the wave and filter.\nUse \"Middle\" base frequency\nWithin ±500 Hz is fine", "stage": 2, "question": "filter",
		 "hint": "\n- Saw wave\n- Cutoff: 2,000 Hz (±500)"},
		{"title": "Envelope", "body": "Envelope changes the volume over time\n\n- Attack: how fast volume increases\n- Decay: how fast volume falls off\n- Sustain: on what level volume stays\n- Release: how fast volume fades\n\nTry it out", "stage": 3},
		{"title": "Make a pluck", "body": "Use these settings:\n- Sine wave\n- \"Middle\" Base Frequency\n- Turn off Filter (use switch)\n- Release: 0.40 s\nMatch Attack, Decay and Sustain of the sample", "stage": 3, "question": "pluck",
		 "hint": "\n- Attack 0.01 s\n-Decay 0.30 s\n-Sustain 20%\n"},
		{"title": "Try a soft pad", "body": "Hold a few keys.\nSaw · Filter ON: 3,000 Hz\nA 1 s · D 0.6 s\nS 70% · R 1.5 s", "stage": 3,
		 "hint": "Middle · Filter + Envelope ON\nSaw · Cutoff 3,000 Hz\nAttack 1 s · Decay 0.6 s\nSustain 70% · Release 1.5 s"},
		{"title": "Try a bright lead", "body": "Play a short tune.\nSquare · Filter ON: 6,000 Hz\nA 0.01 s · D 0.15 s\nS 65% · R 0.15 s", "stage": 3,
		 "hint": "Middle · Filter + Envelope ON\nSquare · Cutoff 6,000 Hz\nAttack 0.01 s · Decay 0.15 s\nSustain 65% · Release 0.15 s"},
		{"title": "Try a deep bass", "body": "Play a low rhythm.\nLow · Saw · Filter ON: 800 Hz\nA 0.01 s · D 0.2 s\nS 40% · R 0.1 s", "stage": 3,
		 "hint": "Low · Filter + Envelope ON\nSaw · Cutoff 800 Hz\nAttack 0.01 s · Decay 0.2 s\nSustain 40% · Release 0.1 s"},
		{"title": "Congrats", "body": "Tutorial complete!\nKeep playing. Make your own sound.", "stage": 3, "complete": true},
	]
	var expanded: Array[Dictionary] = []
	var previous_stage := 0
	var modules := {1: ["BaseFrequency", "Base Frequency"], 2: ["LowPassFilter", "Low Pass Filter"], 3: ["Envelope", "Envelope"]}
	for i in lessons.size():
		var lesson := lessons[i]
		lesson["id"] = LESSON_IDS[i]
		if int(lesson.stage) > previous_stage:
			var module: Array = modules[int(lesson.stage)]
			expanded.append({"id": "unlock_" + module[0], "title": "Unlock " + module[1],
				"body": "Hold your hand in the Unlock square\nfor 2 seconds.", "stage": previous_stage, "unlock": module[0]})
			previous_stage = int(lesson.stage)
		expanded.append(lesson)
	return expanded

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
