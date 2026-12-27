extends RefCounted
## The one way a WAV is made to loop (docs/sound-loops.md, tests/test_sound_loops.gd).
## Its length comes from the stream itself, never from the size of `data`: most of the game's
## WAVs are stored as QOA, about 3.2 bits a sample, and data.size() / 2 is then a fifth of
## the sound (until 22 December 2026 the rain, wind and fans looped their first fifth).
##
## What the engine does with the loop points (Godot 4.7.2, measured): they are frames, the same
## for mono and stereo and for every format, and any frame will do, QOA included. It plays
## `loop_end` itself and goes on from the frame AFTER `loop_begin`: the frame at the end stands
## for the one at the beginning, and the loop is loop_end - loop_begin frames long. A loop_end
## equal to the length plays one frame of what lies past the sound (silence, or rubbish in
## QOA): a tick each time round.

## A sound's length in frames, whatever its format.
static func frames(sound: AudioStreamWAV) -> int:
	return roundi(sound.get_length() * sound.mix_rate)

## Loops `sound` over its whole length and returns it. A sound that loops already is left as
## it is. `overlap`: the frames at the end that the file has blended into its start, if it
## has; the first of them is the start again, and the loop ends there.
## PCM is given its first frame again at the end, so it joins exactly: pass a duplicate if the
## resource also plays as a one-shot, and set `data` first. A packed sound (QOA, ADPCM) cannot
## be added to: its loop goes from its last frame to its second, 1/48,000 s short.
static func over(sound: AudioStreamWAV, overlap: int = 0) -> AudioStreamWAV:
	if sound.loop_mode != AudioStreamWAV.LOOP_DISABLED: return sound
	var length := frames(sound)
	if length - overlap < 2:
		push_error("sound_loop: nothing to loop in " + sound.resource_path)
		return sound
	var last := length - overlap
	if overlap <= 0:
		if sound.format == AudioStreamWAV.FORMAT_16_BITS or sound.format == AudioStreamWAV.FORMAT_8_BITS:
			var data := sound.data
			data.append_array(data.slice(0, data.size() / length))
			sound.data = data
		else: last = length - 1
	sound.loop_mode = AudioStreamWAV.LOOP_FORWARD
	sound.loop_begin = 0
	sound.loop_end = last
	return sound
