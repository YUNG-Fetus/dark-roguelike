extends Node
## Sound effects and background music, all made from maths at startup: there are no audio files.
##
## Use it from anywhere:  Sfx.play("hit")   Sfx.music("battle")   Sfx.music("world")
## Sound names: swing, hit, crit, kill, hurt, shoot, magic, bolt, pickup, gold, levelup, click, quest, boom, wail, step
## Music names: world, battle, crypt, town. Press M in the game to mute everything.
## Browsers only allow sound after your first click or key press, so the music starts then.

const RATE := 22050
const MUSIC_RATE := 11025

var muted := false
var sfx_volume := -4.0
var music_volume := -15.0

var _sounds := {}            # name -> AudioStreamWAV
var _tracks := {}            # name -> AudioStreamWAV (looped)
var _building := {}          # music names being built right now
var _players: Array = []
var _next_player := 0
var _last_played := {}       # name -> msec, so a crowd cannot play one sound 30 times at once
var _music_player: AudioStreamPlayer
var _want_music := ""
var _current_music := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 10:
		var p := AudioStreamPlayer.new()
		p.volume_db = sfx_volume
		add_child(p)
		_players.append(p)
	_music_player = AudioStreamPlayer.new()
	_music_player.volume_db = music_volume
	add_child(_music_player)
	_make_sounds()
	_build_music("world")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_M:
		muted = not muted
		AudioServer.set_bus_mute(0, muted)


# ---------------------------------------------------------------------------
# PLAYING
# ---------------------------------------------------------------------------

func play(sound: String, pitch := 1.0, volume := 0.0) -> void:
	if muted or not _sounds.has(sound):
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_played.get(sound, -1000)) < 45:
		return
	_last_played[sound] = now
	var p: AudioStreamPlayer = _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	p.stream = _sounds[sound]
	p.pitch_scale = pitch * randf_range(0.93, 1.07)
	p.volume_db = sfx_volume + volume
	p.play()


## Switch the background music (it fades in once the track has been built).
func music(track: String) -> void:
	_want_music = track
	if _current_music == track and _music_player.playing:
		return
	if _tracks.has(track):
		_current_music = track
		_music_player.stream = _tracks[track]
		_music_player.play()
	else:
		_build_music(track)


# ---------------------------------------------------------------------------
# SOUND EFFECTS
# ---------------------------------------------------------------------------

func _make_sounds() -> void:
	_sounds.swing = _tone(0.13, func(t, p): return _noise() * (1.0 - p) * 0.5 * sin(p * PI), 0.0)
	_sounds.hit = _tone(0.12, func(t, p): return (sin(TAU * (150.0 - 90.0 * p) * t) * 0.7 + _noise() * 0.35) * pow(1.0 - p, 2.0))
	_sounds.crit = _tone(0.22, func(t, p): return (sin(TAU * (240.0 - 120.0 * p) * t) * 0.6 + sin(TAU * 900.0 * t) * 0.25 * (1.0 - p) + _noise() * 0.3) * pow(1.0 - p, 1.6))
	_sounds.kill = _tone(0.3, func(t, p): return (sin(TAU * (110.0 - 70.0 * p) * t) * 0.8 + _noise() * 0.4 * (1.0 - p)) * pow(1.0 - p, 1.8))
	_sounds.hurt = _tone(0.25, func(t, p): return (sin(TAU * (95.0 - 40.0 * p) * t) * 0.8 + sin(TAU * 61.0 * t) * 0.4 + _noise() * 0.25) * pow(1.0 - p, 1.4))
	_sounds.shoot = _tone(0.14, func(t, p): return (sin(TAU * (700.0 - 450.0 * p) * t) * 0.35 + _noise() * 0.25) * (1.0 - p))
	_sounds.magic = _tone(0.3, func(t, p): return (sin(TAU * (380.0 + 500.0 * p) * t) * 0.4 + sin(TAU * (760.0 + 1000.0 * p) * t) * 0.18) * sin(p * PI))
	_sounds.bolt = _tone(0.16, func(t, p): return (sin(TAU * (300.0 - 150.0 * p) * t) * 0.5 + _noise() * 0.2) * (1.0 - p))
	_sounds.pickup = _tone(0.2, func(t, p): return sin(TAU * (660.0 if p < 0.4 else 990.0) * t) * 0.4 * (1.0 - p))
	_sounds.gold = _tone(0.16, func(t, p): return (sin(TAU * 1320.0 * t) * 0.3 + sin(TAU * 1760.0 * t) * 0.2) * pow(1.0 - p, 2.0))
	_sounds.levelup = _tone(0.7, func(t, p):
		var f: float = [392.0, 494.0, 587.0, 784.0][mini(3, int(p * 4.0))]
		return (sin(TAU * f * t) * 0.35 + sin(TAU * f * 2.0 * t) * 0.12) * (1.0 - fmod(p * 4.0, 1.0) * 0.5) * (1.0 - p * 0.4))
	_sounds.click = _tone(0.05, func(t, p): return sin(TAU * 520.0 * t) * 0.3 * (1.0 - p))
	_sounds.quest = _tone(0.9, func(t, p):
		var f: float = [262.0, 330.0, 392.0, 523.0][mini(3, int(p * 4.0))]
		return (sin(TAU * f * t) * 0.3 + sin(TAU * f * 1.5 * t) * 0.1) * pow(1.0 - p, 0.6) * (1.0 - fmod(p * 4.0, 1.0) * 0.3))
	_sounds.boom = _tone(0.5, func(t, p): return (sin(TAU * (70.0 - 45.0 * p) * t) * 0.9 + _noise() * 0.5 * (1.0 - p)) * pow(1.0 - p, 1.3))
	_sounds.wail = _tone(0.6, func(t, p): return (sin(TAU * (500.0 + 220.0 * sin(p * 18.0)) * t) * 0.35 + sin(TAU * (750.0 + 300.0 * sin(p * 14.0)) * t) * 0.15) * sin(p * PI))
	_sounds.step = _tone(0.05, func(t, p): return _noise() * 0.18 * (1.0 - p))
	_sounds.door = _tone(0.25, func(t, p): return (sin(TAU * (180.0 - 60.0 * p) * t) * 0.5 + _noise() * 0.2 * (1.0 - p)) * (1.0 - p))
	_sounds.alert = _tone(0.3, func(t, p): return sin(TAU * (330.0 if p < 0.5 else 247.0) * t) * 0.4 * (1.0 - p) * (1.0 if fmod(p, 0.5) < 0.4 else 0.0))


func _noise() -> float:
	return randf() * 2.0 - 1.0


## Build a sound: "shape" gets the time in seconds and how far through it we are (0 to 1) and returns a sample.
func _tone(length: float, shape: Callable, _unused := 0.0) -> AudioStreamWAV:
	var count := int(length * RATE)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in count:
		var t := float(i) / RATE
		var v: float = clampf(shape.call(t, float(i) / count), -1.0, 1.0)
		bytes.encode_s16(i * 2, int(v * 30000.0))
	return _wav(bytes, RATE, false)


func _wav(bytes: PackedByteArray, rate: int, loop: bool) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = bytes.size() / 2
	return w


# ---------------------------------------------------------------------------
# MUSIC
# ---------------------------------------------------------------------------

## Dark dungeon synth. Each track: bpm (slow), a drone note, a chord loop (semitones above A1, 4 bars),
## a sparse melody (semitone or -1 = rest, 32 eighth notes), a drum style (0 none, 1 distant thump, 2 war drum)
## and "bright" (how open the pad's filter is). Cold detuned pads, a thin organ lead, a long cavernous echo and a
## crunchy 7-bit finish for the lo-fi cassette feel.
const TRACKS := {
	"world": {"bpm": 46, "root": 0, "chords": [[0, 7, 15], [-4, 3, 12], [-2, 5, 14], [-5, 2, 10]],
		"melody": [24, -1, -1, 27, -1, -1, 31, -1, 29, -1, -1, -1, 27, -1, -1, -1, 22, -1, -1, 26, -1, -1, 29, -1, 27, -1, -1, -1, 24, -1, -1, -1], "drum": 0, "bright": 0.45},
	"town": {"bpm": 52, "root": 3, "chords": [[0, 7, 15], [5, 12, 19], [3, 10, 15], [-2, 5, 14]],
		"melody": [27, -1, 31, -1, 34, -1, 31, -1, 29, -1, 27, -1, -1, -1, -1, -1, 26, -1, 29, -1, 31, -1, 29, -1, 27, -1, -1, -1, -1, -1, -1, -1], "drum": 0, "bright": 0.6},
	"battle": {"bpm": 72, "root": 0, "chords": [[0, 7, 12], [0, 6, 12], [-2, 5, 10], [-4, 3, 8]],
		"melody": [24, 27, 24, 31, 24, 27, 24, 30, 24, 27, 24, 31, 24, 27, 22, 26, 22, 25, 22, 29, 22, 25, 22, 28, 20, 24, 20, 27, 20, 24, 19, 22], "drum": 2, "bright": 0.7},
	"crypt": {"bpm": 54, "root": -2, "chords": [[0, 6, 12], [-1, 5, 11], [0, 6, 13], [-3, 3, 9]],
		"melody": [-1, -1, -1, 30, -1, -1, -1, -1, 29, -1, -1, -1, -1, -1, -1, -1, -1, -1, 33, -1, -1, -1, -1, -1, 32, -1, -1, -1, 30, -1, -1, -1], "drum": 1, "bright": 0.35},
}


func _build_music(track: String) -> void:
	if _tracks.has(track) or _building.has(track) or not TRACKS.has(track):
		return
	_building[track] = true
	var def: Dictionary = TRACKS[track]
	var beat := 60.0 / float(def.bpm)
	var eighth := beat / 2.0
	var steps: int = def.melody.size()                    # 32 eighth notes = 4 bars
	var total := int(steps * eighth * MUSIC_RATE)
	var buf := PackedFloat32Array()
	buf.resize(total)
	var a1 := 55.0 * pow(2.0, float(def.root) / 12.0)
	var bar_len := total / 4
	var seconds := float(total) / MUSIC_RATE
	# Drone: a cold low tone that runs the whole loop (whole cycles so the loop has no click).
	var drone_f := roundf(a1 * 0.5 * seconds) / seconds
	for i in total:
		var t := float(i) / MUSIC_RATE
		buf[i] += (sin(TAU * drone_f * t) * 0.3 + sin(TAU * drone_f * 2.0 * t) * 0.08) * (0.85 + 0.15 * sin(TAU * t / seconds))
		if i % 20000 == 19999:
			await get_tree().process_frame
	# Pad: detuned saw "strings" through a soft low-pass, swelling in and out over each bar.
	var cutoff := 0.03 + 0.07 * float(def.bright)
	for bar in 4:
		var chord: Array = def.chords[bar]
		var base := bar * bar_len
		var freqs := []
		for c in chord:
			freqs.append(a1 * 2.0 * pow(2.0, float(c) / 12.0))
		var lp := 0.0
		for i in bar_len:
			var t := float(i) / MUSIC_RATE
			var x := 0.0
			for f in freqs:
				x += fposmod(f * t, 1.0) * 2.0 - 1.0
				x += fposmod(f * 1.006 * t + 0.3, 1.0) * 2.0 - 1.0
			lp += cutoff * (x / 6.0 - lp)
			var pos := float(i) / bar_len
			var env := sin(PI * pos)
			env = sqrt(env)
			buf[(base + i) % total] += lp * env * 0.55
			if i % 12000 == 11999:
				await get_tree().process_frame
	# Lead: a thin hollow organ, slow to start, with a wobble, ringing over the loop's end.
	for s in steps:
		var n: int = def.melody[s]
		if n < 0:
			continue
		var f := a1 * pow(2.0, float(n) / 12.0)
		var start := int(s * eighth * MUSIC_RATE)
		var len := int(minf(eighth * 4.0, 3.0) * MUSIC_RATE)
		for i in len:
			var t := float(i) / MUSIC_RATE
			var env := minf(1.0, t * 14.0) * exp(-t * (1.1 if def.drum == 2 else 0.8))
			var ph := TAU * f * t + sin(t * 5.0) * 0.05
			var v := sin(ph) + 0.5 * sin(ph * 2.0) * 0.5 + 0.28 * sin(ph * 3.0)
			buf[(start + i) % total] += v * env * 0.16
		if s % 8 == 7:
			await get_tree().process_frame
	# More voices, layered under the organ so each track sounds like a small ensemble instead of one instrument.
	var fight: bool = def.drum == 2
	# Choir: a breathy "ahh" pad on the upper two chord notes, an octave up, swelling over two bars at a time.
	for bar in 4:
		var chord2: Array = def.chords[bar]
		var cf := [a1 * 4.0 * pow(2.0, float(chord2[1]) / 12.0), a1 * 4.0 * pow(2.0, float(chord2[2]) / 12.0)]
		var cbase := bar * bar_len
		for i in bar_len:
			var t := float(i) / MUSIC_RATE
			var vib := 1.0 + sin(t * 4.6) * 0.004
			var x := 0.0
			for f in cf:
				for h in range(1, 5):
					var hf: float = f * h
					var w := exp(-pow((hf - 750.0) / 450.0, 2.0)) + 0.6 * exp(-pow((hf - 1150.0) / 350.0, 2.0))
					x += sin(TAU * hf * vib * t + float(h) * 1.7) * w
			var swell := pow(sin(PI * float(i) / bar_len), 2.0)
			buf[(cbase + i) % total] += x * swell * 0.05
			if i % 8000 == 7999:
				await get_tree().process_frame
	# Bass: a soft plucked sub-note on the chord's root, twice a bar (every other beat in a fight).
	for bar in 4:
		var bf := a1 * pow(2.0, float(def.chords[bar][0]) / 12.0)
		for hit in (8 if fight else 2):
			var bstart := bar * bar_len + int(float(hit) / (8.0 if fight else 2.0) * bar_len)
			for i in int(0.9 * MUSIC_RATE):
				var t := float(i) / MUSIC_RATE
				var env := minf(1.0, t * 80.0) * exp(-t * (5.0 if fight else 2.6))
				buf[(bstart + i) % total] += (sin(TAU * bf * t) + 0.35 * sin(TAU * bf * 2.0 * t + 0.4)) * env * 0.3
			await get_tree().process_frame
	# Harp: plucked arpeggios climbing and falling through each chord.
	var arp_every := 1 if fight else 2
	for s in range(0, steps, arp_every):
		var chord3: Array = def.chords[s / 8]
		var order := [0, 1, 2, 1]
		var note: int = int(chord3[order[(s / arp_every) % 4]]) + 24
		var hf2 := a1 * pow(2.0, float(note) / 12.0)
		var hstart := int(s * eighth * MUSIC_RATE)
		for i in int(1.4 * MUSIC_RATE):
			var t := float(i) / MUSIC_RATE
			var env := minf(1.0, t * 300.0) * exp(-t * 4.5)
			buf[(hstart + i) % total] += (sin(TAU * hf2 * t) + 0.4 * sin(TAU * hf2 * 2.0 * t) * exp(-t * 6.0) + 0.15 * sin(TAU * hf2 * 3.0 * t)) * env * 0.07
		if s % 4 == 0:
			await get_tree().process_frame
	# Flute and bells: the melody again, a breathy flute an octave up, and cold glassy bells on every second note.
	var note_no := 0
	for s in steps:
		var n2: int = def.melody[s]
		if n2 < 0:
			continue
		note_no += 1
		var f2 := a1 * pow(2.0, float(n2 + 12) / 12.0)
		var fstart := int(s * eighth * MUSIC_RATE)
		var flen := int(minf(eighth * 3.0, 2.5) * MUSIC_RATE)
		for i in flen:
			var t := float(i) / MUSIC_RATE
			var env := minf(1.0, t * 9.0) * exp(-t * 1.6) * minf(1.0, (flen - i) / 2000.0)
			var vib2 := sin(TAU * f2 * t + sin(t * 5.5) * 0.18 * minf(1.0, t * 2.0))
			buf[(fstart + i) % total] += (vib2 + 0.12 * sin(vib2 * 2.0) + _noise() * 0.05) * env * 0.09
		if note_no % 2 == 0:
			var bellf := f2 * 2.0
			for i in int(2.2 * MUSIC_RATE):
				var t := float(i) / MUSIC_RATE
				var benv := minf(1.0, t * 400.0) * exp(-t * 2.2)
				var bell := sin(TAU * bellf * t + 1.8 * exp(-t * 3.0) * sin(TAU * bellf * 3.5 * t))
				buf[(fstart + i) % total] += bell * benv * 0.07
		if s % 4 == 3:
			await get_tree().process_frame
	# Drums: nothing for the quiet places, a far-off thump in the crypt, slow low war drums in a fight.
	if def.drum > 0:
		var every := 8 if def.drum == 1 else 4
		for s in range(0, steps, every):
			var start := int(s * eighth * MUSIC_RATE)
			var big: bool = (s % (every * 2)) == 0
			for i in int(0.45 * MUSIC_RATE):
				var t := float(i) / MUSIC_RATE
				var amp := (0.55 if big else 0.32) * (0.6 if def.drum == 1 else 1.0)
				buf[(start + i) % total] += sin(TAU * (48.0 + 70.0 * exp(-t * 14.0)) * t) * exp(-t * 7.0) * amp
			await get_tree().process_frame
	# A cavernous echo: four long feedback delays, run twice round the loop so it wraps cleanly.
	var delays := [int(0.37 * MUSIC_RATE), int(0.53 * MUSIC_RATE), int(0.71 * MUSIC_RATE), int(0.97 * MUSIC_RATE)]
	var gains := [0.3, 0.26, 0.22, 0.18]
	var wet := PackedFloat32Array()
	wet.resize(total)
	for pass_no in 2:
		for i in total:
			var v := buf[i]
			for k in 4:
				v += wet[(i - delays[k] + total) % total] * gains[k]
			wet[i] = v
			if i % 30000 == 29999:
				await get_tree().process_frame
	# Normalise, crush to about 7 bits for the lo-fi grit, add a little tape hiss, then to 16-bit.
	var peak := 0.001
	for i in total:
		peak = maxf(peak, absf(wet[i]))
	var bytes := PackedByteArray()
	bytes.resize(total * 2)
	for i in total:
		var v := wet[i] / peak * 0.8
		v = roundf(v * 60.0) / 60.0
		v += (randf() * 2.0 - 1.0) * 0.006
		bytes.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 26000.0))
		if i % 40000 == 0:
			await get_tree().process_frame
	_tracks[track] = _wav(bytes, MUSIC_RATE, true)
	_building.erase(track)
	if _want_music == track or (_want_music == "" and track == "world"):
		music(track)
