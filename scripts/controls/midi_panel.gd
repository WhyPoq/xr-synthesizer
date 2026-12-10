class_name SynthMidiPanel
extends Node3D

@export var instrument: SynthInstrument
@export var tutorial: SynthTutorial
@export var step_midi: SynthStepMidiMap

var _stop_press_timer: Timer
var _stop_held := false
const ENSEMBLE_ENGINE = preload("res://scripts/synth/midi_ensemble.gd")
var _ensemble: SynthEngine
var _ensemble_output: SynthAudioOutput

@onready var play_button: SynthButton = $content/Play
@onready var stop_button: SynthButton = $content/Stop
@onready var playback_light: SynthIndicatorLight = $content/PlaybackLight


func _ready() -> void:
	play_button.pressed.connect(play)
	_stop_press_timer = Timer.new()
	_stop_press_timer.one_shot = true
	_stop_press_timer.wait_time = 0.1
	_stop_press_timer.timeout.connect(_finish_stop_press)
	add_child(_stop_press_timer)
	stop_button.pressed.connect(_on_stop_pressed)
	var stop_touch: ControlTouchArea = stop_button.get_node("TouchArea")
	stop_touch.activated.connect(_on_stop_touch)
	stop_touch.released.connect(_on_stop_released)
	if tutorial:
		tutorial.step_changed.connect(_on_step_changed)
		tutorial.final_play_requested.connect(play)
	_update_buttons()
	set_process(false)


func current_midi_file() -> String:
	if not tutorial or not step_midi:
		return ""
	if tutorial.step_index < 0 or tutorial.step_index >= tutorial.lessons.size():
		return ""
	# Resolve by lesson order, so Back and skipped steps give consistent results.
	for i in range(tutorial.step_index, -1, -1):
		var lesson_id: String = tutorial.lessons[i].get("id", "")
		var path: String = step_midi.midi_by_step.get(lesson_id, "")
		if not path.is_empty():
			return path
	return step_midi.default_midi_file


func play() -> void:
	if not instrument or is_playing():
		return
	if _is_final_step():
		_play_final()
		return
	var path := current_midi_file()
	if path.is_empty():
		return
	# A new playback can start only after Stop or the previous clip finishes.
	if instrument.play_midi(path):
		set_process(true)
	_update_buttons()


func stop() -> void:
	if instrument:
		instrument.engine.stop_midi()
	_clear_ensemble()
	set_process(false)
	_update_buttons()


func _on_step_changed(_index: int) -> void:
	stop()


func _on_stop_pressed() -> void:
	stop_button.set_active(true)
	_stop_press_timer.start()
	stop()


func _on_stop_touch() -> void:
	_stop_held = true


func _on_stop_released() -> void:
	_stop_held = false
	if _stop_press_timer.is_stopped():
		_finish_stop_press()


func _finish_stop_press() -> void:
	if not _stop_held:
		stop_button.set_active(false)


func _process(_delta: float) -> void:
	if _ensemble != null and not _ensemble.is_midi_playing(): _clear_ensemble()
	_update_buttons()
	if not is_playing():
		set_process(false)


func _update_buttons() -> void:
	var playing := is_playing()
	play_button.set_active(playing)
	playback_light.set_active(playing)
	var available := can_play_final() if _is_final_step() else not current_midi_file().is_empty()
	$content/PlayLabel.modulate = Color.WHITE if available else Color(0.4, 0.4, 0.4)


func is_playing() -> bool:
	return (instrument != null and instrument.engine.is_midi_playing()) or (_ensemble != null and _ensemble.is_midi_playing())


func _is_final_step() -> bool:
	return tutorial != null and tutorial.step_index >= 0 and tutorial.step_index < tutorial.lessons.size() and tutorial.lessons[tutorial.step_index].get("complete", false)


func can_play_final() -> bool:
	if not step_midi or not tutorial: return false
	for path in step_midi.final_files():
		if path.is_empty(): return false
	for id in SynthTutorial.FINAL_INSTRUMENT_IDS:
		if not tutorial.created_instruments.has(id): return false
	return true


func _play_final() -> void:
	if not can_play_final():
		push_warning("Final song needs three assigned MIDI files and saved pad, pluck and bass sounds. Complete each recipe first.")
		return
	# Validate every file before starting, so an invalid part never plays a partial song.
	var clips: Array[SynthMidiClip] = []
	for path in step_midi.final_files():
		var clip := SynthMidiClip.new()
		if not clip.load_file(path):
			push_warning("Cannot load final song MIDI: " + path)
			return
		clips.append(clip)
	var patches: Array[SynthPatch] = []
	for id in SynthTutorial.FINAL_INSTRUMENT_IDS:
		patches.append(tutorial.created_instruments[id])
	_clear_ensemble()
	var mixer := ENSEMBLE_ENGINE.new()
	mixer.configure(clips, patches, instrument.polyphony)
	_ensemble = mixer
	if instrument.audio_enabled:
		_ensemble_output = SynthAudioOutput.new()
		_ensemble_output.name = "FinalSongAudio"
		_ensemble_output.top_level = true
		if instrument.audio_output:
			for property_name in ["bus", "volume_db", "max_db", "unit_size", "max_distance", "attenuation_model", "panning_strength"]:
				_ensemble_output.set(property_name, instrument.audio_output.get(property_name))
		add_child(_ensemble_output)
		_ensemble_output.global_position = instrument.audio_output.global_position if instrument.audio_output else instrument.global_position
		_ensemble_output.start(_ensemble)
	set_process(true)
	_update_buttons()


func _clear_ensemble() -> void:
	# Remove the output first to stop and join its audio worker before cleanup.
	if is_instance_valid(_ensemble_output):
		if _ensemble_output.is_inside_tree(): _ensemble_output.get_parent().remove_child(_ensemble_output)
		_ensemble_output.queue_free()
	_ensemble_output = null
	if _ensemble != null: _ensemble.stop_midi()
	_ensemble = null


func _exit_tree() -> void:
	_clear_ensemble()
	if is_instance_valid(instrument):
		instrument.engine.stop_midi()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready(): stop()
