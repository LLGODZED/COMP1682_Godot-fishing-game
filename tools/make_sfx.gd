extends SceneTree

# Makes the game's sound effects (2026-11-24, the owner asked "Cut and edit all these sound") from
# the owner's MP3s in "Sounds/Action sounds" (never changed) into "Sounds/SFX" (16-bit stereo WAV,
# 44100 Hz):
#   row_1.wav .. row_4.wav  rowing (A / D): 4 single water splashes cut out of
#                           juliush-footsteps-in-water (uid://dudeap8xh12x3), one per oar stroke
#   line_loop.wav           the line moving (W / S): a steady part of
#                           freesound_community-spinning-reel (uid://damoyjrsicfx2), made to loop
#   cast.wav                dropping the line (F / Space): spinopel-fishing-rod-whoosh
#                           (uid://drbgahhh04vna), silence at the start cut off
#   bite.wav                a fish bites: stu9-catch (uid://c78xqaeruoa2m), silence cut off
#   reel_loop.wav           pulling in the Fishing action: a steady part of
#                           audiopapkin-fishing-reel (uid://cctye7djiulxp), made to loop
#   fish_out.wav            a fish is caught (the Fishing action won): the start of
#                           freesound_community-fish-jumping-splash (uid://cg1endn4pys3p, added
#                           2026-11-24): from just before the big splash rises out of the quiet
#                           water at its start, FISH_OUT_LEN seconds, fading out
# Editing: the loops are cut where the sound is loud and even (found by measuring it every 50 ms)
# and their end is cross-faded into their start, so they repeat with no click (no fades: a fade
# would dip at every repeat); the splashes start where a step rises out of a quiet moment, and
# fade out; the one-shots get short fades at their ends. Each clip is made as loud as its TARGET
# (the loudness of its loudest 0.1 s), but never louder than -1 dB at its peak: the short whoosh
# and catch reach that peak first, so they stay a few dB under their target.
# The times it chose are printed. How loud each one plays in the game is set in
# res://character/boat_sounds.gd (VOLUME_DB).
# Usage: Godot.exe --headless --path <project> --script res://tools/make_sfx.gd
#   then:  Godot.exe --headless --path <project> --import

const SRC := "res://Sounds/Action sounds/"
const OUT := "res://Sounds/SFX/"
const ROW := "juliush-footsteps-in-water-nature-sounds-8185.mp3"
const LINE := "freesound_community-spinning-reel-27903.mp3"
const CAST := "spinopel-fishing-rod-whoosh-411640.mp3"
const BITE := "stu9-catch-357083.mp3"
const REEL := "audiopapkin-fishing-reel-302355.mp3"
const FISH_OUT := "freesound_community-fish-jumping-splash-2-96871.mp3"

# Loudness of the loudest 0.1 s of each clip (RMS, dB below full scale).
const TARGET := {"row": -16.0, "line": -20.0, "cast": -14.0, "bite": -14.0, "reel": -17.0, "fish_out": -14.0}
const FISH_OUT_LEN := 1.6    # seconds (the "You caught a ...!" notice shows for 2 s)
const FISH_OUT_FADE := 0.7   # its last seconds fade out (the splashing goes on in the file)
const FISH_OUT_RISE := 20.0  # dB above the quiet water: the big splash (a small one at 0.66 s is not)
const PEAK_LIMIT := -1.0
const SPLASHES := 4
const SPLASH_LEN := 0.5      # seconds (the row stroke takes 0.8 s)
const SPLASH_MIN_DB := -24.0 # a splash's loudest 10 ms must be at least this loud (RMS)
const LINE_LOOP := 2.0       # seconds
const REEL_LOOP := 1.6
const CROSSFADE := 0.12

var rate := 44100.0


func _initialize() -> void:
	rate = AudioServer.get_mix_rate()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var row := _decode(ROW)
	# Of the clearest splashes, keep the ones that can be made as loud as the others: a very sharp
	# one reaches the -1 dB peak first and would stay quieter.
	var candidates := _pick_splashes(row, SPLASHES * 2)
	var made := []
	for c in candidates:
		var clip := _cut(row, c[0], c[1])
		_fade(clip, 0.005, c[1] * 0.45)
		var loudness := _loudest(clip) + minf(TARGET["row"] - _loudest(clip), PEAK_LIMIT - _peak(clip))
		made.append([c[0], clip, loudness])
	made.sort_custom(func(a, b): return a[2] > b[2])
	made = made.slice(0, SPLASHES)
	made.sort_custom(func(a, b): return a[0] < b[0])
	for i in made.size():
		_save("row_%d" % (i + 1), made[i][1], TARGET["row"], "splash at %.2f s, %.2f s long" % [made[i][0], SPLASH_LEN])
	_save_loop("line_loop", _decode(LINE), LINE_LOOP, TARGET["line"])
	_save_loop("reel_loop", _decode(REEL), REEL_LOOP, TARGET["reel"])
	for item in [["cast", CAST], ["bite", BITE]]:
		var all := _decode(item[1])
		var start := _first_sound(all, -50.0)
		var clip := _cut(all, maxf(0.0, start - 0.005), all.size() / rate - maxf(0.0, start - 0.005))
		_fade(clip, 0.003, 0.02)
		_save(item[0], clip, TARGET[item[0]], "from %.3f s (silence before it cut off)" % maxf(0.0, start - 0.005))
	var splash := _decode(FISH_OUT)
	var rise := _first_rise(splash, FISH_OUT_RISE)
	var out := _cut(splash, maxf(0.0, rise - 0.03), FISH_OUT_LEN)
	_fade(out, 0.01, FISH_OUT_FADE)
	_save("fish_out", out, TARGET["fish_out"], "%.2f s from %.2f s (the splash rises at %.2f s), last %.1f s fading out" \
		% [FISH_OUT_LEN, maxf(0.0, rise - 0.03), rise, FISH_OUT_FADE])
	quit()


# ------------------------------------------------------------------ reading and measuring

func _decode(file: String) -> PackedVector2Array:
	var stream := load(SRC + file) as AudioStream
	var playback := stream.instantiate_playback()
	playback.start(0.0)
	var out := PackedVector2Array()
	var total := int(stream.get_length() * rate)
	while out.size() < total:
		var chunk: PackedVector2Array = playback.mix_audio(1.0, 4096)
		if chunk.is_empty():
			break
		out.append_array(chunk)
	out.resize(mini(out.size(), total))
	return out


## Loudness (RMS, dB) of every `step` seconds.
func _envelope(frames: PackedVector2Array, step: float) -> PackedFloat32Array:
	var win := int(step * rate)
	var env := PackedFloat32Array()
	var t := 0
	while t + win <= frames.size():
		var sum := 0.0
		for i in win:
			var v := frames[t + i]
			sum += (v.x * v.x + v.y * v.y) * 0.5
		env.append(linear_to_db(maxf(sqrt(sum / win), 1e-5)))
		t += win
	return env


## Seconds where the sound first gets `rise_db` louder (10 ms RMS) than its first 0.5 s (the
## quiet water before a splash).
func _first_rise(frames: PackedVector2Array, rise_db: float) -> float:
	var env := _envelope(frames, 0.01)
	var calm := Array(env.slice(0, 50))
	calm.sort()
	var level: float = calm[floori(calm.size() * 0.5)] + rise_db   # the median
	for k in env.size():
		if env[k] >= level:
			return k * 0.01
	return 0.0


func _first_sound(frames: PackedVector2Array, db: float) -> float:
	var level := db_to_linear(db)
	for i in frames.size():
		if maxf(absf(frames[i].x), absf(frames[i].y)) > level:
			return i / rate
	return 0.0


## RMS (dB) of the loudest 0.1 s.
func _loudest(frames: PackedVector2Array) -> float:
	var env := _envelope(frames, 0.01)
	var best := -100.0
	for k in range(0, maxi(1, env.size() - 9)):
		var sum := 0.0
		var n := 0
		for j in range(k, mini(k + 10, env.size())):
			sum += pow(db_to_linear(env[j]), 2.0)
			n += 1
		best = maxf(best, linear_to_db(sqrt(sum / maxi(n, 1))))
	return best


func _peak(frames: PackedVector2Array) -> float:
	var p := 0.0
	for v in frames:
		p = maxf(p, maxf(absf(v.x), absf(v.y)))
	return linear_to_db(maxf(p, 1e-5))


# ------------------------------------------------------------------ choosing what to cut

## The splashes: [start, length] of the `count` clearest steps (loud, rising fast out of a quiet
## moment, quiet after), at least 2 s apart, clearest first.
func _pick_splashes(frames: PackedVector2Array, count: int) -> Array:
	var env := _envelope(frames, 0.01)
	var found := []
	for k in range(30, env.size() - 60):
		var top := env[k]
		if top < SPLASH_MIN_DB:
			continue   # a soft step far away: it would need a big boost (noise)
		var is_peak := true
		for j in range(maxi(0, k - 25), mini(env.size(), k + 26)):
			if env[j] > top:
				is_peak = false
				break
		if not is_peak:
			continue
		var quiet_before := env[k]
		for j in range(k - 30, k):
			quiet_before = minf(quiet_before, env[j])
		if quiet_before > top - 12.0:
			continue
		# The step starts where the sound rises out of the quiet moment before the peak (the
		# quietest 10 ms of the 0.3 s before it), so the whole splash is in the clip.
		var dip := k - 30
		for j in range(k - 30, k):
			if env[j] <= env[dip]:
				dip = j
		var onset := dip
		while onset < k and env[onset] < env[dip] + 6.0:
			onset += 1
		if k - onset > 15:
			continue   # a slow swell: its splash would come too late after the oar goes in
		var start := maxf(0.0, onset * 0.01 - 0.02)
		var end_k := mini(env.size() - 1, int((start + SPLASH_LEN) / 0.01))
		var after := 0.0
		for j in range(end_k, mini(env.size(), end_k + 10)):
			after += env[j]
		after /= 10.0
		var before := 0.0
		for j in range(k - 30, k - 10):
			before += env[j]
		before /= 20.0
		found.append({"start": start, "score": (top - before) + (top - after), "top": top})
	found.sort_custom(func(a, b): return a["score"] > b["score"])
	var picks := []
	for f in found:
		var far := true
		for p in picks:
			if absf(p[0] - f["start"]) < 2.0:
				far = false
		if far:
			picks.append([f["start"], SPLASH_LEN])
		if picks.size() == count:
			break
	return picks


## The start of the most even, loud part of `length` + CROSSFADE seconds.
func _pick_loop(frames: PackedVector2Array, length: float) -> float:
	var env := _envelope(frames, 0.05)
	var sorted := Array(env)
	sorted.sort()
	var loud_enough: float = sorted[int(sorted.size() * 0.75)] - 4.0
	var n := int(ceil((length + CROSSFADE) / 0.05))
	var best := -INF
	var best_k := 0
	for k in range(0, env.size() - n):
		var mean := 0.0
		var low := 0.0
		for j in range(k, k + n):
			mean += env[j]
			low = minf(low, env[j])
		mean /= n
		var spread := 0.0
		for j in range(k, k + n):
			spread += pow(env[j] - mean, 2.0)
		spread = sqrt(spread / n)
		if mean < loud_enough or low < mean - 6.0:
			continue
		var score := mean - 1.5 * spread
		if score > best:
			best = score
			best_k = k
	return best_k * 0.05


# ------------------------------------------------------------------ editing and saving

func _cut(frames: PackedVector2Array, start: float, length: float) -> PackedVector2Array:
	var a := clampi(int(start * rate), 0, frames.size())
	var b := clampi(a + int(length * rate), a, frames.size())
	return frames.slice(a, b)


func _fade(clip: PackedVector2Array, fade_in: float, fade_out: float) -> void:
	var n_in := int(fade_in * rate)
	var n_out := int(fade_out * rate)
	for i in mini(n_in, clip.size()):
		clip[i] *= float(i) / n_in
	for i in mini(n_out, clip.size()):
		var t := float(i) / n_out          # 0 at the very end, 1 where the fade starts
		clip[clip.size() - 1 - i] *= t * t


## A loop: `length` seconds starting at the chosen place; its last CROSSFADE seconds are mixed
## into its start (equal power), so the end runs straight into the start.
func _save_loop(name: String, frames: PackedVector2Array, length: float, target: float) -> void:
	var start := _pick_loop(frames, length)
	var seg := _cut(frames, start, length + CROSSFADE)
	var n := int(length * rate)
	var x := int(CROSSFADE * rate)
	var clip := seg.slice(0, n)
	for i in x:
		var t := float(i) / x
		clip[i] = seg[i] * sin(t * PI / 2.0) + seg[n + i] * cos(t * PI / 2.0)
	_save(name, clip, target, "loop of %.2f s from %.2f s (end cross-faded into the start over %.2f s)" % [length, start, CROSSFADE])


func _save(name: String, clip: PackedVector2Array, target: float, what: String) -> void:
	var gain := target - _loudest(clip)
	gain = minf(gain, PEAK_LIMIT - _peak(clip))
	var g := db_to_linear(gain)
	var data := PackedByteArray()
	data.resize(clip.size() * 4)
	for i in clip.size():
		data.encode_s16(i * 4, clampi(roundi(clip[i].x * g * 32767.0), -32768, 32767))
		data.encode_s16(i * 4 + 2, clampi(roundi(clip[i].y * g * 32767.0), -32768, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.stereo = true
	wav.mix_rate = int(rate)
	wav.data = data
	var path := OUT + name + ".wav"
	var err := wav.save_to_wav(ProjectSettings.globalize_path(path))
	print("%-10s %s: %.2f s, gain %+.1f dB, loudest 0.1 s %.1f dB, peak %.1f dB  (%s)" % [name, "saved" if err == OK else "ERROR %d" % err,
		clip.size() / rate, gain, _loudest(clip) + gain, _peak(clip) + gain, what])
