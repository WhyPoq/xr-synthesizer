extends Node

@export var midi_data: SynthMidiData
@export_file("*.mid", "*.midi") var midi_file: String = ""

var _instrument: SynthInstrument
var _clip := SynthMidiClip.new()
var _button: SynthButton
var _loaded: bool = false


func _ready() -> void:
	_button = get_parent() as SynthButton
	var ancestor := _button.get_parent()
	while ancestor and not ancestor is SynthInstrument:
		ancestor = ancestor.get_parent()
	_instrument = ancestor as SynthInstrument
	_button.pressed.connect(_toggle)
	set_process(false)


func _toggle() -> void:
	if not _instrument:
		push_warning("MIDI button needs a SynthInstrument ancestor")
		return
	if _instrument.engine.is_midi_playing():
		_instrument.engine.stop_midi()
	else:
		if not _loaded:
			_loaded = _clip.load_file(midi_file) if not midi_file.is_empty() else midi_data != null and _clip.parse(midi_data.bytes)
		if not _loaded:
			push_warning("Cannot load MIDI: assign MIDI data or a valid exported MIDI file")
			return
		_instrument.engine.play_midi(_clip)
	_update()


func _process(_delta: float) -> void:
	_update()


func _update() -> void:
	var playing := _instrument.engine.is_midi_playing()
	_button.set_active(playing)
	set_process(playing)
