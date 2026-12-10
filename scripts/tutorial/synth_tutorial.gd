class_name SynthTutorial
extends Node3D

signal step_changed(index: int)
signal answer_checked(correct: bool)
signal final_play_requested

@export var instrument: SynthInstrument
@export_range(0.1, 5.0) var reference_note_seconds: float = 1.0
@export_range(0.1, 10.0) var answer_feedback_seconds: float = 2.0

var step_index := 0
var showing_hint := false
var transitioning := false
var lessons: Array[Dictionary] = SynthTutorialLessons.steps()
const FINAL_INSTRUMENT_IDS := ["pad", "lead", "bass"]
var created_instruments: Dictionary[String, SynthPatch] = {}
var _visited := {}
var _completed_steps := {}
var _unlocked_modules := {}
var _unlock_zone: SynthModuleUnlockZone
var _unlock_zones := {}
const UNLOCK_SCENE = preload("res://scenes/tutorial/module_unlock_zone.tscn")
const HAND_INTERACTOR = preload("res://scripts/controls/hand_interactor.gd")
var _reference_synth: SynthInstrument
var _reference_note_id := -1
var _reference_timer: Timer
var _feedback_timer: Timer
var _module_layers := {}
var _buttons: Array[SynthButton] = []
var _press_timers: Array[Timer] = []
var _button_held := {}
var _button_pulsing := {}
var _hint_preferred_font_size := 32
const CONTENT_TOP := 0.069
const CONTENT_BOTTOM := -0.032
const CONTENT_GAP := 0.005
var _body_preferred_font_size := 36

@onready var title_label: Label3D = $Display/Title
@onready var body_label: Label3D = $Display/Body
@onready var hint_label: Label3D = $Display/Hint
@onready var feedback_label: Label3D = $Display/Feedback
@onready var progress_label: Label3D = $Display/Progress
@onready var save_note_label: Label3D = $Display/SaveNote

func _ready() -> void:
	_hint_preferred_font_size = hint_label.font_size
	_body_preferred_font_size = body_label.font_size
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
	_feedback_timer = Timer.new()
	_feedback_timer.name = "AnswerFeedbackTimer"
	_feedback_timer.one_shot = true
	_feedback_timer.timeout.connect(_clear_feedback)
	add_child(_feedback_timer)
	_begin.call_deferred()

func _begin() -> void:
	_prepare_unlock_zones()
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
	# Completed unlock prompts are skipped in either navigation direction.
	var direction := -1 if index < step_index else 1
	while lessons[index].has("unlock") and _unlocked_modules.has(lessons[index].unlock):
		index += direction
		if index < 0 or index >= lessons.size(): return
	if index != step_index and instrument and step_index >= 0 and step_index < lessons.size():
		var previous_id: String = lessons[step_index].get("id", "")
		if previous_id in FINAL_INSTRUMENT_IDS:
			created_instruments[previous_id] = instrument.capture_patch()
	_hide_unlock_zone()
	step_index = index
	showing_hint = false
	transitioning = false
	_stop_reference()
	_clear_feedback()
	var lesson := lessons[step_index]
	var stage: int = lesson.stage
	if instrument:
		var base_active := stage >= 1 and _unlocked_modules.has("BaseFrequency")
		var filter_active := stage >= 2 and _unlocked_modules.has("LowPassFilter")
		var envelope_active := stage >= 3 and _unlocked_modules.has("Envelope")
		if not base_active: instrument.set_parameter(&"base_frequency", SynthPatch.BaseFrequency.MIDDLE)
		if not filter_active: instrument.set_parameter(&"filter_enabled", false)
		if not envelope_active: instrument.set_parameter(&"envelope_enabled", false)
		instrument.set_parameter(&"filter_envelope_enabled", false)
		_set_module_enabled("BaseFrequency", base_active)
		_set_module_enabled("LowPassFilter", filter_active)
		_set_module_enabled("Envelope", envelope_active)
		_set_module_enabled("FilterEnvelope", false)
		if not _visited.has(index):
			if lesson.id == "low_pass":
				instrument.set_parameter(&"filter_cutoff_hz", 5000.0)
		# These settings are supplied by the pluck question, after module defaults.
		if lesson.get("question", "") == "pluck" and envelope_active:
			instrument.set_parameter(&"waveform", SynthPatch.Waveform.SINE)
			instrument.set_parameter(&"filter_enabled", false)
			instrument.set_parameter(&"envelope_enabled", true)
			instrument.set_parameter(&"release_seconds", SynthTutorialLessons.PLUCK_RELEASE)
		if envelope_active and created_instruments.has(lesson.id):
			instrument.apply_patch(created_instruments[lesson.id])
	_visited[index] = true
	if lesson.has("unlock") and not _unlocked_modules.has(lesson.unlock): _show_unlock_zone(lesson.unlock)
	_refresh_display()
	step_changed.emit(step_index)

func action_enabled(index: int) -> bool:
	if transitioning: return false
	var lesson := lessons[step_index]
	match index:
		0: return step_index > 0
		1: return lesson.has("hint")
		2: return (lesson.has("question") or lesson.get("complete", false)) and instrument != null
		3: return not lesson.get("complete", false) and (not lesson.has("unlock") or _unlocked_modules.has(lesson.unlock))
	return false

func perform_action(index: int) -> void:
	if not action_enabled(index): return
	match index:
		0: go_to_step(step_index - 1)
		1:
			showing_hint = not showing_hint
			_refresh_display()
		2:
			if lessons[step_index].get("complete", false): final_play_requested.emit()
			else: listen()
		3:
			if _needs_submission(): submit()
			else:
				_completed_steps[step_index] = true
				go_to_step(step_index + 1)

func _needs_submission() -> bool:
	return lessons[step_index].has("question") and not _completed_steps.has(step_index)

func _prepare_unlock_zones() -> void:
	if not instrument: return
	var tracked_hands: Array[Node3D] = []
	for node in get_tree().root.find_children("*", "Area3D", true, false):
		if node.get_script() == HAND_INTERACTOR: tracked_hands.append(node)
	# Enter the tree while the scene loads, so Mobile/XR can prepare pipelines.
	# Keep these nodes, meshes, materials and audio players alive for every step.
	for module_name in ["BaseFrequency", "LowPassFilter", "Envelope"]:
		var module := instrument.get_node_or_null(module_name) as Node3D
		if module == null or _unlock_zones.has(module_name): continue
		var zone := UNLOCK_SCENE.instantiate() as SynthModuleUnlockZone
		zone.name = "TutorialUnlock"
		zone.visible = false
		zone.hands.assign(tracked_hands)
		zone.unlocked.connect(_on_unlock_zone_completed.bind(module_name))
		module.add_child(zone)
		_unlock_zones[module_name] = zone
	if not _unlock_zones.is_empty(): SynthModuleUnlockZone.prewarm(self, UNLOCK_SCENE)

func _show_unlock_zone(module_name: String) -> void:
	_unlock_zone = _unlock_zones.get(module_name) as SynthModuleUnlockZone
	if is_instance_valid(_unlock_zone): _unlock_zone.activate()

func _on_unlock_zone_completed(module_name: String) -> void:
	if is_instance_valid(_unlock_zone) and _unlock_zone == _unlock_zones.get(module_name):
		_finish_module_unlock(module_name, step_index)

func _hide_unlock_zone() -> void:
	if is_instance_valid(_unlock_zone):
		_unlock_zone.visible = false
		_unlock_zone.set_physics_process(false)
	_unlock_zone = null

func _finish_module_unlock(module_name: String, unlock_step: int) -> void:
	if step_index != unlock_step or lessons[step_index].get("unlock", "") != module_name: return
	if _unlocked_modules.has(module_name): return
	_unlocked_modules[module_name] = true
	_completed_steps[step_index] = true
	go_to_step(unlock_step + 1)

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
	_show_feedback("Listen. Then try C4.", Color(0.55, 0.85, 1.0))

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
	if correct:
		go_to_step(step_index + 1)
	else:
		_refresh_display()
	_show_feedback("Correct!" if correct else "Not yet. Try again.", Color(0.5, 1.0, 0.65) if correct else Color(1.0, 0.72, 0.4), true)

func _show_feedback(message: String, color: Color, temporary: bool = false) -> void:
	_feedback_timer.stop()
	feedback_label.modulate = color
	feedback_label.text = _display_text(message)
	feedback_label.show()
	if temporary: _feedback_timer.start(answer_feedback_seconds)

func _clear_feedback() -> void:
	_feedback_timer.stop()
	feedback_label.text = ""
	feedback_label.hide()

func _refresh_display() -> void:
	var lesson := lessons[step_index]
	title_label.text = _display_text(lesson.title)
	body_label.text = _display_text(lesson.body)
	body_label.font_size = _body_preferred_font_size
	hint_label.visible = showing_hint
	hint_label.text = _display_text("Hint:\n" + str(lesson.hint).strip_edges()) if lesson.has("hint") else ""
	save_note_label.text = lesson.get("save_note", "")
	save_note_label.visible = not save_note_label.text.is_empty()
	_layout_display()
	progress_label.text = "All done" if lesson.get("complete", false) else "%d / %d" % [step_index + 1, lessons.size() - 1]
	_refresh_actions()

static func _display_text(source: String) -> String:
	if source.is_empty(): return source
	var lines := source.replace("\r\n", "\n").replace("\r", "\n").split("\n", true)
	for i in lines.size():
		# Label3D assigns no height to an empty shaped line. WORD JOINER has
		# zero visible width, but supplies the font metrics for a blank row.
		if lines[i].strip_edges().is_empty(): lines[i] += "\u2060"
	return "\n".join(lines)

func _text_height(label: Label3D) -> float:
	if label.text.is_empty(): return 0.0
	var font: Font = label.font if label.font else ThemeDB.fallback_font
	return (font.get_multiline_string_size(label.text, label.horizontal_alignment, label.width, label.font_size).y + label.outline_size * 2) * label.pixel_size

func _layout_display() -> void:
	# Reserve hint space even when closed. Toggling Hint only changes visibility,
	# never the body font, position, or wrapping.
	title_label.position = Vector3(0, 0.095, 0)
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	title_label.font_size = 42
	while _text_height(title_label) > 0.022 and title_label.font_size > 28:
		title_label.font_size -= 1
	progress_label.position.y = 0.103
	body_label.position = Vector3(-0.086, CONTENT_TOP, 0)
	body_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	body_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	hint_label.position = Vector3(-0.086, CONTENT_BOTTOM, 0)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	hint_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	save_note_label.position = Vector3(-0.086, CONTENT_BOTTOM, 0)
	var note_height := _text_height(save_note_label)
	if note_height > 0.0: hint_label.position.y += note_height + CONTENT_GAP
	body_label.font_size = _body_preferred_font_size
	hint_label.font_size = _hint_preferred_font_size
	var available := CONTENT_TOP - CONTENT_BOTTOM
	var gap := CONTENT_GAP * (int(not hint_label.text.is_empty()) + int(note_height > 0.0))
	while _text_height(body_label) + _text_height(hint_label) + note_height + gap > available:
		if body_label.font_size > 24:
			body_label.font_size -= 1
		elif hint_label.font_size > 28:
			hint_label.font_size -= 1
		else:
			# Accommodate unusually long custom lessons without overlapping.
			if body_label.font_size <= 16: break
			body_label.font_size -= 1

func _refresh_actions() -> void:
	var names := ["Back", "Hint", "", "Submit" if _needs_submission() else "Next"]
	if lessons[step_index].get("complete", false): names[2] = "Play"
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
	_hide_unlock_zone()
	for zone in _unlock_zones.values():
		if is_instance_valid(zone):
			zone.hide()
			zone.queue_free()
	_unlock_zones.clear()
	_stop_reference()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT: _stop_reference()
