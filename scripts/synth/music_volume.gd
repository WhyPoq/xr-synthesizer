extends RefCounted

const BUS_NAME := &"Music"

class VolumeEvents:
	extends RefCounted
	signal changed(value: float)

static var _events := VolumeEvents.new()

static func ensure_bus() -> int:
	var index := AudioServer.get_bus_index(BUS_NAME)
	if index < 0:
		AudioServer.add_bus()
		index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, BUS_NAME)
		AudioServer.set_bus_send(index, &"Master")
	return index

static func get_volume() -> float:
	var index := ensure_bus()
	if AudioServer.is_bus_mute(index): return 0.0
	return clampf(db_to_linear(AudioServer.get_bus_volume_db(index)), 0.0, 1.0)

static func set_volume(value: float) -> void:
	if not is_finite(value): return
	value = clampf(value, 0.0, 1.0)
	if is_equal_approx(value, get_volume()): return
	var index := ensure_bus()
	AudioServer.set_bus_mute(index, value == 0.0)
	if value > 0.0: AudioServer.set_bus_volume_db(index, linear_to_db(value))
	_events.changed.emit(value)

static func watch_volume(update: Callable) -> void:
	_events.changed.connect(update)
	update.call(get_volume())
