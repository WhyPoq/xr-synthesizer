class_name SynthMidiClip
extends RefCounted

class Event:
	extends RefCounted
	var seconds: float
	var status: int
	var data1: int
	var data2: int

	func _init(time: float, kind: int, first: int, second: int) -> void:
		seconds = time
		status = kind
		data1 = first
		data2 = second

var events: Array[Event] = []
var duration: float = 0.0
var _data: PackedByteArray
var _position: int
var _valid: bool
var _raw: Array = []


func load_file(path: String) -> bool:
	return parse(FileAccess.get_file_as_bytes(path))


func parse(data: PackedByteArray) -> bool:
	events.clear()
	_raw.clear()
	duration = 0.0
	_data = data
	_position = 0
	_valid = true
	if _number(4) != 0x4d546864:
		return false
	var header_length := _number(4)
	var format := _number(2)
	var tracks := _number(2)
	var division := _number(2)
	if not _valid or header_length < 6 or format > 1 or tracks < 1 or (format == 0 and tracks != 1) or division == 0 or division & 0x8000:
		return false
	_position = 8 + header_length
	for track in range(tracks):
		if _number(4) != 0x4d54726b:
			return false
		var length := _number(4)
		var end := _position + length
		if not _valid or end > _data.size():
			return false
		_parse_track(end)
		if not _valid:
			return false
	_raw.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[4] < b[4]))
	var tick := 0
	var tempo := 500000.0
	for event: Array in _raw:
		duration += (event[0] - tick) * tempo / (division * 1000000.0)
		tick = event[0]
		if event[1] == 0xff51:
			tempo = event[2]
		elif event[1] >= 0:
			events.append(Event.new(duration, event[1], event[2], event[3]))
	_data = PackedByteArray()
	_raw.clear()
	return not events.is_empty()


func _parse_track(end: int) -> void:
	var tick := 0
	var running := 0
	while _valid and _position < end:
		tick += _vlq()
		var status := _number(1)
		if status < 0x80:
			_position -= 1
			status = running
		if status == 0xff:
			running = 0
			var kind := _number(1)
			var length := _vlq()
			if _position + length > end:
				_valid = false
				return
			if kind == 0x51 and length == 3:
				var tempo := _number(3)
				if tempo == 0:
					_valid = false
				_raw.append([tick, 0xff51, tempo, 0, _raw.size()])
			else:
				_position += length
			if kind == 0x2f:
				_position = end
		elif status == 0xf0 or status == 0xf7:
			running = 0
			var length := _vlq()
			_position += length
		elif status >= 0x80 and status < 0xf0:
			running = status
			var kind := status & 0xf0
			var first := _number(1)
			var second := 0 if kind in [0xc0, 0xd0] else _number(1)
			if first > 127 or second > 127:
				_valid = false
			if kind in [0x80, 0x90, 0xb0]:
				_raw.append([tick, status, first, second, _raw.size()])
		else:
			_valid = false
		if _position > end:
			_valid = false
	_raw.append([tick, -1, 0, 0, _raw.size()])


func _number(bytes: int) -> int:
	if _position < 0 or _position + bytes > _data.size():
		_valid = false
		return 0
	var value := 0
	for i in range(bytes):
		value = (value << 8) | _data[_position]
		_position += 1
	return value


func _vlq() -> int:
	var value := 0
	for i in range(4):
		var byte := _number(1)
		value = (value << 7) | (byte & 127)
		if byte < 128:
			return value
	_valid = false
	return 0
