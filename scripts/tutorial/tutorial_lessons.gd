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
		{"title": "", "body": "Learn to make sounds using synthesizer", "stage": 0},
		{"title": "Volume and wave shape", "body": "1. Pinch Volume slider to change loudness\n\n2. Wave Shape is the base of the sound\nTry changing it", "stage": 0},
		{"title": "Guess the wave", "body": "Listen, then choose the same wave as you hear.\n\nPlay the first keyboard key to compare", "stage": 0, "question": "wave",
		 "hint": "Choose triangle shape"},
		{"title": "Base frequency", "body": "Base Frequency changes pitch.\nTry Low, Middle and High. Play the keys", "stage": 1},
		{"title": "Low pass filter", "body": "The filter removes bright sounds.\nPinch the slider to move it. Try it out", "stage": 2},
		{"title": "Match the sound", "body": "Match the wave and filter.\nBase Frequency can be anything.\nWithin ±500 Hz is fine", "stage": 2, "question": "filter",
		 "hint": "\n- Saw wave\n- Cutoff: 2,000 Hz (±500)"},
		{"title": "Envelope", "body": "Envelope changes the volume over time\n\n- Attack: how fast volume increases\n- Decay: how fast volume falls off\n- Sustain: on what level volume stays\n- Release: how fast volume fades\n\nTry it out", "stage": 3},
		{"title": "Make a pluck", "body": "Use these settings:\n- Sine wave\n- Any Base Frequency\n- Turn off Filter (use switch)\n- Release: any value\nMatch Attack, Decay and Sustain of the sample", "stage": 3, "question": "pluck",
		 "hint": "\n- Attack 0.01 s\n- Decay 0.30 s\n- Sustain 20%\n"},
		{"title": "Make a soft pad", "body": "Use these settings:\n- Saw wave\n- \"Middle\" Base Frequency\n- Turn on Filter and Envelope\n- Cutoff: 3,000 Hz\n- Attack: 1 s\n- Decay: 0.6 s\n- Sustain: 70%\n- Release: 1.5 s", "stage": 3,
		 "hint": "Hold a few keys for a soft chord.\nPress Play to hear your sound"},
		{"title": "Make a bright lead", "body": "Use these settings:\n- Square wave\n- \"Middle\" Base Frequency\n- Turn on Filter and Envelope\n- Cutoff: 6,000 Hz\n- Attack: 0.01 s\n- Decay: 0.15 s\n- Sustain: 65%\n- Release: 0.15 s", "stage": 3,
		 "hint": "Try playing a short tune.\nPress Play to hear your sound"},
		{"title": "Make a deep bass", "body": "Use these settings:\n- Saw wave\n- \"Low\" Base Frequency\n- Turn on Filter and Envelope\n- Cutoff: 800 Hz\n- Attack: 0.01 s\n- Decay: 0.2 s\n- Sustain: 40%\n- Release: 0.1 s", "stage": 3,
		 "hint": "Try playing a low rhythm.\nPress Play to hear your sound"},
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
				"body": "Hold your hand in the Unlock cube\nfor 2 seconds.", "stage": previous_stage, "unlock": module[0]})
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
				and patch.filter_enabled and not patch.envelope_enabled \
				and absf(patch.filter_cutoff_hz - FILTER_CUTOFF) <= FILTER_MARGIN + 0.000001
		"pluck":
			return patch.waveform == SynthPatch.Waveform.SINE \
				and not patch.filter_enabled and patch.envelope_enabled \
				and patch.attack_seconds <= 0.120001 \
				and absf(patch.decay_seconds - PLUCK_DECAY) <= 0.200001 \
				and patch.sustain_level >= 0.049999 and patch.sustain_level <= 0.400001
	return false
