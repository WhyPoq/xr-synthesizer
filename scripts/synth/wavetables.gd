class_name SynthWavetables
extends RefCounted

const SIZE := 1024
const BANDS := 8
const LEVELS := [1.0, 1.0, 0.75, 0.65]
static var _banks: Array = []


static func prepare() -> void:
	if not _banks.is_empty():
		return
	for band in range(BANDS):
		var waves: Array = []
		for waveform in range(4):
			var table := PackedFloat32Array()
			table.resize(SIZE + 1)
			waves.append(table)
		for i in range(SIZE):
			var phase := TAU * i / SIZE
			waves[0][i] = sin(phase)
			for harmonic in range(1, (1 << band) + 1):
				var sine := sin(phase * harmonic)
				waves[2][i] -= sine / harmonic
				if harmonic % 2 == 1:
					waves[3][i] += sine / harmonic
					waves[1][i] += sine * (1.0 if harmonic % 4 == 1 else -1.0) / (harmonic * harmonic)
		for waveform in range(4):
			var table: PackedFloat32Array = waves[waveform]
			var peak := 0.001
			for sample in table:
				peak = maxf(peak, absf(sample))
			for i in range(SIZE):
				table[i] *= LEVELS[waveform] / peak
			table[SIZE] = table[0]
			waves[waveform] = table
		_banks.append(waves)


static func band_for(frequency: float, sample_rate: float) -> int:
	var band := 0
	while band < BANDS - 1 and (2 << band) * frequency < sample_rate * 0.45:
		band += 1
	return band


static func get_table(waveform: int, band: int) -> PackedFloat32Array:
	prepare()
	return _banks[band][waveform]
