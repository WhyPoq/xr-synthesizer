class_name SynthTutorial
extends Node3D

signal step_changed(index: int)
signal answer_checked(correct: bool)

@export var instrument: SynthInstrument
@export var correct_pause: float = 1.1
@export_range(0.1, 5.0) var reference_note_seconds: float = 1.0

var step_index := 0
var showing_hint := false
var transitioning := false
var lessons: Array[Dictionary] = SynthTutorialLessons.steps()
var _visited := {}
var _completed_steps := {}
var _generation := 0
var _reference_synth: SynthInstrument
var _reference_note_id := -1
var _reference_timer: Timer
var _module_layers := {}
var _buttons: Array[SynthButton] = []
var _press_timers: Array[Timer] = []
var _button_held := {}
var _button_pulsing := {}

@onready var title_label: Label3D = $Display/Title
@onready var body_label: Label3D = $Display/Body
@onready var hint_label: Label3D = $Display/Hint
@onready var feedback_label: Label3D = $Display/Feedback
@onready var progress_label: Label3D = $Display/Progress

func _ready() -> void:
	_buttons.assign([$content/ButtonLeft, $content/ButtonHint, $content/ButtonListen, $content/ButtonRight])
	for i in _buttons.size():
		var button := _buttons[i]
		button.pressed.connect(_on_button_pressed.bind(i))
		var touch: ControlTouchArea = button.get_node("TouchArea")
		touch.released.connect(_on_button_released.bind(i))
		var press_timer := Timer.new()
		press_timer.one_shot = true
		press_timer.wait_time = 0.1
		press_timer.timeout.connect(_on_press_timeout.bind(i))
		add_child(press_timer)
		_press_timers.append(press_timer)
	_reference_timer = Timer.new()
	_reference_timer.name = "ReferenceNoteTimer"
	_reference_timer.one_shot = true
	_reference_timer.timeout.connect(_on_reference_timeout)
	add_child(_reference_timer)
	_begin.call_deferred()

func _begin() -> void:
	if instrument:
		instrument.all_notes_off()
		instrument.set_parameter(&"waveform", SynthPatch.Waveform.SINE)
		instrument.set_parameter(&"base_frequency", SynthPatch.BaseFrequency.MIDDLE)
		instrument.set_parameter(&"output_gain", 0.5)
		instrument.set_parameter(&"filter_enabled", false)
		instrument.set_parameter(&"envelope_enabled", false)
		instrument.set_parameter(&"filter_envelope_enabled", false)
	go_to_step(0)

func go_to_step(index: int) -> void:
	if index < 0 or index >= lessons.size(): return
	_generation += 1
	step_index = index
	showing_hint = false
	transitioning = false
	_stop_reference()
	feedback_label.text = ""
	var lesson := lessons[step_index]
	var stage: int = lesson.stage
	if instrument:
		if stage < 1: instrument.set_parameter(&"base_frequency", SynthPatch.BaseFrequency.MIDDLE)
		if stage < 2: instrument.set_parameter(&"filter_enabled", false)
		if stage < 3: instrument.set_parameter(&"envelope_enabled", false)
		instrument.set_parameter(&"filter_envelope_enabled", false)
		_set_module_enabled("BaseFrequency", stage >= 1)
		_set_module_enabled("LowPassFilter", stage >= 2)
		_set_module_enabled("Envelope", stage >= 3)
		_set_module_enabled("FilterEnvelope", false)
		if not _visited.has(index):
			if index == 4:
				instrument.set_parameter(&"filter_cutoff_hz", 5000.0)
		# These settings are supplied by the pluck question, after module defaults.
		if index == 7:
			instrument.set_parameter(&"waveform", SynthPatch.Waveform.SINE)
			instrument.set_parameter(&"base_frequency", SynthPatch.BaseFrequency.MIDDLE)
			instrument.set_parameter(&"filter_enabled", false)
			instrument.set_parameter(&"envelope_enabled", true)
			instrument.set_parameter(&"release_seconds", SynthTutorialLessons.PLUCK_RELEASE)
	_visited[index] = true
	_refresh_display()
	step_changed.emit(step_index)

func action_enabled(index: int) -> bool:
	if transitioning: return false
	var lesson := lessons[step_index]
	match index:
		0: return step_index > 0
		1: return lesson.has("hint")
		2: return lesson.has("question") and instrument != null
		3: return not lesson.get("complete", false)
	return false

func perform_action(index: int) -> void:
	if not action_enabled(index): return
	match index:
		0: go_to_step(step_index - 1)
		1:
			showing_hint = not showing_hint
			_refresh_display()
		2: listen()
		3:
			if _needs_submission(): submit()
			else:
				_completed_steps[step_index] = true
				go_to_step(step_index + 1)

func _needs_submission() -> bool:
	return lessons[step_index].has("question") and not _completed_steps.has(step_index)

func listen() -> void:
	if not instrument or not lessons[step_index].has("question"): return
	var kind: String = lessons[step_index].question
	_stop_reference()
	_reference_synth = SynthInstrument.new()
	_reference_synth.name = "ReferenceSynth"
	_reference_synth.top_level = true
	_reference_synth.polyphony = instrument.polyphony
	_reference_synth.audio_enabled = instrument.audio_enabled
	_reference_synth.initial_patch = SynthTutorialLessons.reference_patch(kind)
	if instrument.audio_output:
		var output := SynthAudioOutput.new()
		output.name = "AudioOutput"
		# Listen from the same speaker, with the same spatial audio settings.
		for property_name in ["bus", "volume_db", "max_db", "unit_size", "max_distance", "attenuation_model", "panning_strength"]:
			output.set(property_name, instrument.audio_output.get(property_name))
		_reference_synth.audio_output = output
		_reference_synth.add_child(output)
	add_child(_reference_synth)
	if instrument.audio_output:
		_reference_synth.global_position = instrument.audio_output.global_position
	else:
		_reference_synth.global_position = instrument.global_position
	_reference_note_id = _reference_synth.note_on(60, 1.0, &"tutorial_reference")
	_reference_timer.start(reference_note_seconds)
	feedback_label.modulate = Color(0.55, 0.85, 1.0)
	feedback_label.text = "Listen. Then try C4."

func _on_reference_timeout() -> void:
	if not is_instance_valid(_reference_synth): return
	if _reference_note_id >= 0:
		_reference_synth.note_off(_reference_note_id)
		_reference_note_id = -1
		# Let the preset's release finish before stopping its audio worker.
		_reference_timer.start(maxf(0.5, _reference_synth.patch.release_seconds + 0.05))
	else:
		_stop_reference()

func _stop_reference() -> void:
	if is_instance_valid(_reference_timer): _reference_timer.stop()
	_reference_note_id = -1
	if not is_instance_valid(_reference_synth): return
	var previous := _reference_synth
	_reference_synth = null
	previous.all_notes_off()
	# Removing it also stops and joins SynthAudioOutput's rendering thread.
	if previous.is_inside_tree(): previous.get_parent().remove_child(previous)
	previous.queue_free()

func submit() -> void:
	if transitioning or not instrument: return
	var lesson := lessons[step_index]
	if not lesson.has("question"): return
	if _completed_steps.has(step_index):
		go_to_step(step_index + 1)
		return
	var correct := SynthTutorialLessons.answer_matches(lesson.question, instrument.patch)
	if correct: _completed_steps[step_index] = true
	answer_checked.emit(correct)
	showing_hint = false
	_refresh_display()
	feedback_label.modulate = Color(0.5, 1.0, 0.65) if correct else Color(1.0, 0.72, 0.4)
	feedback_label.text = "Correct!" if correct else "Not yet. Try again."
	if correct:
		transitioning = true
		_refresh_actions()
		_advance_after_correct(_generation)

func _advance_after_correct(generation: int) -> void:
	await get_tree().create_timer(correct_pause).timeout
	if generation == _generation and is_inside_tree(): go_to_step(step_index + 1)

func _refresh_display() -> void:
	var lesson := lessons[step_index]
	title_label.text = lesson.title
	body_label.text = lesson.body
	hint_label.visible = showing_hint
	hint_label.text = "Hint: " + lesson.hint if showing_hint else ""
	progress_label.text = "All done" if lesson.get("complete", false) else "%d / 11" % (step_index + 1)
	_refresh_actions()

func _refresh_actions() -> void:
	var names := ["Back", "Hint", "Listen", "Submit" if _needs_submission() else "Next"]
	for i in _buttons.size():
		var enabled := action_enabled(i)
		var label: Label3D = _buttons[i].get_node("ActionLabel")
		label.text = names[i] if enabled else ""
		label.modulate = Color(0.88, 1.0, 0.92) if enabled else Color(0.25, 0.3, 0.27)
		var touch: ControlTouchArea = _buttons[i].get_node("TouchArea")
		# Physical buttons remain usable even when their action label is blank.
		touch.set_deferred("collision_layer", 1048576)

func _on_button_pressed(index: int) -> void:
	if index < 0 or index >= _buttons.size(): return
	# Animate before navigation changes this button's action or disables it.
	_button_held[index] = true
	_button_pulsing[index] = true
	_buttons[index].set_active(true)
	_press_timers[index].start()
	perform_action(index)

func _on_button_released(index: int) -> void:
	_button_held[index] = false
	if _press_timers[index].is_stopped(): _finish_button_press(index)

func _on_press_timeout(index: int) -> void:
	if not _button_held.get(index, false): _finish_button_press(index)

func _finish_button_press(index: int) -> void:
	_button_pulsing[index] = false
	_buttons[index].set_active(false)

func _set_module_enabled(module_name: String, enabled: bool) -> void:
	var module := instrument.get_node_or_null(module_name)
	if module == null: return
	var content := module.get_node_or_null("content") as Node3D
	if content == null: return
	var appearing := enabled and not content.visible
	if appearing:
		var parameters := {"LowPassFilter": &"filter_enabled", "Envelope": &"envelope_enabled", "FilterEnvelope": &"filter_envelope_enabled"}
		if parameters.has(module_name): instrument.set_parameter(parameters[module_name], true)
	for node in content.find_children("*", "Area3D", true, false):
		if not _module_layers.has(node): _module_layers[node] = node.collision_layer
		if not enabled and node is ControlGrabArea and is_instance_valid(node.holder): node.release(node.holder)
		node.set_deferred("collision_layer", _module_layers[node] if enabled else 0)
	content.visible = enabled
	content.process_mode = Node.PROCESS_MODE_INHERIT if enabled else Node.PROCESS_MODE_DISABLED

func _exit_tree() -> void:
	_generation += 1
	_stop_reference()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT: _stop_reference()
