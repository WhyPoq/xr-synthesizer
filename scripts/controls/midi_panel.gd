class_name SynthMidiPanel
extends Node3D

@export var instrument: SynthInstrument
@export var tutorial: SynthTutorial
@export var step_midi: SynthStepMidiMap

var _stop_press_timer: Timer
var _stop_held := false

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
	if not instrument or instrument.engine.is_midi_playing():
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
	_update_buttons()
	if not instrument or not instrument.engine.is_midi_playing():
		set_process(false)


func _update_buttons() -> void:
	var playing := instrument != null and instrument.engine.is_midi_playing()
	play_button.set_active(playing)
	playback_light.set_active(playing)
	$content/PlayLabel.modulate = Color.WHITE if not current_midi_file().is_empty() else Color(0.4, 0.4, 0.4)


func _exit_tree() -> void:
	if is_instance_valid(instrument):
		instrument.engine.stop_midi()
