extends RefCounted
## Heard from outside, a clack's treble dies away as fast as in the recorded pass-by
## (docs/enhanced-audio.md): there its 8-20 kHz band fell about 11 dB in 45 ms; the
## bank's falls only about 5, and with the outside EQ's treble lift that lingering tail
## was heard as a faint whoosh after every clack. This makes, once per kernel, a copy
## whose treble (above SPLIT_HZ) takes an extra decay after the hit. Below SPLIT_HZ the
## kernel is untouched, and the two parts add back exactly where nothing is changed.
## The approved bank on disk is unchanged; game/platform_audio.gd plays these copies
## only for a listener outside the train.
const SPLIT_HZ := 4000.0
const HOLD_MS := 3.0      # after the loudest sample the treble is left as it is...
const TAIL_MS := 20.0     # ...then falls by an extra e every TAIL_MS
const WINDOW_S := .6      # only this much after the hit is worked on; later samples are kept
static var _cache := {}

static func shortened(source: AudioStreamWAV) -> AudioStreamWAV:
	if _cache.has(source):return _cache[source]
	var out: AudioStreamWAV = source
	if source.format == AudioStreamWAV.FORMAT_16_BITS:
		out = source.duplicate()
		out.data = _process(source.data, 2 if source.stereo else 1, source.mix_rate)
	_cache[source] = out
	return out

static func _process(data: PackedByteArray, channels: int, rate: int) -> PackedByteArray:
	var frames := data.size() / (2 * channels)
	# The hit: the loudest frame of the kernel.
	var peak := 0
	var top := 0
	for i in frames:
		var v := absi(data.decode_s16(i * 2 * channels))
		if v > top:top = v;peak = i
	var start := maxi(0, peak - int(.03 * rate))
	var stop := mini(frames, peak + int(WINDOW_S * rate))
	var hold := peak + int(HOLD_MS * .001 * rate)
	var tail := TAIL_MS * .001 * rate
	var a := exp(-TAU * SPLIT_HZ / rate)
	var result := data.duplicate()
	for c in channels:
		# Four one-pole low-passes in a row (24 dB an octave) give the low part; the
		# treble is the rest. Two (12 dB) left most of the treble in the low part.
		var l1 := 0.0
		var l2 := 0.0
		var l3 := 0.0
		var l4 := 0.0
		for i in range(start, stop):
			var at := (i * channels + c) * 2
			var x := float(data.decode_s16(at))
			l1 = x + a * (l1 - x)
			l2 = l1 + a * (l2 - l1)
			l3 = l2 + a * (l3 - l2)
			l4 = l3 + a * (l4 - l3)
			var gain := 1.0 if i <= hold else exp(-float(i - hold) / tail)
			result.encode_s16(at, clampi(roundi(l4 + (x - l4) * gain), -32768, 32767))
	return result
